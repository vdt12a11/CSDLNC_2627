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
    cursor.execute("SELECT MaHV, NgayDangKy FROM dbo.HOI_VIEN ORDER BY NgayDangKy, MaHV")
    members = [(row[0], row[1].date() if isinstance(row[1], datetime) else row[1]) for row in cursor.fetchall()]
    member_dates = [row[1] for row in members]

    cursor.execute("SELECT MaGoi, MaLoaiDV, Gia FROM dbo.GOI_DICH_VU WHERE TrangThai = N'Đang bán'")
    packages = [(row[0], row[1], Decimal(row[2])) for row in cursor.fetchall()]

    cursor.execute(
        """
        SELECT tk.MaCN, sp.MaSP, sp.GiaBan, tk.SoLuong
        FROM dbo.TON_KHO tk
        JOIN dbo.SAN_PHAM_BAN_LE sp ON sp.MaSP = tk.MaSP
        WHERE sp.TrangThai = N'Đang bán' AND tk.TrangThai = N'Đang bán' AND tk.SoLuong > 0
        """
    )
    products_by_branch = {}
    stock_remaining = {}
    for row in cursor.fetchall():
        branch_id, product_id, price, stock = row
        products_by_branch.setdefault(branch_id, []).append((product_id, Decimal(price)))
        stock_remaining[(branch_id, product_id)] = int(stock)

    # Use the employee's branch assignment that was valid on the invoice date.
    cursor.execute(
        """
        SELECT ls.MaNV, ls.MaCN, ls.MaCongTac, ls.TuLuc, ls.DenLuc,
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
            (row[0], row[1], row[2])
            for row in histories
            if row[3] <= day_start
            and (row[4] is None or row[4] >= day_end)
            and row[5] <= day_start
            and (row[6] is None or row[6] >= day_end)
        ]

    if not members:
        raise ValueError("dbo.HOI_VIEN chưa có hội viên; hãy nạp dữ liệu hội viên trước.")
    if not packages and not products_by_branch:
        raise ValueError("Cần có ít nhất một gói dịch vụ hoặc sản phẩm đang bán.")
    if not any(staff_by_day.values()):
        raise ValueError("Không tìm thấy nhân viên đang công tác tại chi nhánh hoạt động trong khoảng ngày.")
    dates = [day for day in dates if bisect_right(member_dates, day) > 0]
    valid_days = set(dates)
    staff_by_day = {day: staff for day, staff in staff_by_day.items() if day in valid_days}
    if not dates:
        raise ValueError("Không có ngày nào trong khoảng sinh dữ liệu mà đã có hội viên đăng ký.")
    empty_days = [day.isoformat() for day, staff in staff_by_day.items() if not staff]
    if empty_days:
        raise ValueError(
            "Không có nhân viên hợp lệ trong các ngày: " + ", ".join(empty_days[:5])
            + (" …" if len(empty_days) > 5 else "")
        )

    branches_used = {branch_id for staff in staff_by_day.values() for _, branch_id, _ in staff}
    if not packages:
        no_stock_branches = sorted(branch for branch in branches_used if not products_by_branch.get(branch))
        if no_stock_branches:
            raise ValueError("Các chi nhánh này không có sản phẩm còn hàng: " + ", ".join(no_stock_branches[:5]))

    return members, member_dates, packages, products_by_branch, stock_remaining, dates, staff_by_day


def money(value: Decimal) -> Decimal:
    return value.quantize(MONEY_CENT, rounding=ROUND_HALF_UP)


def choose_line(rng: random.Random, packages, branch_products, stock_remaining,
                branch_id: str, line_no: int, invoice_id: str, reduce_stock: bool):
    branch_stock = branch_products.get(branch_id, [])
    usable_products = branch_stock
    use_package = bool(packages) and (not usable_products or rng.random() < 0.58)
    if use_package:
        item_id, _service_type, unit_price = rng.choice(packages)
        quantity = 1
        return (invoice_id, line_no, item_id, None, quantity, unit_price), money(unit_price * quantity)
    item_id, unit_price = rng.choice(usable_products)
    quantity = rng.randint(1, 4)
    return (invoice_id, line_no, None, item_id, quantity, unit_price), money(unit_price * quantity)


def generate_batch(start_index: int, stop_index: int, two_line_count: int,
                   rng: random.Random, members, member_dates, packages, products_by_branch,
                   stock_remaining, dates, staff_by_day):
    headers = []
    details = []
    statuses = ["Đã thanh toán", "Chờ thanh toán", "Đã hủy", "Đã hoàn tiền"]
    status_weights = [78, 10, 8, 4]
    payments = ["Tiền mặt", "VNPay", "Thẻ"]

    for index in range(start_index, stop_index):
        invoice_id = f"HD{index + 1:07d}"
        item_count = 2 if index < two_line_count else 1
        invoice_day = rng.choice(dates)
        employee_id, branch_id, assignment_id = rng.choice(staff_by_day[invoice_day])
        invoice_status = rng.choices(statuses, weights=status_weights, k=1)[0]
        eligible_members = bisect_right(member_dates, invoice_day)
        if eligible_members == 0:
            raise ValueError(f"Không có hội viên đăng ký trước hoặc trong ngày {invoice_day}.")
        member_id = members[rng.randrange(eligible_members)][0]
        gross = Decimal("0.00")

        for line_no in range(1, item_count + 1):
            line, amount = choose_line(
                rng, packages, products_by_branch, stock_remaining,
                branch_id, line_no, invoice_id, invoice_status == "Đã thanh toán"
            )
            details.append(line)
            gross += amount

        discount_percent = rng.choice((0, 0, 0, 5, 10, 15))
        discount = money(gross * Decimal(discount_percent) / Decimal(100))
        # Evening dates are spread over the full reporting window, including quarters.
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


def seed(connection, args: argparse.Namespace, bcnf_connection=None) -> tuple[int, int]:
    cursor = connection.cursor()
    if bcnf_connection is not None:
        bcnf_cursor_check = bcnf_connection.cursor()
        bcnf_cursor_check.execute(
            "SELECT OBJECT_ID(N'dbo.HOA_DON', N'U'), OBJECT_ID(N'dbo.CT_HOA_DON', N'U')"
        )
        bcnf_state = bcnf_cursor_check.fetchone()
        if any(value is None for value in bcnf_state):
            raise ValueError("DB BCNF thiếu dbo.HOA_DON hoặc dbo.CT_HOA_DON.")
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

    members, member_dates, packages, products_by_branch, stock_remaining, dates, staff_by_day = fetch_reference_data(
        cursor, args.start_date, args.end_date
    )
    rng = random.Random(args.seed)
    two_line_count = args.details - args.invoices
    cursor.fast_executemany = True
    bcnf_cursor = bcnf_connection.cursor() if bcnf_connection is not None else None
    package_types = {package_id: service_type for package_id, service_type, _price in packages}
    handoff_rows = []
    retail_handoff_rows = []

    # The invoice triggers explicitly skip work during bulk seeding. Rebuild the
    # summary tables set-wise after loading, then clear the session flag.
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
            batch_start, batch_stop, two_line_count, rng,
            members, member_dates, packages, products_by_branch, stock_remaining, dates, staff_by_day
        )
        cursor.executemany(invoice_insert, headers)
        cursor.executemany(detail_insert, details)
        if bcnf_cursor is not None:
            bcnf_cursor.fast_executemany = True
            bcnf_cursor.executemany(invoice_insert, headers)
            bcnf_cursor.executemany(detail_insert, details)
        headers_by_id = {row[0]: row for row in headers}
        for detail in details:
            header = headers_by_id[detail[0]]
            if detail[2] is not None:
                handoff_rows.append((detail[0], detail[1], header[1], detail[2],
                                     package_types[detail[2]], header[5], detail[4], header[9]))
            else:
                retail_handoff_rows.append((detail[0], detail[1], header[3], detail[3],
                                            detail[4], header[5], header[2], header[9]))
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

        -- Nap vet diem theo tung hoa don de tranh trigger chay lap khi bulk seed.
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
    connection.commit()
    if bcnf_connection is not None:
        bcnf_connection.commit()
    output_path = Path(__file__).resolve().parent / "handoff" / "package_sales.csv"
    output_path.parent.mkdir(parents=True, exist_ok=True)
    with output_path.open("w", newline="", encoding="utf-8-sig") as csv_file:
        writer = csv.writer(csv_file)
        writer.writerow(("MaHD", "MaCTHD", "MaHV", "MaGoi", "MaLoaiDV", "NgayLap", "SoLuong", "TrangThaiHD"))
        writer.writerows(handoff_rows)
    retail_output = output_path.with_name("retail_sales.csv")
    with retail_output.open("w", newline="", encoding="utf-8-sig") as csv_file:
        writer = csv.writer(csv_file)
        writer.writerow(("MaHD", "MaCTHD", "MaCN", "MaSP", "SoLuong", "NgayLap", "MaNVLap", "TrangThaiHD"))
        writer.writerows(retail_handoff_rows)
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
        bcnf_connection = None
        if args.also_bcnf:
            bcnf_string = os.environ.get("FITLIFE_ODBC_CONNECTION_BCNF")
            if not bcnf_string:
                raise ValueError("Hãy đặt FITLIFE_ODBC_CONNECTION_BCNF để nạp DB FitLifeHub_BCNF_Old.")
            bcnf_connection = pyodbc.connect(bcnf_string, autocommit=False)
        try:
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
