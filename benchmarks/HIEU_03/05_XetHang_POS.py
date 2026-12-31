"""Đo job xét hạng và POS bằng hai kết nối SQL Server độc lập."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from time import perf_counter, sleep
from uuid import uuid4

import pyodbc


def connect(server, database):
    connection = pyodbc.connect(
        f"DRIVER={{ODBC Driver 18 for SQL Server}};SERVER={server};DATABASE={database};"
        "Trusted_Connection=yes;TrustServerCertificate=yes;",
        autocommit=True, timeout=5,
    )
    connection.timeout = 60
    connection.execute("SET NOCOUNT ON; SET LOCK_TIMEOUT 15000; SET ARITHABORT ON;")
    return connection


def run_job(job):
    start = perf_counter()
    result = job.execute("EXEC dbo.usp_XetLaiHangHoiVienHangNgay;").fetchone()
    if result.SoHoiVienCanXet != 80000:
        raise RuntimeError("Job chưa xét đủ 80.000 hội viên")
    return (perf_counter() - start) * 1000, result.SoHoiVienCapNhat


def lock_wait(pos):
    return pos.execute("""
        SELECT COALESCE(SUM(wait_time_ms), 0)
        FROM sys.dm_exec_session_wait_stats
        WHERE session_id = @@SPID AND wait_type LIKE 'LCK[_]M[_]%';
    """).fetchval()


def measure(pool, job, pos, job_id, statement, invoice, delay_ms):
    # Tạo lại đúng 20.000 hồ sơ cần đối soát, ngoài khoảng thời gian đo.
    pos.execute("""
        UPDATE dbo.HOI_VIEN SET MaHang='GOLD', ChiTieu12ThangHienTai=11000000
        WHERE MaHV IN (SELECT MaHV FROM dbo.HOA_DON WHERE MaHD LIKE 'CHV%');
    """)
    before = lock_wait(pos)
    task = pool.submit(run_job, job)
    if delay_ms is not None:
        # Không chèn WAITFOR vào job. Chỉ bắt đầu khi SQL Server đã nhận yêu cầu A.
        while not task.done():
            if pos.execute("SELECT 1 FROM sys.dm_exec_requests WHERE session_id=?", job_id).fetchone():
                sleep(delay_ms / 1000)
                break
            sleep(0.001)
        if task.done():
            task.result()
            raise RuntimeError("Job đã kết thúc trước khi POS bắt đầu, cần chạy lại")
    else:
        task.result()

    started = perf_counter()
    pos.execute(statement, invoice).fetchone()
    duration = (perf_counter() - started) * 1000
    waited = lock_wait(pos) - before
    job_ms, updated = task.result()
    return job_ms, updated, duration, waited


def verify(pos, invoice, paid):
    expected = ("Đã thanh toán", "GOLD", 11000000, 130, 1, 0) if paid else (
        "Đã hoàn tiền", "SILVER", 9000000, 110, 1, 1
    )
    actual = pos.execute("""
        SELECT hd.TrangThai, hv.MaHang, hv.ChiTieu12ThangHienTai, hv.DiemLoyalty,
               (SELECT COUNT(*) FROM dbo.LICH_SU_DIEM_HANG WHERE MaHD=hd.MaHD AND LoaiSuKien='PAYMENT'),
               (SELECT COUNT(*) FROM dbo.LICH_SU_DIEM_HANG WHERE MaHD=hd.MaHD AND LoaiSuKien='REFUND')
        FROM dbo.HOA_DON hd JOIN dbo.HOI_VIEN hv ON hv.MaHV=hd.MaHV
        WHERE hd.MaHD=? AND hv.MaHV='HV1';
    """, invoice).fetchone()
    if not actual or tuple(actual) != expected:
        raise RuntimeError(f"Trạng thái POS sai: {actual}")
    mismatches = pos.execute("""
        SELECT COUNT(*) FROM dbo.HOI_VIEN
        WHERE MaHV <> 'HV1' AND (MaHang <> 'SILVER' OR ChiTieu12ThangHienTai <> 9000000);
    """).fetchval()
    if mismatches:
        raise RuntimeError(f"{mismatches} hội viên khác sai hạng hoặc chi tiêu")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--server", default=".")
    parser.add_argument("--database", default="FitLifeHub_PR13_POS")
    parser.add_argument("--runs", type=int, default=3)
    parser.add_argument("--solo", action="store_true", help="Chạy POS sau khi job kết thúc để đối chứng")
    parser.add_argument("--delay-ms", type=int, default=0, help="Độ trễ khởi động POS sau khi thấy job đang chạy")
    args = parser.parse_args()
    if args.delay_ms < 0 or (args.solo and args.delay_ms):
        parser.error("Độ trễ phải không âm và chỉ dùng khi chạy đồng thời")
    if not args.database.startswith("FitLifeHub_PR13_POS") or args.runs < 1:
        parser.error("Cần CSDL thử FitLifeHub_PR13_POS và số lượt dương")

    payment = """
        DECLARE @Dong dbo.TVP_DongHoaDon;
        INSERT @Dong VALUES (1,'POS_GOI',NULL,1,2000000);
        EXEC dbo.usp_LapVaThanhToanHoaDon ?, 'HV1','POS_NV','POS_CN','POS_CT',N'Tiền mặt',0,@Dong;
    """
    refund = "EXEC dbo.usp_HoanTienHoaDon @MaHD=?;"
    with (
        closing(connect(args.server, args.database)) as job,
        closing(connect(args.server, args.database)) as pos,
        ThreadPoolExecutor(max_workers=1) as pool,
    ):
        job_id = job.execute("SELECT @@SPID").fetchval()
        pos_id = pos.execute("SELECT @@SPID").fetchval()
        counts = pos.execute("""
            SELECT (SELECT COUNT(*) FROM dbo.HOI_VIEN),
                   (SELECT COUNT(*) FROM dbo.HOA_DON WHERE MaHD LIKE 'CHV%'),
                   (SELECT COUNT(*) FROM dbo.HOA_DON WHERE MaHD LIKE 'AHV%' OR MaHD LIKE 'BHV%');
        """).fetchone()
        if tuple(counts) != (80000, 20000, 160000):
            raise RuntimeError("Cần nạp 05_XetHang_POS_DuLieu.sql trước khi đo")
        delay_ms = None if args.solo else args.delay_ms
        print(f"Job SPID={job_id}, POS SPID={pos_id}, solo={args.solo}, delay_ms={delay_ms}", flush=True)
        print("run,operation,job_ms,updated,pos_ms,lock_wait_ms,result", flush=True)
        for run in range(1, args.runs + 1):
            invoice = "POS" + uuid4().hex[:17]
            for operation, sql in (("payment", payment), ("refund", refund)):
                job_ms, updated, pos_ms, wait = measure(
                    pool, job, pos, job_id, sql, invoice, delay_ms
                )
                verify(pos, invoice, operation == "payment")
                print(f"{run},{operation},{job_ms:.1f},{updated},{pos_ms:.1f},{wait},PASS", flush=True)


if __name__ == "__main__":
    main()
