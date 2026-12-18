#!/usr/bin/env python3
"""Generate invoice data and rebuild invoice-derived summaries in SQL Server.

The connection string is read from FITLIFE_ODBC_CONNECTION. The script targets
the physical database whose connection string is provided and expects the
member, employee, branch, package, product, invoice, and summary tables to exist.
"""

from __future__ import annotations

import argparse
import os
import random
import sys
from datetime import date, datetime, time, timedelta
from decimal import Decimal, ROUND_HALF_UP


DEFAULT_INVOICES = 180_000
DEFAULT_DETAILS = 300_000
DEFAULT_SEED = 20261218
DEFAULT_START = date(2025, 1, 1)
DEFAULT_END = date(2026, 12, 18)
MONEY_CENT = Decimal("0.01")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--invoices", type=int, default=DEFAULT_INVOICES)
    parser.add_argument("--details", type=int, default=DEFAULT_DETAILS)
    parser.add_argument("--seed", type=int, default=DEFAULT_SEED)
    parser.add_argument("--batch-size", type=int, default=2_000)
    parser.add_argument("--start-date", type=date.fromisoformat, default=DEFAULT_START)
    parser.add_argument("--end-date", type=date.fromisoformat, default=DEFAULT_END)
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
    cursor.execute("SELECT MaHV FROM dbo.HOI_VIEN ORDER BY MaHV")
    members = [row[0] for row in cursor.fetchall()]

    cursor.execute("SELECT MaGoi, Gia FROM dbo.GOI_DICH_VU WHERE TrangThai = N'Đang bán'")
    packages = [(row[0], Decimal(row[1])) for row in cursor.fetchall()]

    cursor.execute("SELECT MaSP, GiaBan FROM dbo.SAN_PHAM_BAN_LE WHERE TrangThai = N'Đang bán'")
    products = [(row[0], Decimal(row[1])) for row in cursor.fetchall()]

    # Use the employee's branch assignment that was valid on the invoice date.
    cursor.execute(
        """
        SELECT ls.MaNV, ls.MaCN, ls.TuLuc, ls.DenLuc,
               nv.ThoiDiemVaoLam, nv.ThoiDiemNghiViec
        FROM dbo.LICH_SU_CONG_TAC AS ls
        JOIN dbo.NHAN_VIEN AS nv ON nv.MaNV = ls.MaNV
        JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = ls.MaCN
        WHERE cn.TrangThai = N'Hoạt động'
        """
    )
    histories = cursor.fetchall()
    dates = date_range(start_date, end_date)
    staff_by_day = {}
    for day in dates:
        day_start = datetime.combine(day, time.min)
        day_end = day_start + timedelta(days=1)
        staff_by_day[day] = [
            (row[0], row[1])
            for row in histories
            if row[2] <= day_start
            and (row[3] is None or row[3] >= day_end)
            and row[4] <= day_start
            and (row[5] is None or row[5] >= day_end)
        ]

    if not members:
        raise ValueError("dbo.HOI_VIEN chưa có hội viên; hãy nạp dữ liệu hội viên trước.")
    if not packages and not products:
        raise ValueError("Cần có ít nhất một gói dịch vụ hoặc sản phẩm đang bán.")
    if not any(staff_by_day.values()):
        raise ValueError("Không tìm thấy nhân viên đang công tác tại chi nhánh hoạt động trong khoảng ngày.")
    empty_days = [day.isoformat() for day, staff in staff_by_day.items() if not staff]
    if empty_days:
        raise ValueError(
            "Không có nhân viên hợp lệ trong các ngày: " + ", ".join(empty_days[:5])
            + (" …" if len(empty_days) > 5 else "")
        )

    return members, packages, products, dates, staff_by_day


def money(value: Decimal) -> Decimal:
    return value.quantize(MONEY_CENT, rounding=ROUND_HALF_UP)


def choose_line(rng: random.Random, packages, products, line_no: int, invoice_id: str):
    use_package = bool(packages) and (not products or rng.random() < 0.58)
    if use_package:
        item_id, unit_price = rng.choice(packages)
        quantity = 1
        return (invoice_id, line_no, item_id, None, quantity, unit_price), money(unit_price * quantity)
    item_id, unit_price = rng.choice(products)
    quantity = rng.randint(1, 4)
    return (invoice_id, line_no, None, item_id, quantity, unit_price), money(unit_price * quantity)


def generate_batch(start_index: int, stop_index: int, two_line_count: int,
                   rng: random.Random, members, packages, products, dates, staff_by_day):
    headers = []
    details = []
    statuses = ["Đã thanh toán", "Chờ thanh toán", "Đã hủy", "Đã hoàn tiền"]
    status_weights = [78, 10, 8, 4]
    payments = ["Tiền mặt", "VNPay", "Thẻ"]

    for index in range(start_index, stop_index):
        invoice_id = f"TAIHD{index + 1:07d}"
        item_count = 2 if index < two_line_count else 1
        invoice_day = rng.choice(dates)
        employee_id, branch_id = rng.choice(staff_by_day[invoice_day])
        gross = Decimal("0.00")

        for line_no in range(1, item_count + 1):
            line, amount = choose_line(rng, packages, products, line_no, invoice_id)
            details.append(line)
            gross += amount

        discount_percent = rng.choice((0, 0, 0, 5, 10, 15))
        discount = money(gross * Decimal(discount_percent) / Decimal(100))
        invoice_status = rng.choices(statuses, weights=status_weights, k=1)[0]
        # Evening dates are spread over the full reporting window, including quarters.
        invoice_time = time(rng.randrange(8, 22), rng.randrange(0, 60), rng.randrange(0, 60))
        invoice_datetime = datetime.combine(invoice_day, invoice_time)
        headers.append((
            invoice_id,
            rng.choice(members),
            employee_id,
            branch_id,
            invoice_datetime,
            gross,
            discount,
            rng.choice(payments),
            invoice_status,
        ))

    return headers, details


