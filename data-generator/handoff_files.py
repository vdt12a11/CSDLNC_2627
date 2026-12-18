"""Xuất mã và khoảng thời gian để nối các phân hệ, không chia sẻ hồ sơ cá nhân."""
import csv
from hieu_data import COACH, transfer_cases


def handoff_rows(data):
    services = dict(data["LOAI_DICH_VU"])
    work = data["LICH_SU_CONG_TAC"]
    current = {r[1]: r[2] for r in work if r[5] is None}
    coaches = {r[0] for r in data["NHAN_VIEN"] if r[3] == COACH}
    yield "member_ids", "MaHV NgayDangKy TrangThai", (
        (r[0], r[7], r[8]) for r in data["HOI_VIEN"])
    yield "branch_ids", "MaCN GioMoCua GioDongCua SucChuaToiDa", (
        (r[0], *r[4:7]) for r in data["CHI_NHANH"])
    yield "employee_ids", "MaNV ChucVu MaCNHienTai", (
        (r[0], r[3], current[r[0]]) for r in data["NHAN_VIEN"])
    yield "employee_work_history", "MaNV MaCN MaCongTac ChucVu TuLuc DenLuc", (
        (r[1], r[2], r[0], *r[3:6]) for r in work)
    yield "pt_work_history", "MaNV MaCN MaCongTac TuLuc DenLuc", (
        (r[1], r[2], r[0], r[4], r[5]) for r in work if r[1] in coaches)
    yield "pt_salary_history", "MaNV MaLuong TuLuc DenLuc DonGiaHoaHongPT", (
        (r[1], r[0], r[2], r[3], r[5]) for r in data["LICH_SU_LUONG"] if r[1] in coaches)
    yield "pt_transfer_demo", ("MaNV MaCNTruoc MaCNSau MaCongTacTruoc MaCongTacSau "
                               "ThoiDiemChuyen ThoiDiemDoiDonGia DonGiaTruoc DonGiaSau"), transfer_cases(data)
    yield "branch_services", "MaCungCap MaCN MaLoaiDV TenLoaiDV TuLuc DenLuc", (
        (key, cn, code, services[code], start, end)
        for key, cn, code, start, end in data["DICH_VU_CHI_NHANH"])


def export_handoff(data, folder):
    folder.mkdir(exist_ok=True, parents=True)
    for name, fields, rows in handoff_rows(data):
        with (folder / (name + ".csv")).open("w", encoding="utf-8-sig", newline="") as file:
            out = csv.writer(file, lineterminator="\n")
            out.writerow(fields.split())
            out.writerows(rows)
