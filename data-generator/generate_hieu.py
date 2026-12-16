"""Sinh CSV + SQL tự chứa cho SSMS. Tùy chọn nạp trực tiếp qua sqlcmd với Windows Authentication."""
import argparse
import csv
import gzip
import json
from pathlib import Path
import shutil
import subprocess

from hieu_data import COLUMNS, SIZES, SEED, generate, validate

HOME = Path(__file__).resolve().parent
TARGETS = {
    "demo": ("FitLifeHub_Hieu01_BCNF", "FitLifeHub_Hieu01_Physical"),
    "project": ("FitLifeHub_BCNF_Old", "FitLifeHub_Physical_New"),
}
TYPES = {"date":"DATE", "dt":"DATETIME2(0)", "time":"TIME(0)", "int":"INT", "money":"DECIMAL(18,2)"}


def sql_type(kind):
    if kind in TYPES:
        return TYPES[kind]
    return ("NVARCHAR" if kind[0] == "n" else "VARCHAR") + f"({int(kind[1:])})"


def header(target):
    old, new = TARGETS[target]
    return f"""-- HIEU-02 | Chạy toàn bộ file trong SSMS, không cần SQLCMD Mode hay đường dẫn CSV.
-- Cặp cơ sở dữ liệu: {old} và {new}.
USE [{new}];
SET NOCOUNT ON;
IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2
    THROW 51600, N'Mở cửa sổ mới với autocommit trước khi chạy.', 1;
IF DB_ID(N'{old}') IS NULL OR DB_NAME() <> N'{new}'
    THROW 51601, N'Thiếu CSDL. Kiểm tra lại lựa chọn demo/project.', 1;
IF (SELECT compatibility_level FROM sys.databases WHERE database_id = DB_ID()) < 130
    THROW 51602, N'Bộ nạp cần mức tương thích 130 trở lên.', 1;
IF COL_LENGTH(N'dbo.HOI_VIEN', N'ChiTieu12ThangHienTai') IS NULL
   OR OBJECT_ID(N'dbo.TAI_KHOAN', N'U') IS NULL
   OR OBJECT_ID(N'dbo.TRG_LSCT_HieuLuc', N'TR') IS NULL
   OR OBJECT_ID(N'dbo.TRG_LSL_HieuLuc', N'TR') IS NULL
   OR OBJECT_ID(N'dbo.TRG_DVCN_HieuLuc', N'TR') IS NULL
    THROW 51603, N'Chưa cài đủ bảng hoặc trigger HIEU-01.', 1;
IF EXISTS (SELECT 1 FROM sys.triggers
           WHERE name IN (N'TRG_LSCT_HieuLuc', N'TRG_LSL_HieuLuc', N'TRG_DVCN_HieuLuc') AND is_disabled = 1)
    THROW 51604, N'Có trigger kiểm tra lịch sử đang bị tắt.', 1;
"""


def stage(table, rows):
    """Các khối gzip chứa đúng dữ liệu của CSV. SQL Server giải nén thành JSON UTF-16LE."""
    fields = COLUMNS[table]
    declarations = ", ".join(f"[{k}] {sql_type(v)}" for k, v in fields.items())
    mapping = ", ".join(f"[{k}] {sql_type(v)} '$[{j}]'" for j, (k,v) in enumerate(fields.items()))
    pk = next(iter(fields))
    blocks = []
    for i in range(0, len(rows), 2000):
        payload = json.dumps(rows[i:i+2000], ensure_ascii=False, separators=(",", ":"))
        binary = gzip.compress(payload.encode("utf-16le"), compresslevel=6, mtime=0)
        blocks.append("(0x" + binary.hex().upper() + ")")
    values = ",\n".join(blocks)
    return f"""
-- {table} | {len(rows):,} dòng. Dùng bảng tạm trong batch để kiểm tra trước khi ghi.
DECLARE @s_{table} TABLE ({declarations}, PRIMARY KEY ([{pk}]));
INSERT INTO @s_{table}
SELECT j.*
FROM (VALUES
{values}
) AS b(gz)
CROSS APPLY OPENJSON(CONVERT(NVARCHAR(MAX), DECOMPRESS(b.gz)))
WITH ({mapping}) AS j;
IF (SELECT COUNT_BIG(*) FROM @s_{table}) <> {len(rows)}
    THROW 51605, N'Sai số dòng khi giải nén {table}.', 1;
"""