def seed(connection, args: argparse.Namespace) -> tuple[int, int]:
    cursor = connection.cursor()
    cursor.execute(
        """
        SELECT
            OBJECT_ID(N'dbo.HOI_VIEN', N'U'),
            OBJECT_ID(N'dbo.NHAN_VIEN', N'U'),
            OBJECT_ID(N'dbo.CHI_NHANH', N'U'),
            OBJECT_ID(N'dbo.LICH_SU_CONG_TAC', N'U'),
            OBJECT_ID(N'dbo.HOA_DON', N'U'),
            OBJECT_ID(N'dbo.CT_HOA_DON', N'U'),
            OBJECT_ID(N'dbo.CHI_TIEU_THANG_HOI_VIEN', N'U'),
            OBJECT_ID(N'dbo.THONG_KE_DOANH_THU', N'U')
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
            (SELECT COUNT_BIG(*) FROM dbo.THONG_KE_DOANH_THU)
        """
    )
    counts = cursor.fetchone()
    if any(count != 0 for count in counts):
        raise ValueError(
            "Các bảng hóa đơn và tổng hợp phải đang rỗng. Script không xóa dữ liệu hiện có; "
            "hãy dùng một database thử nghiệm mới."
        )

    members, packages, products, dates, staff_by_day = fetch_reference_data(
        cursor, args.start_date, args.end_date
    )
    rng = random.Random(args.seed)
    two_line_count = args.details - args.invoices
    cursor.fast_executemany = True

    # The invoice triggers explicitly skip work during bulk seeding. Rebuild the
    # summary tables set-wise after loading, then clear the session flag.
    cursor.execute("EXEC sys.sp_set_session_context @key=N'IsBulkSeeding', @value=1")
    invoice_insert = """
        INSERT dbo.HOA_DON
            (MaHD, MaHV, MaNVLap, MaCN, NgayLap, TongTien, GiamGia, HinhThucThanhToan, TrangThai)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    """
    detail_insert = """
        INSERT dbo.CT_HOA_DON (MaHD, MaCTHD, MaGoi, MaSP, SoLuong, DonGiaBan)
        VALUES (?, ?, ?, ?, ?, ?)
    """

    for batch_start in range(0, args.invoices, args.batch_size):
        batch_stop = min(batch_start + args.batch_size, args.invoices)
        headers, details = generate_batch(
            batch_start, batch_stop, two_line_count, rng,
            members, packages, products, dates, staff_by_day
        )
        cursor.executemany(invoice_insert, headers)
        cursor.executemany(detail_insert, details)
        print(f"Đã nạp {batch_stop:,}/{args.invoices:,} hóa đơn", flush=True)

    cursor.execute("EXEC sys.sp_set_session_context @key=N'IsBulkSeeding', @value=NULL")

    cursor.execute(
        """
        INSERT dbo.CHI_TIEU_THANG_HOI_VIEN (MaHV, Thang, TongChiTieu)
        SELECT MaHV,
               DATEFROMPARTS(YEAR(NgayLap), MONTH(NgayLap), 1),
               SUM(SoTienThucTra)
        FROM dbo.HOA_DON
        WHERE TrangThai = N'Đã thanh toán'
        GROUP BY MaHV, DATEFROMPARTS(YEAR(NgayLap), MONTH(NgayLap), 1)
        HAVING SUM(SoTienThucTra) > 0;

        INSERT dbo.THONG_KE_DOANH_THU
            (Ngay, MaCN, SoHoaDonThanhToan, TongTienHang, TongGiamGia)
        SELECT CAST(NgayLap AS DATE), MaCN, COUNT(*), SUM(TongTien), SUM(GiamGia)
        FROM dbo.HOA_DON
        WHERE TrangThai = N'Đã thanh toán'
        GROUP BY CAST(NgayLap AS DATE), MaCN;
        """
    )

    cursor.execute("SELECT COUNT_BIG(*) FROM dbo.HOA_DON")
    invoices_written = int(cursor.fetchone()[0])
    cursor.execute("SELECT COUNT_BIG(*) FROM dbo.CT_HOA_DON")
    details_written = int(cursor.fetchone()[0])
    connection.commit()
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

        connection = pyodbc.connect(connection_string, autocommit=False)
        try:
            invoice_count, detail_count = seed(connection, args)
        except Exception:
            connection.rollback()
            raise
        finally:
            connection.close()

        print(f"Hoàn tất: {invoice_count:,} hóa đơn, {detail_count:,} chi tiết.")
        print("Đã tổng hợp chi tiêu tháng hội viên và doanh thu từ hóa đơn đã thanh toán.")
        return 0
    except Exception as exc:
        print(f"Lỗi: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
