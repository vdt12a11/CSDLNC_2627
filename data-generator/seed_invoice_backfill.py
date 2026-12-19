#!/usr/bin/env python3
"""Generate invoice data and backfill invoice-derived summaries in SQL Server.

The connection string is read from FITLIFE_ODBC_CONNECTION. The script targets
the physical database whose connection string is provided and expects the
member, employee, branch, package, product, invoice, and summary tables to exist.
"""

from __future__ import annotations

import argparse
import csv
import os
import random
import sys
from bisect import bisect_right
from datetime import date, datetime, time, timedelta
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path
from tempfile import TemporaryDirectory


DEFAULT_INVOICES = 180_000
DEFAULT_DETAILS = 300_000
DEFAULT_SEED = 20261218
DEFAULT_START = date(2025, 1, 1)
DEFAULT_END = date(2026, 12, 18)
SAMPLE_DAYS = 240
MONEY_CENT = Decimal("0.01")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--invoices", type=int, default=DEFAULT_INVOICES)
    parser.add_argument("--details", type=int, default=DEFAULT_DETAILS)
    parser.add_argument("--seed", type=int, default=DEFAULT_SEED)
    parser.add_argument("--batch-size", type=int, default=2_000)
    parser.add_argument("--start-date", type=date.fromisoformat, default=DEFAULT_START)
    parser.add_argument("--end-date", type=date.fromisoformat, default=DEFAULT_END)
    parser.add_argument("--also-bcnf", action="store_true",
                        help="Nạp cùng hóa đơn/chi tiết vào DB FitLifeHub_BCNF_Old; cần FITLIFE_ODBC_CONNECTION_BCNF.")
    return parser.parse_args()


def require_valid_args(args: argparse.Namespace) -> None:
    if args.invoices <= 0 or args.details < args.invoices or args.details > 2 * args.invoices:
        raise ValueError("Số chi tiết phải nằm trong khoảng từ số hóa đơn đến 2 lần số hóa đơn.")
    if args.batch_size <= 0:
        raise ValueError("--batch-size phải lớn hơn 0.")
    if args.end_date < args.start_date:
        raise ValueError("--end-date phải bằng hoặc sau --start-date.")


def date_range(start: date, end: date) -> list[date]:
    return [start + timedelta(days=offset) for offset in range((end - start).days + 1)]