def destinations(target, table):
    old, new = TARGETS[target]
    return (new,) if table == "TAI_KHOAN" else (old, new)


def upsert(db, table):
    """Chỉ thêm dòng còn thiếu. Không sửa dòng cũ kể cả khi người dùng chạy với seed khác."""
    pk = next(iter(COLUMNS[table]))
    fields = ", ".join(f"[{key}]" for key in COLUMNS[table])
    dest = f"[{db}].dbo.[{table}]"
    return f"""
    INSERT INTO {dest} ({fields})
    SELECT {fields} FROM @s_{table} AS s
    WHERE NOT EXISTS (
        SELECT 1 FROM {dest} AS d WITH (UPDLOCK, HOLDLOCK)
        WHERE d.[{pk}] = s.[{pk}]
    );
    INSERT @loaded VALUES (N'{db}', N'{table}', @@ROWCOUNT);

    IF EXISTS (SELECT {fields} FROM @s_{table} EXCEPT SELECT {fields} FROM {dest})
        THROW 51606, N'{db}.{table} có cùng mã nhưng khác dữ liệu mẫu. Không ghi đè.', 1;
"""


def checks(target):
    old, new = TARGETS[target]
    result = ["DECLARE @audit TABLE (NoiDung NVARCHAR(160) NOT NULL, SoLoi BIGINT NOT NULL);"]
    for table, size in SIZES.items():
        for db in destinations(target, table):
            result.append(f"""INSERT @audit SELECT N'{db}.{table} (cần {size})',
    ABS(COUNT_BIG(*) - {size}) FROM [{db}].dbo.[{table}];""")
        if table == "TAI_KHOAN":
            continue
        cols = ", ".join(f"[{key}]" for key in COLUMNS[table])
        # Số lượng hai bên đều được kiểm tra. EXCEPT thêm cả hai chiều để cô lập sai lệch.
        for a, b, label in ((old,new,"BCNF → Physical"),(new,old,"Physical → BCNF")):
            result.append(f"""INSERT @audit SELECT N'{table} | {label}', COUNT_BIG(*) FROM (
    SELECT {cols} FROM [{a}].dbo.[{table}]
    EXCEPT SELECT {cols} FROM [{b}].dbo.[{table}]
) AS d;""")
    result.append((HOME / "hieu_checks.sql").read_text(encoding="utf-8-sig"))
    result.append("""IF EXISTS (SELECT 1 FROM @audit WHERE SoLoi > 0)
BEGIN
    SELECT NoiDung, SoLoi FROM @audit WHERE SoLoi > 0 ORDER BY NoiDung;
    THROW 51607, N'Dữ liệu chưa đạt. Xem bảng SoLoi trong Results.', 1;
END;""")
    return "\n".join(result)


SUMMARY = """
SELECT NoiDung, SoLoi FROM @audit ORDER BY NoiDung;
SELECT ChucVu, COUNT(*) AS SoNhanVien FROM dbo.NHAN_VIEN GROUP BY ChucVu;
SELECT VaiTro, COUNT(*) AS TaiKhoanMau FROM dbo.TAI_KHOAN GROUP BY VaiTro;
-- VĐ5. Cùng HLV, ba thời điểm để phân biệt mốc chuyển chi nhánh và mốc đổi đơn giá.
SELECT c.MaNV, t.LucTap, c.MaCN, c.MaCongTac, l.DonGiaHoaHongPT
FROM (VALUES (CONVERT(DATETIME2(0),'2026-06-14T09:00:00')),
             (CONVERT(DATETIME2(0),'2026-06-16T09:00:00')),
             (CONVERT(DATETIME2(0),'2026-06-21T09:00:00'))) AS t(LucTap)
JOIN dbo.LICH_SU_CONG_TAC AS c ON c.MaNV = 'NV0001'
    AND c.TuLuc <= t.LucTap AND (c.DenLuc IS NULL OR t.LucTap < c.DenLuc)
JOIN dbo.LICH_SU_LUONG AS l ON l.MaNV = c.MaNV
    AND l.TuLuc <= t.LucTap AND (l.DenLuc IS NULL OR t.LucTap < l.DenLuc)
ORDER BY t.LucTap;
PRINT N'HIEU-02: PASS. Hai CSDL khớp nhau và các kiểm tra đều có SoLoi = 0.';
GO
"""