def fetch_reference_data(cursor, start_date: date, end_date: date):
    cursor.execute("""
        SELECT MaHV, NgayDangKy FROM dbo.HOI_VIEN
        WHERE TrangThai = N'Hoạt động' ORDER BY NgayDangKy, MaHV
    """)
    members = [(row[0], row[1].date() if isinstance(row[1], datetime) else row[1]) for row in cursor.fetchall()]
    member_dates = [row[1] for row in members]

    cursor.execute("SELECT MaGoi, MaLoaiDV, Gia FROM dbo.GOI_DICH_VU WHERE TrangThai = N'Đang bán' ORDER BY MaGoi")
    packages = [(row[0], row[1], Decimal(row[2])) for row in cursor.fetchall()]

    cursor.execute(
        """
        SELECT tk.MaCN, sp.MaSP, sp.GiaBan
        FROM dbo.TON_KHO tk
        JOIN dbo.SAN_PHAM_BAN_LE sp ON sp.MaSP = tk.MaSP
        WHERE sp.TrangThai = N'Đang bán' AND tk.TrangThai = N'Đang bán' AND tk.SoLuong > 0
        ORDER BY tk.MaCN, sp.MaSP
        """
    )
    products_by_branch = {}
    for row in cursor.fetchall():
        branch_id, product_id, price = row
        products_by_branch.setdefault(branch_id, []).append((product_id, Decimal(price)))

    # Use the employee's branch assignment that was valid on the invoice date.
    cursor.execute(
        """
        SELECT ls.MaNV, ls.MaCN, ls.MaCongTac, ls.TuLuc, ls.DenLuc,
               nv.ThoiDiemVaoLam, nv.ThoiDiemNghiViec
        FROM dbo.LICH_SU_CONG_TAC AS ls
        JOIN dbo.NHAN_VIEN AS nv ON nv.MaNV = ls.MaNV
        JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = ls.MaCN
        WHERE cn.TrangThai = N'Hoạt động'
        ORDER BY ls.MaCongTac
        """
    )
    histories = cursor.fetchall()
    if not members:
        raise ValueError("Không có hội viên hoạt động để lập hóa đơn.")
    dates = date_range(max(start_date, member_dates[0]), end_date)
    if not dates:
        raise ValueError("Không có hội viên đăng ký trong hoặc trước khoảng ngày đã chọn.")
    # Sample across all reporting quarters, including both ends of the range.
    if len(dates) > SAMPLE_DAYS:
        dates = [dates[i * (len(dates) - 1) // (SAMPLE_DAYS - 1)] for i in range(SAMPLE_DAYS)]
    staff_by_day = {}
    for day in dates:
        day_start = datetime.combine(day, time.min)
        day_end = day_start + timedelta(days=1)
        staff_by_day[day] = [
            (row[0], row[1], row[2])
            for row in histories
            if row[3] <= day_start
            and (row[4] is None or row[4] >= day_end)
            and row[5] <= day_start
            and (row[6] is None or row[6] >= day_end)
        ]

    if not packages and not products_by_branch:
        raise ValueError("Cần có ít nhất một gói dịch vụ hoặc sản phẩm đang bán.")
    empty_days = [day.isoformat() for day, staff in staff_by_day.items() if not staff]
    if empty_days:
        raise ValueError(
            "Không có nhân viên hợp lệ trong các ngày: " + ", ".join(empty_days[:5])
            + (" …" if len(empty_days) > 5 else "")
        )

    branches_used = {branch_id for staff in staff_by_day.values() for _, branch_id, _ in staff}
    if products_by_branch:
        no_stock_branches = sorted(branch for branch in branches_used if not products_by_branch.get(branch))
        if no_stock_branches:
            raise ValueError("Các chi nhánh này không có sản phẩm còn hàng: " + ", ".join(no_stock_branches[:5]))

    return members, member_dates, packages, products_by_branch, dates, staff_by_day


def money(value: Decimal) -> Decimal:
    return value.quantize(MONEY_CENT, rounding=ROUND_HALF_UP)


def invoice_plan(args, rng, dates):
    """Distribute each day's mix deterministically, independent of batch size."""
    plan = []
    if args.invoices == DEFAULT_INVOICES and args.details == DEFAULT_DETAILS:
        # 750 invoices/day: 400 with packages, 400 with products, 50 with both.
        # Each group has 500 package and 750 retail lines. One package per line.
        for _ in range(SAMPLE_DAYS):
            items = ["P"] * 250 + ["PP"] * 100 + ["PR"] * 50 + ["RR"] * 350
            states = (["Đã thanh toán"] * 735 + ["Chờ thanh toán"] * 4
                      + ["Đã hủy"] * 6 + ["Đã hoàn tiền"] * 5)
            rng.shuffle(items)
            rng.shuffle(states)
            plan.extend(zip(items, states))
    else:
        sizes = [2] * (args.details - args.invoices) + [1] * (2 * args.invoices - args.details)
        rng.shuffle(sizes)
        for size in sizes:
            items = "".join(rng.choices("PR", weights=(2, 3), k=size))
            state = rng.choices(["Đã thanh toán", "Chờ thanh toán", "Đã hủy", "Đã hoàn tiền"],
                                weights=(735, 4, 6, 5))[0]
            plan.append((items, state))
    return [(dates[i * len(dates) // len(plan)], *row) for i, row in enumerate(plan)]


def generate_batch(start_index, stop_index, plan, rng, members, member_dates, packages,
                   products_by_branch, staff_by_day):
    headers = []
    details = []
    payments = ["Tiền mặt", "VNPay", "Thẻ"]

    for index in range(start_index, stop_index):
        invoice_id = f"HD{index + 1:07d}"
        invoice_day, items, invoice_status = plan[index]
        employee_id, branch_id, assignment_id = rng.choice(staff_by_day[invoice_day])
        eligible_members = bisect_right(member_dates, invoice_day)
        if eligible_members == 0:
            raise ValueError(f"Không có hội viên đăng ký trước hoặc trong ngày {invoice_day}.")
        member_id = members[rng.randrange(eligible_members)][0]
        gross = Decimal("0.00")

        products = products_by_branch.get(branch_id, [])
        if not products:
            items = "P" * len(items)
        if not packages:
            items = "R" * len(items)
        lines = []
        for code, pool in (("P", packages), ("R", products)):
            count = items.count(code)
            selected = rng.sample(pool, count) if len(pool) >= count else rng.choices(pool, k=count)
            for item in selected:
                package_id, product_id = (item[0], None) if code == "P" else (None, item[0])
                price = money(item[-1])
                lines.append((invoice_id, len(lines) + 1, package_id, product_id, 1, price))
                gross += price
        details.extend(lines)

        discount_percent = rng.choice((0, 0, 0, 5, 10, 15))
        discount = money(gross * Decimal(discount_percent) / Decimal(100))
        invoice_time = time(rng.randrange(8, 22), rng.randrange(0, 60), rng.randrange(0, 60))
        invoice_datetime = datetime.combine(invoice_day, invoice_time)
        headers.append((
            invoice_id,
            member_id,
            employee_id,
            branch_id,
            assignment_id,
            invoice_datetime,
            gross,
            discount,
            rng.choice(payments),
            invoice_status,
        ))

    return headers, details


def export_sales(cursor, folder):
    exports = {
        "package_sales.csv": """
            SELECT ct.MaHD, ct.MaCTHD, hd.MaHV, ct.MaGoi, g.MaLoaiDV,
                   hd.NgayLap, ct.SoLuong, hd.TrangThai AS TrangThaiHD
            FROM dbo.CT_HOA_DON ct JOIN dbo.HOA_DON hd ON hd.MaHD = ct.MaHD
            JOIN dbo.GOI_DICH_VU g ON g.MaGoi = ct.MaGoi
            ORDER BY ct.MaHD, ct.MaCTHD
        """,
        "retail_sales.csv": """
            SELECT ct.MaHD, ct.MaCTHD, hd.MaCN, ct.MaSP, ct.SoLuong,
                   hd.NgayLap, hd.MaNVLap, hd.TrangThai AS TrangThaiHD
            FROM dbo.CT_HOA_DON ct JOIN dbo.HOA_DON hd ON hd.MaHD = ct.MaHD
            WHERE ct.MaSP IS NOT NULL
            ORDER BY ct.MaHD, ct.MaCTHD
        """,
    }
    files = []
    for name, query in exports.items():
        cursor.execute(query)
        first = cursor.fetchone()
        if first is None:
            continue
        file = folder / name
        with file.open("w", newline="", encoding="utf-8-sig") as stream:
            writer = csv.writer(stream, lineterminator="\n")
            writer.writerow(column[0] for column in cursor.description)
            writer.writerow(first)
            writer.writerows(cursor)
        files.append(file)
    return files


def seed(connection, args: argparse.Namespace, bcnf_connection=None) -> tuple[int, int]:
    cursor = connection.cursor()
    # Required for DML when the revenue view is indexed.
    cursor.execute("""
        SET NOCOUNT ON;
        SET ANSI_NULLS, ANSI_PADDING, ANSI_WARNINGS, ARITHABORT,
            CONCAT_NULL_YIELDS_NULL, QUOTED_IDENTIFIER ON;
        SET NUMERIC_ROUNDABORT OFF;
    """)
    if bcnf_connection is not None:
        bcnf_cursor_check = bcnf_connection.cursor()
        bcnf_cursor_check.execute(
            "SELECT COL_LENGTH('dbo.HOA_DON', 'MaCongTacLap'), OBJECT_ID(N'dbo.CT_HOA_DON', N'U'), CASE WHEN COL_LENGTH('dbo.HOA_DON','SoTienThucTra') IS NULL THEN 1 END"
        )
        bcnf_state = bcnf_cursor_check.fetchone()
        if any(value is None for value in bcnf_state):
            raise ValueError("Kết nối BCNF không đúng schema hóa đơn trong file 01.")
        bcnf_cursor_check.execute(
            "SELECT (SELECT COUNT_BIG(*) FROM dbo.HOA_DON), (SELECT COUNT_BIG(*) FROM dbo.CT_HOA_DON)"
        )
        if any(bcnf_cursor_check.fetchone()):
            raise ValueError("Bảng hóa đơn/chi tiết ở DB BCNF phải đang rỗng để nạp cặp dữ liệu đối chiếu.")
    cursor.execute(
        """
        SELECT
            OBJECT_ID(N'dbo.HOI_VIEN', N'U'),
            OBJECT_ID(N'dbo.NHAN_VIEN', N'U'),
            OBJECT_ID(N'dbo.CHI_NHANH', N'U'),
            OBJECT_ID(N'dbo.LICH_SU_CONG_TAC', N'U'),
            OBJECT_ID(N'dbo.HOA_DON', N'U'),
            OBJECT_ID(N'dbo.CT_HOA_DON', N'U'),
            OBJECT_ID(N'dbo.TON_KHO', N'U'),
            OBJECT_ID(N'dbo.CHI_TIEU_THANG_HOI_VIEN', N'U'),
            OBJECT_ID(N'dbo.THONG_KE_DOANH_THU_NGAY', N'U'),
            OBJECT_ID(N'dbo.LICH_SU_DIEM_HANG', N'U'),
            OBJECT_ID(N'dbo.HANG_HOI_VIEN', N'U')
        """
    )
    objects = cursor.fetchone()
    if any(value is None for value in objects):
        raise ValueError(
            "Thiếu bảng thành viên/nhân sự hoặc bảng hóa đơn/tổng hợp; "
            "hãy chạy schema và nạp dữ liệu nền trước."
        )

    cursor.execute(
        """
        SELECT
            (SELECT COUNT_BIG(*) FROM dbo.HOA_DON),
            (SELECT COUNT_BIG(*) FROM dbo.CT_HOA_DON),
            (SELECT COUNT_BIG(*) FROM dbo.CHI_TIEU_THANG_HOI_VIEN),
            (SELECT COUNT_BIG(*) FROM dbo.THONG_KE_DOANH_THU_NGAY)
        """
    )
    counts = cursor.fetchone()
    if any(count != 0 for count in counts):
        raise ValueError(
            "Các bảng hóa đơn và tổng hợp phải đang rỗng. Script không xóa dữ liệu hiện có; "
            "hãy dùng một database thử nghiệm mới."
        )

    members, member_dates, packages, products_by_branch, dates, staff_by_day = fetch_reference_data(
        cursor, args.start_date, args.end_date
    )
    rng = random.Random(args.seed)
    if args.invoices == DEFAULT_INVOICES and args.details == DEFAULT_DETAILS and (not packages or not products_by_branch):
        raise ValueError("Bộ đầy đủ cần cả gói và sản phẩm. Nạp danh mục và kho trước.")
    plan = invoice_plan(args, rng, dates)
    cursor.fast_executemany = True
    bcnf_cursor = bcnf_connection.cursor() if bcnf_connection is not None else None
    if bcnf_cursor is not None:
        bcnf_cursor.fast_executemany = True

    # Bypass invoice triggers during the load. Clear the flag before backfilling.
    cursor.execute("EXEC sys.sp_set_session_context @key=N'IsBulkSeeding', @value=1")
    invoice_insert = """
        INSERT dbo.HOA_DON
            (MaHD, MaHV, MaNVLap, MaCN, MaCongTacLap, NgayLap, TongTien, GiamGia, HinhThucThanhToan, TrangThai)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    """
    detail_insert = """
        INSERT dbo.CT_HOA_DON (MaHD, MaCTHD, MaGoi, MaSP, SoLuong, DonGiaBan)
        VALUES (?, ?, ?, ?, ?, ?)
    """

    for batch_start in range(0, args.invoices, args.batch_size):
        batch_stop = min(batch_start + args.batch_size, args.invoices)
        headers, details = generate_batch(
            batch_start, batch_stop, plan, rng,
            members, member_dates, packages, products_by_branch, staff_by_day
        )
        cursor.executemany(invoice_insert, headers)
        cursor.executemany(detail_insert, details)
        if bcnf_cursor is not None:
            bcnf_cursor.executemany(invoice_insert, headers)
            bcnf_cursor.executemany(detail_insert, details)
        print(f"Đã nạp {batch_stop:,}/{args.invoices:,} hóa đơn", flush=True)

    cursor.execute("EXEC sys.sp_set_session_context @key=N'IsBulkSeeding', @value=NULL")

    cursor.execute(
        """
        DECLARE @AsOf DATETIME2(0) = SYSDATETIME();
        INSERT dbo.CHI_TIEU_THANG_HOI_VIEN
            (MaHV, NamThang, TongChiTieuThang, SoHoaDonHopLe)
        SELECT MaHV,
               CONVERT(CHAR(6), NgayLap, 112),
               SUM(SoTienThucTra),
               COUNT_BIG(*)
        FROM dbo.HOA_DON
        WHERE TrangThai = N'Đã thanh toán'
        GROUP BY MaHV, CONVERT(CHAR(6), NgayLap, 112)
        HAVING COUNT_BIG(*) > 0;

        INSERT dbo.THONG_KE_DOANH_THU_NGAY
            (Ngay, MaCN, SoHoaDonThanhToan, TongTienHang, TongGiamGia)
        SELECT CAST(NgayLap AS DATE), MaCN, COUNT(*), SUM(TongTien), SUM(GiamGia)
        FROM dbo.HOA_DON
        WHERE TrangThai = N'Đã thanh toán'
        GROUP BY CAST(NgayLap AS DATE), MaCN;

        -- Ghi lịch sử điểm một lần cho mỗi sự kiện của hóa đơn.
        INSERT dbo.LICH_SU_DIEM_HANG (MaHV, MaHD, LoaiSuKien, DiemThayDoi, TienThayDoi)
        SELECT MaHV, MaHD, 'PAYMENT', CONVERT(INT, FLOOR(SoTienThucTra / 100000.0)), SoTienThucTra
        FROM dbo.HOA_DON
        WHERE TrangThai IN (N'Đã thanh toán', N'Đã hoàn tiền');

        INSERT dbo.LICH_SU_DIEM_HANG (MaHV, MaHD, LoaiSuKien, DiemThayDoi, TienThayDoi)
        SELECT MaHV, MaHD, 'REFUND', -CONVERT(INT, FLOOR(SoTienThucTra / 100000.0)), SoTienThucTra
        FROM dbo.HOA_DON
        WHERE TrangThai = N'Đã hoàn tiền';

        ;WITH ChiTieu AS (
            SELECT hv.MaHV,
                   COALESCE(SUM(CASE WHEN hd.TrangThai = N'Đã thanh toán'
                                          AND hd.NgayLap >= DATEADD(MONTH, -12, @AsOf)
                                          AND hd.NgayLap <= @AsOf
                                     THEN hd.SoTienThucTra ELSE 0 END), 0) AS Tong12Thang,
                   COALESCE(SUM(CASE WHEN hd.TrangThai = N'Đã thanh toán'
                                     THEN FLOOR(hd.SoTienThucTra / 100000.0) ELSE 0 END), 0) AS Diem
            FROM dbo.HOI_VIEN hv
            LEFT JOIN dbo.HOA_DON hd ON hd.MaHV = hv.MaHV
            GROUP BY hv.MaHV
        )
        UPDATE hv
        SET hv.DiemLoyalty = CONVERT(INT, c.Diem),
            hv.ChiTieu12ThangHienTai = c.Tong12Thang,
            hv.MaHang = tier.MaHang
        FROM dbo.HOI_VIEN hv
        JOIN ChiTieu c ON c.MaHV = hv.MaHV
        CROSS APPLY (
            SELECT TOP (1) h.MaHang
            FROM dbo.HANG_HOI_VIEN h
            WHERE h.NguongChiTieu <= c.Tong12Thang
            ORDER BY h.NguongChiTieu DESC
        ) tier;
        """
    )

    cursor.execute("SELECT COUNT_BIG(*) FROM dbo.HOA_DON")
    invoices_written = int(cursor.fetchone()[0])
    cursor.execute("SELECT COUNT_BIG(*) FROM dbo.CT_HOA_DON")
    details_written = int(cursor.fetchone()[0])
    if (invoices_written, details_written) != (args.invoices, args.details):
        raise ValueError("Số hóa đơn hoặc chi tiết nạp vào DB vật lý bị lệch.")
    if bcnf_cursor is not None:
        bcnf_cursor.execute("""
            SELECT (SELECT COUNT_BIG(*) FROM dbo.HOA_DON), (SELECT COUNT_BIG(*) FROM dbo.CT_HOA_DON),
                   (SELECT COUNT_BIG(*) FROM dbo.HOA_DON hd
                    JOIN dbo.HOI_VIEN hv ON hv.MaHV = hd.MaHV
                    JOIN dbo.LICH_SU_CONG_TAC ls ON ls.MaCongTac = hd.MaCongTacLap
                    WHERE hd.NgayLap < hv.NgayDangKy OR hd.NgayLap < ls.TuLuc OR hd.NgayLap >= ls.DenLuc)
        """)
        if tuple(bcnf_cursor.fetchone()) != (args.invoices, args.details, 0):
            raise ValueError("Số dòng, ngày đăng ký hoặc công tác bên BCNF không khớp.")

    # Only publish complete CSVs. A header-only package file breaks the registration loader.
    folder = Path(__file__).resolve().parent / "handoff"
    folder.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=folder) as tmp:
        files = export_sales(cursor, Path(tmp))
        connection.commit()
        if bcnf_connection is not None:
            try:
                bcnf_connection.commit()
            except Exception as exc:
                raise RuntimeError("DB vật lý đã commit. Kiểm tra lại DB BCNF trước khi chạy lại.") from exc
        for file in files:
            file.replace(folder / file.name)
    return invoices_written, details_written


def main() -> int:
    args = parse_args()
    try:
        require_valid_args(args)
        connection_string = os.environ.get("FITLIFE_ODBC_CONNECTION")
        if not connection_string:
            raise ValueError("Hãy đặt biến môi trường FITLIFE_ODBC_CONNECTION trước khi chạy.")
        try:
            import pyodbc
        except ImportError as exc:
            raise RuntimeError("Thiếu pyodbc; cài bằng: python -m pip install pyodbc") from exc

        bcnf_string = os.environ.get("FITLIFE_ODBC_CONNECTION_BCNF")
        if args.also_bcnf and not bcnf_string:
            raise ValueError("Hãy đặt FITLIFE_ODBC_CONNECTION_BCNF để nạp DB FitLifeHub_BCNF_Old.")
        connection = pyodbc.connect(connection_string, autocommit=False)
        bcnf_connection = None
        try:
            if args.also_bcnf:
                bcnf_connection = pyodbc.connect(bcnf_string, autocommit=False)
            invoice_count, detail_count = seed(connection, args, bcnf_connection)
        except Exception:
            connection.rollback()
            if bcnf_connection is not None:
                bcnf_connection.rollback()
            raise
        finally:
            connection.close()
            if bcnf_connection is not None:
                bcnf_connection.close()

        print(f"Hoàn tất: {invoice_count:,} hóa đơn, {detail_count:,} chi tiết.")
        print("Đã backfill điểm, hạng, chi tiêu tháng và doanh thu ngày.")
        return 0
    except Exception as exc:
        print(f"Lỗi: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