def write_sql(data, target, folder):
    audit = checks(target)
    with (folder/"HIEU_02_Nap.sql").open("w", encoding="utf-8-sig", newline="\r\n") as out:
        out.write(header(target))
        out.write("""-- Chỉ dành cho bộ mẫu HIEU-01 rỗng hoặc đã nạp chính bộ mẫu này.
-- Hai CSDL cùng SQL Server. Khác dòng hoặc dư dòng sẽ hủy toàn bộ giao dịch.
DECLARE @loaded TABLE (CSDL SYSNAME, Bang SYSNAME, SoDongThem INT);
DECLARE @wasXactAbort BIT = CASE WHEN (16384 & @@OPTIONS) = 0 THEN 0 ELSE 1 END;
""")
        for table in COLUMNS:
            out.write(stage(table, data[table]))
        out.write("""\nSET XACT_ABORT ON;
BEGIN TRY
    BEGIN TRANSACTION;
""")
        for table in COLUMNS:
            for db in destinations(target, table):
                out.write(upsert(db, table))
        out.write("\n"+audit)
        out.write("""
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF @wasXactAbort = 0 SET XACT_ABORT OFF;
    THROW;
END CATCH;
IF @wasXactAbort = 0 SET XACT_ABORT OFF;
SELECT CSDL, Bang, SoDongThem FROM @loaded ORDER BY CSDL, Bang;
""")
        out.write(SUMMARY)
    (folder/"validate_integrity.sql").write_text(header(target)+audit+"\n"+SUMMARY,
                                                   encoding="utf-8-sig", newline="\r\n")


def build(target, folder, seed=SEED):
    data = generate(seed)
    report = validate(data)
    report.update(seed=seed, databases=TARGETS[target], python_validation="PASS")
    folder.mkdir(exist_ok=True, parents=True)
    for table, rows in data.items():
        with (folder/(table+".csv")).open("w", encoding="utf-8-sig", newline="") as file:
            writer = csv.writer(file)
            writer.writerow(COLUMNS[table])
            writer.writerows(rows)
    write_sql(data, target, folder)
    (folder/"summary.json").write_text(json.dumps(report, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    return report


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--target", choices=TARGETS, default="demo", help="demo cho CSDL thử HIEU-01, project cho script 01/02")
    cli.add_argument("--seed", type=int, default=SEED)
    cli.add_argument("--output", type=Path, default=HOME/"output", help="Thư mục cha của demo/ hoặc project/")
    cli.add_argument("--server", help=r"Nạp ngay qua sqlcmd bằng Windows Authentication, ví dụ .\SQLEXPRESS")
    args = cli.parse_args()
    folder = args.output.resolve()/args.target
    report = build(args.target, folder, args.seed)
    print("Python PASS |", " + ".join(report["databases"]))
    for table, size in report["rows"].items():
        print(f"{table:22} {size:>8,}")
    loader = folder/"HIEU_02_Nap.sql"
    print("SQL:", loader, flush=True)
    if args.server:
        sqlcmd = shutil.which("sqlcmd")
        if not sqlcmd:
            cli.error("Không tìm thấy sqlcmd. Dữ liệu đã sinh, có thể mở file SQL trong SSMS và nhấn F5.")
        result = subprocess.run([sqlcmd,"-S",args.server,"-E","-b","-f","65001","-i",str(loader)])
        if result.returncode:
            raise SystemExit(result.returncode)
    else:
        print("Chưa ghi vào SQL Server. Mở file SQL trên trong SSMS và nhấn F5.")


if __name__ == "__main__":
    main()
