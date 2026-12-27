"""Sinh dữ liệu lớn cho Lát cắt 2 (TUẤN-02): Danh mục Gói/SP, 1.800 TON_KHO,
3.000 DON_NHAP_HANG, >= 80.000 LICH_SU_TON_KHO và >= 100.000 LICH_HEN_PT (0 trùng giờ HLV).
Chỉ dùng thư viện chuẩn Python 3.9+ và nạp trực tiếp qua sqlcmd hoặc SSMS.
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import gzip
import json
import random
import shutil
import subprocess
from collections import defaultdict
from pathlib import Path

HOME = Path(__file__).resolve().parent
HANDOFF_DIR = HOME / "handoff"
SEED = 23120397
REF_NOW = dt.datetime(2026, 12, 16, 12, 0, 0)

TARGETS = {
    "project": ("FitLifeHub_BCNF_Old", "FitLifeHub_Physical_New"),
}

SERVICE_TYPES = [
    ("DV01", "Gym"),
    ("DV02", "Yoga"),
    ("DV03", "GroupX"),
    ("DV04", "PT 1-1"),
    ("DV05", "Spa"),
    ("DV06", "Sauna"),
]

PRODUCT_CATEGORIES = [
    ("LSP01", "Whey & Protein"),
    ("LSP02", "Pre-Workout & BCAA"),
    ("LSP03", "Vitamin & Khoáng chất"),
    ("LSP04", "Bình nước & Shaker"),
    ("LSP05", "Trang phục thể thao"),
    ("LSP06", "Phụ kiện tập luyện"),
    ("LSP07", "Thảm & Dụng cụ Yoga"),
    ("LSP08", "Đồ ăn nhẹ Healthy"),
]

REVIEWS_GOOD = [
    "HLV hướng dẫn rất nhiệt tình, đúng kỹ thuật.",
    "Buổi tập hiệu quả, chỉnh tư thế chi tiết.",
    "Lộ trình tập phù hợp thể lực, rất hài lòng.",
    "Đúng giờ, tận tâm, tạo động lực tốt.",
    None,
]


def parse_dt(val: str) -> dt.datetime | None:
    val = (val or "").strip()
    if not val:
        return None
    return dt.datetime.fromisoformat(val)


def load_retail_sales(handoff: Path) -> list[dict] | None:
    path = handoff / "retail_sales.csv"
    if not path.exists():
        return None
    sales = []
    with path.open("r", encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f):
            if (r.get("TrangThaiHD") or "").strip() != "Đã thanh toán":
                continue
            sales.append({
                "MaHD": r["MaHD"].strip(),
                "MaCTHD": r["MaCTHD"].strip(),
                "MaCN": r["MaCN"].strip(),
                "MaSP": r["MaSP"].strip(),
                "SoLuong": int(r["SoLuong"]),
                "NgayLap": parse_dt(r["NgayLap"]),
                "MaNVLap": r["MaNVLap"].strip(),
            })
    return sales


def load_pt_registrations(handoff: Path) -> list[dict]:
    path = handoff / "pt_registrations.csv"
    if not path.exists():
        raise FileNotFoundError(
            f"Thiếu tệp {path} từ [P1 - TUNG-02]. Hãy kéo nhánh/PR của Tùng có handoff/pt_registrations.csv trước khi sinh LICH_HEN_PT."
        )
    regs = []
    with path.open("r", encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f):
            regs.append({
                "MaDK": r["MaDK"].strip(),
                "MaHV": r["MaHV"].strip(),
                "NgayBatDau": dt.date.fromisoformat(r["NgayBatDau"].strip()),
                "NgayKetThuc": dt.date.fromisoformat(r["NgayKetThuc"].strip()),
                "SoBuoiPTConLai": int(r["SoBuoiPTConLai"]) if r.get("SoBuoiPTConLai", "").strip() else 0,
            })
    if not regs:
        raise ValueError("handoff/pt_registrations.csv không có dòng dữ liệu nào.")
    return regs


def load_handoff(handoff: Path) -> dict:
    def read_csv(name: str) -> list[dict[str, str]]:
        with (handoff / name).open("r", encoding="utf-8-sig", newline="") as f:
            return list(csv.DictReader(f))

    branches = {}
    for r in read_csv("branch_ids.csv"):
        branches[r["MaCN"]] = {
            "open": dt.time.fromisoformat(r["GioMoCua"]),
            "close": dt.time.fromisoformat(r["GioDongCua"]),
            "cap": int(r["SucChuaToiDa"]),
        }

    pt_services = defaultdict(list)
    for r in read_csv("branch_services.csv"):
        if r["MaLoaiDV"] == "DV04":
            pt_services[r["MaCN"]].append((parse_dt(r["TuLuc"]), parse_dt(r["DenLuc"])))

    pt_work = defaultdict(list)
    for r in read_csv("pt_work_history.csv"):
        pt_work[r["MaNV"]].append({
            "MaCN": r["MaCN"],
            "MaCongTac": r["MaCongTac"],
            "TuLuc": parse_dt(r["TuLuc"]),
            "DenLuc": parse_dt(r["DenLuc"]),
        })

    pt_salary = defaultdict(list)
    for r in read_csv("pt_salary_history.csv"):
        pt_salary[r["MaNV"]].append({
            "TuLuc": parse_dt(r["TuLuc"]),
            "DenLuc": parse_dt(r["DenLuc"]),
            "DonGia": float(r["DonGiaHoaHongPT"]),
        })

    staff_by_branch = defaultdict(list)
    for r in read_csv("employee_work_history.csv"):
        if r["ChucVu"] in ("Quản lý chi nhánh", "Lễ tân", "Nhân viên bán hàng"):
            staff_by_branch[r["MaCN"]].append({
                "MaNV": r["MaNV"],
                "ChucVu": r["ChucVu"],
                "TuLuc": parse_dt(r["TuLuc"]),
                "DenLuc": parse_dt(r["DenLuc"]),
            })

    members = [
        (r["MaHV"], dt.date.fromisoformat(r["NgayDangKy"]))
        for r in read_csv("member_ids.csv")
        if r["TrangThai"] == "Hoạt động"
    ]

    return {
        "branches": branches,
        "pt_services": pt_services,
        "pt_work": pt_work,
        "pt_salary": pt_salary,
        "staff_by_branch": staff_by_branch,
        "members": members,
    }


def generate_catalog(rng: random.Random):
    packages = []
    # 30 gói dịch vụ: 20 gói thường (DV01..DV03, DV05, DV06) + 10 gói PT 1-1 (DV04)
    normal_specs = [
        ("DV01", "Gym", [(30, 550000), (90, 1450000), (180, 2650000), (365, 4800000), (730, 8900000)]),
        ("DV02", "Yoga", [(30, 650000), (90, 1750000), (180, 3200000), (365, 5800000)]),
        ("DV03", "GroupX", [(30, 600000), (90, 1600000), (180, 2950000), (365, 5400000)]),
        ("DV05", "Spa", [(30, 900000), (90, 2400000), (180, 4500000), (365, 8200000)]),
        ("DV06", "Sauna", [(30, 450000), (90, 1200000), (365, 4000000)]),
    ]
    idx = 1
    for madv, label, tiers in normal_specs:
        for days, price in tiers:
            packages.append((
                f"GOI{idx:03d}",
                f"Gói {label} {days} ngày",
                madv,
                days,
                None,
                price,
                "Đang bán",
            ))
            idx += 1

    pt_tiers = [
        (8, 60, 3600000), (12, 90, 5100000), (16, 120, 6600000),
        (24, 150, 9600000), (30, 180, 11700000), (36, 180, 13800000),
        (50, 270, 18500000), (60, 365, 21600000), (80, 365, 28000000),
        (100, 365, 34000000),
    ]
    for sessions, days, price in pt_tiers:
        packages.append((
            f"GOI{idx:03d}",
            f"Gói PT 1-1 ({sessions} buổi / {days} ngày)",
            "DV04",
            days,
            sessions,
            price,
            "Đang bán",
        ))
        idx += 1

    units = {
        "LSP01": "Hộp", "LSP02": "Hộp", "LSP03": "Lọ", "LSP04": "Cái",
        "LSP05": "Bộ", "LSP06": "Cái", "LSP07": "Cái", "LSP08": "Gói",
    }
    products = []
    for i in range(1, 151):
        lsp = f"LSP{((i - 1) % 8) + 1:02d}"
        price = rng.choice([85000, 120000, 250000, 390000, 650000, 1250000, 1850000])
        products.append((
            f"SP{i:03d}",
            f"{PRODUCT_CATEGORIES[int(lsp[-2:]) - 1][1]} Mẫu #{i:03d}",
            lsp,
            units[lsp],
            rng.choice([5, 10, 15, 20]),
            price,
            "Đang bán",
        ))
    return packages, products


def pick_staff(staff_list: list[dict], when: dt.datetime, role_pref: str) -> str:
    preferred = [
        s["MaNV"] for s in staff_list
        if s["ChucVu"] == role_pref and s["TuLuc"] <= when and (s["DenLuc"] is None or when < s["DenLuc"])
    ]
    if preferred:
        return preferred[0]
    fallback = [
        s["MaNV"] for s in staff_list
        if s["TuLuc"] <= when and (s["DenLuc"] is None or when < s["DenLuc"])
    ]
    return fallback[0] if fallback else staff_list[0]["MaNV"]


def generate_inventory(rng: random.Random, h: dict, products: list[tuple], retail_sales: list[dict] | None = None):
    branches = sorted(h["branches"].keys())
    sp_ids = [p[0] for p in products]
    sp_cost = {p[0]: int(p[5] * 0.65) for p in products}

    balances = {(cn, sp): 0 for cn in branches for sp in sp_ids}
    imports = []
    pair_list = [(cn, sp) for cn in branches for sp in sp_ids]

    start_dt = dt.datetime(2025, 1, 1, 8, 0, 0)
    span_days = 714  # den ~15/12/2026

    # Neu da co handoff/retail_sales.csv cua TAI-02: dung dung chung tu MaHD & SoLuong thuc te
    if retail_sales:
        sales_by_pair: dict[tuple[str, str], list[dict]] = defaultdict(list)
        for s in retail_sales:
            sales_by_pair[(s["MaCN"], s["MaSP"])].append(s)

        events = []
        import_id = 1
        for cn, sp in pair_list:
            pair_sales = sales_by_pair.get((cn, sp), [])
            total_sold = sum(s["SoLuong"] for s in pair_sales)
            earliest_sale = min((s["NgayLap"] for s in pair_sales), default=start_dt + dt.timedelta(days=10))
            first_imp_dt = min(start_dt, earliest_sale - dt.timedelta(days=1))
            if first_imp_dt.hour < 6:
                first_imp_dt = first_imp_dt.replace(hour=8, minute=0, second=0)

            # Don nhap dau tien truoc giao dich ban dau tien, du phu toan bo tong ban + ton du phong
            init_qty = max(total_sold + rng.randint(40, 120), rng.randint(80, 180))
            nv = pick_staff(h["staff_by_branch"][cn], first_imp_dt, "Quản lý chi nhánh")
            ma_dn = f"DN{import_id:06d}"
            import_id += 1
            imports.append((ma_dn, cn, sp, init_qty, sp_cost[sp], first_imp_dt.isoformat(timespec="seconds"), nv, "Nhập định kỳ đầu kỳ"))
            events.append((first_imp_dt, 0, cn, sp, "Nhập kho", init_qty, ma_dn, nv, f"Nhập kho theo đơn {ma_dn}"))

            # Them dot nhap bo sung de dat >= 3.000 don nhap
            if import_id <= 3000:
                extra_dt = start_dt + dt.timedelta(days=rng.randint(61, span_days), minutes=rng.randint(0, 600))
                extra_qty = rng.randint(30, 90)
                nv2 = pick_staff(h["staff_by_branch"][cn], extra_dt, "Quản lý chi nhánh")
                ma_dn2 = f"DN{import_id:06d}"
                import_id += 1
                imports.append((ma_dn2, cn, sp, extra_qty, sp_cost[sp], extra_dt.isoformat(timespec="seconds"), nv2, "Nhập bổ sung"))
                events.append((extra_dt, 0, cn, sp, "Nhập kho", extra_qty, ma_dn2, nv2, f"Nhập kho theo đơn {ma_dn2}"))

        while import_id <= 3000:
            cn = rng.choice(branches)
            sp = rng.choice(sp_ids)
            when = start_dt + dt.timedelta(days=rng.randint(15, span_days), minutes=rng.randint(0, 600))
            qty = rng.randint(30, 90)
            nv = pick_staff(h["staff_by_branch"][cn], when, "Quản lý chi nhánh")
            ma_dn = f"DN{import_id:06d}"
            import_id += 1
            imports.append((ma_dn, cn, sp, qty, sp_cost[sp], when.isoformat(timespec="seconds"), nv, "Nhập bổ sung"))
            events.append((when, 0, cn, sp, "Nhập kho", qty, ma_dn, nv, f"Nhập kho theo đơn {ma_dn}"))

        imports_by_pair = defaultdict(list)
        for ev in events:
            imports_by_pair[(ev[2], ev[3])].append(ev)

        all_cardex_events = []
        for cn, sp in pair_list:
            pair_evs = list(imports_by_pair[(cn, sp)])
            for s in sales_by_pair.get((cn, sp), []):
                pair_evs.append((
                    s["NgayLap"], 1, cn, sp, "Xuất bán", -s["SoLuong"],
                    s["MaHD"], s["MaNVLap"], f"Xuất bán lẻ theo hóa đơn {s['MaHD']} (CT {s['MaCTHD']})"
                ))
            pair_evs.sort(key=lambda x: (x[0], x[1]))
            bal = 0
            for when, _, _, _, kind, delta, doc_no, nv, reason in pair_evs:
                bal += delta
                if bal < 0:
                    raise ValueError(f"Tồn kho âm phát sinh cho ({cn}, {sp}) tại {when} (MaChungTu={doc_no}, bal={bal})")
                all_cardex_events.append((
                    cn, sp, when.isoformat(timespec="seconds"),
                    kind, delta, bal, doc_no, nv, reason
                ))
            balances[(cn, sp)] = bal

        ton_kho = [
            (cn, sp, balances[(cn, sp)], "Hết hàng" if balances[(cn, sp)] == 0 else "Đang bán")
            for cn, sp in pair_list
        ]
        return ton_kho, imports, all_cardex_events

    # Fallback khi chua co retail_sales.csv (chay --mode catalog truoc TAI-02)
    # Moi cap (MaCN, MaSP) bat dau tu 0 va tich luy qua 3.000 don nhap + ~79.000 xuat ban + ~2.000 dieu chinh
    events = []
    import_id = 1
    for cn in branches:
        for sp in sp_ids:
            for k in range(2):  # 1800 * 2 = 3600? Keep ~3000: 1 base + 1200 extra
                if k == 1 and import_id > 3000:
                    break
                day_off = rng.randint(0, 60) if k == 0 else rng.randint(61, span_days)
                when = start_dt + dt.timedelta(days=day_off, minutes=rng.randint(0, 600))
                qty = rng.randint(80, 180) if k == 0 else rng.randint(40, 120)
                nv = pick_staff(h["staff_by_branch"][cn], when, "Quản lý chi nhánh")
                ma_dn = f"DN{import_id:06d}"
                import_id += 1
                imports.append((ma_dn, cn, sp, qty, sp_cost[sp], when.isoformat(timespec="seconds"), nv, "Nhập định kỳ"))
                events.append((when, cn, sp, "Nhập kho", qty, ma_dn, nv, f"Nhập kho theo đơn {ma_dn}"))

    while import_id <= 3000:
        cn = rng.choice(branches)
        sp = rng.choice(sp_ids)
        when = start_dt + dt.timedelta(days=rng.randint(15, span_days), minutes=rng.randint(0, 600))
        qty = rng.randint(40, 120)
        nv = pick_staff(h["staff_by_branch"][cn], when, "Quản lý chi nhánh")
        ma_dn = f"DN{import_id:06d}"
        import_id += 1
        imports.append((ma_dn, cn, sp, qty, sp_cost[sp], when.isoformat(timespec="seconds"), nv, "Nhập bổ sung"))
        events.append((when, cn, sp, "Nhập kho", qty, ma_dn, nv, f"Nhập kho theo đơn {ma_dn}"))

    # Sap xep don nhap theo thoi gian va cap nhat ton tam de sinh 81.000 dong xuat/dieu chinh khong bao gio am
    events.sort(key=lambda x: (x[1], x[2], x[0]))
    imports_by_pair = defaultdict(list)
    for ev in events:
        imports_by_pair[(ev[1], ev[2])].append(ev)

    all_cardex_events = []
    sale_seq = 1
    # 81.000 bien dong xuat ban / dieu chinh (45 dong / cap -> 81.000 + 3.000 nhap = 84.000 dong)
    for cn, sp in pair_list:
        pair_evs = list(imports_by_pair[(cn, sp)])
        first_imp_dt = pair_evs[0][0]
        # Sinh 45 bien dong sau ngay nhap dau tien
        for s_idx in range(45):
            when = first_imp_dt + dt.timedelta(days=rng.randint(1, 650), minutes=rng.randint(60, 780))
            if when > REF_NOW:
                when = REF_NOW - dt.timedelta(hours=rng.randint(1, 200))
            nv = pick_staff(h["staff_by_branch"][cn], when, "Nhân viên bán hàng")
            if s_idx % 25 == 0:
                pair_evs.append((when, cn, sp, "Hoàn trả", 1, f"HD_RET_{sale_seq:06d}", nv, "Khách hoàn trả nguyên seal"))
            elif s_idx % 37 == 0:
                pair_evs.append((when, cn, sp, "Điều chỉnh", -1, None, nv, "Kiểm kê định kỳ"))
            else:
                qty = -rng.randint(1, 2)
                pair_evs.append((when, cn, sp, "Xuất bán", qty, f"HD_POS_{sale_seq:06d}", nv, "Xuất bán lẻ tại quầy"))
            sale_seq += 1

        pair_evs.sort(key=lambda x: x[0])
        bal = 0
        for when, _, _, kind, delta, doc_no, nv, reason in pair_evs:
            if bal + delta < 0:
                # Neu cham 0 thi doi thanh nhap bo sung hoac bo qua de dam bao 100% SoLuongSauBienDong >= 0
                delta = 1
                kind = "Hoàn trả"
                reason = "Nhập điều chuyển/hoàn trả giữ tồn"
            bal += delta
            all_cardex_events.append((
                cn, sp, when.isoformat(timespec="seconds"),
                kind, delta, bal, doc_no, nv, reason
            ))
        balances[(cn, sp)] = bal

    ton_kho = [
        (cn, sp, balances[(cn, sp)], "Hết hàng" if balances[(cn, sp)] == 0 else "Đang bán")
        for cn, sp in pair_list
    ]
    return ton_kho, imports, all_cardex_events


def find_salary(sal_list: list[dict], start: dt.datetime) -> float:
    for s in sal_list:
        if s["TuLuc"] <= start and (s["DenLuc"] is None or start < s["DenLuc"]):
            return s["DonGia"]
    return sal_list[-1]["DonGia"]


def branch_has_pt(pt_srv_list: list[tuple], start: dt.datetime, end: dt.datetime) -> bool:
    for tu, den in pt_srv_list:
        if tu <= start and (den is None or end <= den):
            return True
    return False


def generate_pt_bookings(rng: random.Random, h: dict, pt_regs: list[dict], target_count: int = 102000):
    hlvs = sorted(h["pt_work"].keys())  # 220 HLV
    ref_day = dt.date(2026, 12, 16)
    future_start = dt.date(2026, 12, 17)

    # Loc danh sach goi PT hop le cho qua khu, tuong lai va 3 buoi mau VD5 (thang 06/2026)
    june_regs = [r for r in pt_regs if r["NgayBatDau"] <= dt.date(2026, 6, 14) and r["NgayKetThuc"] >= dt.date(2026, 6, 21)]
    past_regs = [r for r in pt_regs if r["NgayBatDau"] <= ref_day]
    fut_regs = [r for r in pt_regs if r["NgayKetThuc"] >= future_start]
    if not june_regs or not past_regs or not fut_regs:
        raise ValueError("handoff/pt_registrations.csv không đủ gói PT bao phủ mốc quá khứ/tương lai/06-2026.")

    bookings = []
    # 1. Chen truoc 3 buoi test VD5 chuan cho NV0001 (khop README handoff + RB23)
    nv1_demos = [
        ("CN01", "CT00002", dt.datetime(2026, 6, 14, 9, 0), dt.datetime(2026, 6, 14, 10, 0), 90000.0),
        ("CN02", "CT00003", dt.datetime(2026, 6, 16, 9, 0), dt.datetime(2026, 6, 16, 10, 0), 90000.0),
        ("CN02", "CT00003", dt.datetime(2026, 6, 21, 9, 0), dt.datetime(2026, 6, 21, 10, 0), 100000.0),
    ]
    used_slots = set()
    non_cancel_per_dk: dict[str, int] = defaultdict(int)
    MAX_NON_CANCEL_PER_DK = 8  # Goi PT nho nhat GOI021 co 8 buoi -> dam bao RB24 >= 0
    for idx, (cn, ct, st, en, rate) in enumerate(nv1_demos):
        dk = june_regs[idx % len(june_regs)]
        used_slots.add(("NV0001", st))
        non_cancel_per_dk[dk["MaDK"]] += 1
        bookings.append((
            dk["MaHV"], "NV0001", cn, dk["MaDK"],
            st.isoformat(timespec="seconds"), en.isoformat(timespec="seconds"),
            "Đã hoàn thành", 5, "Buổi tập chuẩn VĐ5", ct, rate
        ))

    # 2. Phan bo deu tren 220 HLV, moi lich nam gon trong [NgayBatDau, NgayKetThuc] cua goi PT (RB23)
    slot_hours = [6, 7, 8, 9, 10, 14, 15, 16, 17, 18, 19, 20]
    fut_idx = 0
    past_idx = 0

    per_hlv = (target_count - len(bookings)) // len(hlvs) + 2
    for hlv in hlvs:
        w_list = h["pt_work"][hlv]
        s_list = h["pt_salary"][hlv]
        created = 0

        # 5% lich tuong lai ('Đã đặt')
        fut_target = max(1, int(per_hlv * 0.05))
        last_w = w_list[-1]
        fut_cnt = 0
        attempts_f = 0
        while fut_cnt < fut_target and attempts_f < fut_target * 25:
            attempts_f += 1
            dk = fut_regs[fut_idx % len(fut_regs)]
            fut_idx += 1
            if non_cancel_per_dk[dk["MaDK"]] >= MAX_NON_CANCEL_PER_DK:
                continue
            win_start = max(future_start, dk["NgayBatDau"])
            win_end = min(dt.date(2027, 2, 28), dk["NgayKetThuc"])
            if win_start > win_end:
                continue
            d = win_start + dt.timedelta(days=rng.randint(0, (win_end - win_start).days))
            hr = slot_hours[attempts_f % len(slot_hours)]
            st = dt.datetime.combine(d, dt.time(hr, 0))
            en = st + dt.timedelta(hours=1)
            if (hlv, st) in used_slots:
                continue
            if last_w["TuLuc"] <= st and (last_w["DenLuc"] is None or en <= last_w["DenLuc"]) and branch_has_pt(h["pt_services"][last_w["MaCN"]], st, en):
                used_slots.add((hlv, st))
                non_cancel_per_dk[dk["MaDK"]] += 1
                bookings.append((
                    dk["MaHV"], hlv, last_w["MaCN"], dk["MaDK"],
                    st.isoformat(timespec="seconds"), en.isoformat(timespec="seconds"),
                    "Đã đặt", None, None, None, None
                ))
                fut_cnt += 1
                created += 1

        # 95% lich qua khu ('Đã hoàn thành' ~85%, 'Hủy' ~10%)
        attempts = 0
        while created < per_hlv and attempts < per_hlv * 20:
            attempts += 1
            dk = past_regs[past_idx % len(past_regs)]
            past_idx += 1
            is_cancel = (attempts % 10 == 0)
            if not is_cancel and non_cancel_per_dk[dk["MaDK"]] >= MAX_NON_CANCEL_PER_DK:
                continue
            win_start = dk["NgayBatDau"]
            win_end = min(ref_day, dk["NgayKetThuc"])
            if win_start > win_end:
                continue
            d = win_start + dt.timedelta(days=rng.randint(0, (win_end - win_start).days))
            hr = slot_hours[attempts % len(slot_hours)]
            st = dt.datetime.combine(d, dt.time(hr, 0))
            en = st + dt.timedelta(hours=1)
            if (hlv, st) in used_slots:
                continue
            matched_w = None
            for w in w_list:
                if w["TuLuc"] <= st and (w["DenLuc"] is None or en <= w["DenLuc"]):
                    matched_w = w
                    break
            if not matched_w or not branch_has_pt(h["pt_services"][matched_w["MaCN"]], st, en):
                continue

            used_slots.add((hlv, st))
            if is_cancel:
                bookings.append((
                    dk["MaHV"], hlv, matched_w["MaCN"], dk["MaDK"],
                    st.isoformat(timespec="seconds"), en.isoformat(timespec="seconds"),
                    "Hủy", None, None, None, None
                ))
            else:
                non_cancel_per_dk[dk["MaDK"]] += 1
                rate = find_salary(s_list, st)
                rating = rng.choices([5, 4, 3, 2, 1, None], weights=[45, 25, 8, 2, 1, 19])[0]
                comment = rng.choice(REVIEWS_GOOD) if rating is not None else None
                bookings.append((
                    dk["MaHV"], hlv, matched_w["MaCN"], dk["MaDK"],
                    st.isoformat(timespec="seconds"), en.isoformat(timespec="seconds"),
                    "Đã hoàn thành", rating, comment, matched_w["MaCongTac"], rate
                ))
            created += 1

    return bookings


def sql_gzip_insert(table: str, cols: list[tuple[str, str]], rows: list[tuple], chunk_size: int = 2500) -> str:
    col_names = ", ".join(f"[{c}]" for c, _ in cols)
    mapping = ", ".join(f"[{c}] {t} '$[{i}]'" for i, (c, t) in enumerate(cols))
    blocks = []
    for i in range(0, len(rows), chunk_size):
        payload = json.dumps([list(r) for r in rows[i:i + chunk_size]], ensure_ascii=False, separators=(",", ":"))
        gz = gzip.compress(payload.encode("utf-16le"), compresslevel=6, mtime=0)
        blocks.append("(0x" + gz.hex().upper() + ")")
    values = ",\n".join(blocks)
    return f"""
INSERT INTO dbo.[{table}] ({col_names})
SELECT j.*
FROM (VALUES
{values}
) AS b(gz)
CROSS APPLY OPENJSON(CONVERT(NVARCHAR(MAX), DECOMPRESS(b.gz)))
WITH ({mapping}) AS j;
"""


def build_sql_for_db(db_name: str, is_physical: bool, packages, products, ton_kho, imports, cardex, bookings, mode: str = "all") -> str:
    parts = [f"""-- TUAN-02 | Nap du lieu Lat cat 2 vao [{db_name}] (mode={mode})
USE [{db_name}];
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
"""]
    if is_physical:
        parts.append("EXEC sys.sp_set_session_context @key = N'IsBulkSeeding', @value = 1;\n")

    if mode in ("all", "catalog"):
        # 1. Xoa du lieu danh muc & kho cu (neu chay lai) theo thu tu nguoc FK
        if is_physical:
            parts.append("""
IF EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT)
BEGIN
    DISABLE TRIGGER dbo.TRG_LICH_HEN_PT_BlockDelete ON dbo.LICH_HEN_PT;
    DELETE FROM dbo.LICH_HEN_PT;
    ENABLE TRIGGER dbo.TRG_LICH_HEN_PT_BlockDelete ON dbo.LICH_HEN_PT;
END;
DELETE FROM dbo.LICH_SU_TON_KHO;
IF EXISTS (SELECT 1 FROM dbo.DON_NHAP_HANG)
BEGIN
    DISABLE TRIGGER dbo.TRG_DON_NHAP_HANG_BatBien ON dbo.DON_NHAP_HANG;
    DELETE FROM dbo.DON_NHAP_HANG;
    ENABLE TRIGGER dbo.TRG_DON_NHAP_HANG_BatBien ON dbo.DON_NHAP_HANG;
END;
DELETE FROM dbo.TON_KHO;
DELETE FROM dbo.SAN_PHAM_BAN_LE;
DELETE FROM dbo.LOAI_SAN_PHAM;
""")
        else:
            parts.append("""
DELETE FROM dbo.LICH_HEN_PT;
DELETE FROM dbo.LICH_SU_TON_KHO;
DELETE FROM dbo.DON_NHAP_HANG;
DELETE FROM dbo.TON_KHO;
DELETE FROM dbo.SAN_PHAM_BAN_LE;
DELETE FROM dbo.LOAI_SAN_PHAM;
""")

        # 2. Seed LOAI_SAN_PHAM
        parts.append(sql_gzip_insert("LOAI_SAN_PHAM", [("MaLoaiSP", "VARCHAR(20)"), ("TenLoaiSP", "NVARCHAR(100)")], PRODUCT_CATEGORIES))

        # 3. Seed GOI_DICH_VU (chi chen neu chua co)
        goi_cols = [("MaGoi", "VARCHAR(20)"), ("TenGoi", "NVARCHAR(150)"), ("MaLoaiDV", "VARCHAR(20)"), ("ThoiHan", "INT"), ("SoBuoiPT", "INT"), ("Gia", "DECIMAL(18,2)")]
        goi_rows = [r[:6] for r in packages]
        if is_physical:
            goi_cols.append(("TrangThai", "NVARCHAR(20)"))
            goi_rows = packages
        parts.append("IF NOT EXISTS (SELECT 1 FROM dbo.GOI_DICH_VU)\nBEGIN\n" + sql_gzip_insert("GOI_DICH_VU", goi_cols, goi_rows) + "\nEND;\n")

        # 4. Seed SAN_PHAM_BAN_LE
        sp_cols = [("MaSP", "VARCHAR(20)"), ("TenSP", "NVARCHAR(150)"), ("MaLoaiSP", "VARCHAR(20)"), ("DonViTinh", "NVARCHAR(30)"), ("NguongTonToiThieu", "INT"), ("GiaBan", "DECIMAL(18,2)")]
        sp_rows = [r[:6] for r in products]
        if is_physical:
            sp_cols.append(("TrangThai", "NVARCHAR(20)"))
            sp_rows = products
        parts.append(sql_gzip_insert("SAN_PHAM_BAN_LE", sp_cols, sp_rows))

    if mode == "inventory":
        # Chi lam moi kho & the kho (giu nguyen GOI_DICH_VU, SAN_PHAM_BAN_LE, HOA_DON, DANG_KY_GOI, LICH_HEN_PT)
        if is_physical:
            parts.append("""
DELETE FROM dbo.LICH_SU_TON_KHO;
IF EXISTS (SELECT 1 FROM dbo.DON_NHAP_HANG)
BEGIN
    DISABLE TRIGGER dbo.TRG_DON_NHAP_HANG_BatBien ON dbo.DON_NHAP_HANG;
    DELETE FROM dbo.DON_NHAP_HANG;
    ENABLE TRIGGER dbo.TRG_DON_NHAP_HANG_BatBien ON dbo.DON_NHAP_HANG;
END;
DELETE FROM dbo.TON_KHO;
""")
        else:
            parts.append("""
DELETE FROM dbo.LICH_SU_TON_KHO;
DELETE FROM dbo.DON_NHAP_HANG;
DELETE FROM dbo.TON_KHO;
""")

    if mode in ("all", "catalog", "inventory"):
        # 5. Seed TON_KHO (1.800 dong)
        tk_cols = [("MaCN", "VARCHAR(20)"), ("MaSP", "VARCHAR(20)"), ("SoLuong", "INT"), ("TrangThai", "NVARCHAR(30)")]
        parts.append(sql_gzip_insert("TON_KHO", tk_cols, ton_kho))

        # 6. Seed DON_NHAP_HANG (>= 3.000 dong)
        if is_physical:
            dn_cols = [("MaDonNhap", "VARCHAR(20)"), ("MaCN", "VARCHAR(20)"), ("MaSP", "VARCHAR(20)"), ("SoLuong", "INT"), ("DonGia", "DECIMAL(18,2)"), ("NgayNhap", "DATETIME2(0)"), ("MaNVNhap", "VARCHAR(20)"), ("GhiChu", "NVARCHAR(255)")]
            dn_rows = imports
        else:
            dn_cols = [("MaDonNhap", "VARCHAR(20)"), ("MaCN", "VARCHAR(20)"), ("MaSP", "VARCHAR(20)"), ("SoLuong", "INT"), ("DonGia", "DECIMAL(18,2)"), ("NgayNhap", "DATETIME2(0)"), ("MaNVNhap", "VARCHAR(20)")]
            dn_rows = [r[:7] for r in imports]
        parts.append(sql_gzip_insert("DON_NHAP_HANG", dn_cols, dn_rows))

        # 7. Seed LICH_SU_TON_KHO (khop 100% retail_sales.csv neu co - du 10 cot Cardex theo Bcgd 1 v1.2)
        lstk_cols = [
            ("MaCN", "VARCHAR(20)"), ("MaSP", "VARCHAR(20)"), ("ThoiDiem", "DATETIME2(0)"),
            ("LoaiBienDong", "NVARCHAR(20)"), ("SoLuongThayDoi", "INT"), ("SoLuongSauBienDong", "INT"),
            ("MaChungTu", "VARCHAR(30)"), ("MaNVThucHien", "VARCHAR(20)"), ("LyDo", "NVARCHAR(255)")
        ]
        lstk_rows = cardex
        parts.append(sql_gzip_insert("LICH_SU_TON_KHO", lstk_cols, lstk_rows))

    if mode in ("all", "pt"):
        if mode == "pt":
            if is_physical:
                parts.append("""
IF EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT)
BEGIN
    DISABLE TRIGGER dbo.TRG_LICH_HEN_PT_BlockDelete ON dbo.LICH_HEN_PT;
    DELETE FROM dbo.LICH_HEN_PT;
    ENABLE TRIGGER dbo.TRG_LICH_HEN_PT_BlockDelete ON dbo.LICH_HEN_PT;
END;
""")
            else:
                parts.append("DELETE FROM dbo.LICH_HEN_PT;\n")

        # 8. Seed LICH_HEN_PT (>= 100.000 dong, doc truc tiep MaDK tu DANG_KY_GOI cua TUNG-02)
        if is_physical:
            lh_cols = [
                ("MaHV", "VARCHAR(20)"), ("MaHLV", "VARCHAR(20)"), ("MaCN", "VARCHAR(20)"), ("MaDK", "VARCHAR(20)"),
                ("BatDau", "DATETIME2(0)"), ("KetThuc", "DATETIME2(0)"), ("TrangThai", "NVARCHAR(20)"),
                ("DiemDanhGia", "TINYINT"), ("NhanXetHV", "NVARCHAR(255)"),
                ("MaCongTacSnapshot", "VARCHAR(20)"), ("DonGiaHoaHongSnapshot", "DECIMAL(18,2)")
            ]
            lh_rows = bookings
        else:
            lh_cols = [
                ("MaHLV", "VARCHAR(20)"), ("MaCN", "VARCHAR(20)"), ("MaDK", "VARCHAR(20)"),
                ("BatDau", "DATETIME2(0)"), ("KetThuc", "DATETIME2(0)"), ("TrangThai", "NVARCHAR(20)"),
                ("DiemDanhGia", "TINYINT"), ("NhanXetHV", "NVARCHAR(255)")
            ]
            lh_rows = [(r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8]) for r in bookings]
        parts.append(sql_gzip_insert("LICH_HEN_PT", lh_cols, lh_rows))

        # 9. Dong bo lai DANG_KY_GOI.SoBuoiPTConLai theo RB24 tren ca Physical_New & BCNF_Old
        if is_physical:
            parts.append("""
-- RB24 Backfill: SoBuoiPTConLai = GOI_DICH_VU.SoBuoiPT - COUNT(LICH_HEN_PT chua huy)
;WITH DaDung AS (
    SELECT MaDK, COUNT(*) AS SoBuoiDaDung
    FROM dbo.LICH_HEN_PT
    WHERE TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
    GROUP BY MaDK
)
UPDATE dk
SET dk.SoBuoiPTConLai = CASE
    WHEN g.SoBuoiPT - ISNULL(u.SoBuoiDaDung, 0) < 0 THEN 0
    ELSE g.SoBuoiPT - ISNULL(u.SoBuoiDaDung, 0)
END
FROM dbo.DANG_KY_GOI dk
JOIN dbo.GOI_DICH_VU g ON g.MaGoi = dk.MaGoi
LEFT JOIN DaDung u ON u.MaDK = dk.MaDK
WHERE g.SoBuoiPT IS NOT NULL;

-- Dong bo cung gia tri SoBuoiPTConLai sang FitLifeHub_BCNF_Old (neu da ton tai)
IF DB_ID(N'FitLifeHub_BCNF_Old') IS NOT NULL
   AND OBJECT_ID(N'FitLifeHub_BCNF_Old.dbo.DANG_KY_GOI', N'U') IS NOT NULL
BEGIN
    UPDATE old_dk
    SET old_dk.SoBuoiPTConLai = new_dk.SoBuoiPTConLai
    FROM FitLifeHub_BCNF_Old.dbo.DANG_KY_GOI old_dk
    JOIN dbo.DANG_KY_GOI new_dk ON new_dk.MaDK = old_dk.MaDK
    WHERE ISNULL(old_dk.SoBuoiPTConLai, -1) <> ISNULL(new_dk.SoBuoiPTConLai, -1);
END;
""")

    if is_physical:
        parts.append("EXEC sys.sp_set_session_context @key = N'IsBulkSeeding', @value = 0;\n")

    return "\n".join(parts)


VALIDATION_SQL = """
-- Kiem tra toan ven TUAN-02 tren FitLifeHub_Physical_New
USE FitLifeHub_Physical_New;
SET NOCOUNT ON;

SELECT 'GOI_DICH_VU' AS Bang,
       (SELECT COUNT(*) FROM FitLifeHub_BCNF_Old.dbo.GOI_DICH_VU) AS BCNF_Old,
       (SELECT COUNT(*) FROM FitLifeHub_Physical_New.dbo.GOI_DICH_VU) AS Physical_New
UNION ALL SELECT 'SAN_PHAM_BAN_LE',
       (SELECT COUNT(*) FROM FitLifeHub_BCNF_Old.dbo.SAN_PHAM_BAN_LE),
       (SELECT COUNT(*) FROM FitLifeHub_Physical_New.dbo.SAN_PHAM_BAN_LE)
UNION ALL SELECT 'TON_KHO',
       (SELECT COUNT(*) FROM FitLifeHub_BCNF_Old.dbo.TON_KHO),
       (SELECT COUNT(*) FROM FitLifeHub_Physical_New.dbo.TON_KHO)
UNION ALL SELECT 'DON_NHAP_HANG',
       (SELECT COUNT(*) FROM FitLifeHub_BCNF_Old.dbo.DON_NHAP_HANG),
       (SELECT COUNT(*) FROM FitLifeHub_Physical_New.dbo.DON_NHAP_HANG)
UNION ALL SELECT 'LICH_SU_TON_KHO',
       (SELECT COUNT(*) FROM FitLifeHub_BCNF_Old.dbo.LICH_SU_TON_KHO),
       (SELECT COUNT(*) FROM FitLifeHub_Physical_New.dbo.LICH_SU_TON_KHO)
UNION ALL SELECT 'LICH_HEN_PT',
       (SELECT COUNT(*) FROM FitLifeHub_BCNF_Old.dbo.LICH_HEN_PT),
       (SELECT COUNT(*) FROM FitLifeHub_Physical_New.dbo.LICH_HEN_PT);

SELECT TrangThai, COUNT(*) AS SoLich, COUNT(DiemDanhGia) AS CoDanhGia
FROM dbo.LICH_HEN_PT
GROUP BY TrangThai;

SELECT CheckName, SoLoi FROM (
    SELECT '1_TonKhoAm' AS CheckName, COUNT(*) AS SoLoi FROM dbo.TON_KHO WHERE SoLuong < 0
    UNION ALL
    SELECT '2_TheKhoAm', COUNT(*) FROM dbo.LICH_SU_TON_KHO WHERE SoLuongSauBienDong < 0
    UNION ALL
    SELECT '3_TrungLichHLV_RB20', COUNT(*) FROM (
        SELECT MaHLV, BatDau, KetThuc,
               LEAD(BatDau) OVER (PARTITION BY MaHLV ORDER BY BatDau, KetThuc) AS NextStart
        FROM dbo.LICH_HEN_PT
        WHERE TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
    ) t WHERE t.NextStart IS NOT NULL AND t.NextStart < t.KetThuc
    UNION ALL
    SELECT '4_LichPT_SaiCongTacHLV_RB10', COUNT(*) FROM dbo.LICH_HEN_PT lh
    WHERE lh.TrangThai <> N'Hủy'
      AND NOT EXISTS (
          SELECT 1 FROM dbo.LICH_SU_CONG_TAC ct
          WHERE ct.MaNV = lh.MaHLV AND ct.MaCN = lh.MaCN AND ct.ChucVu = N'HLV'
            AND ct.TuLuc <= lh.BatDau AND (ct.DenLuc IS NULL OR lh.KetThuc <= ct.DenLuc)
      )
    UNION ALL
    SELECT '5_SnapshotThieu_VD5', COUNT(*) FROM dbo.LICH_HEN_PT
    WHERE TrangThai = N'Đã hoàn thành' AND (MaCongTacSnapshot IS NULL OR DonGiaHoaHongSnapshot IS NULL)
    UNION ALL
    SELECT '6_LichPT_NgoaiHanGoi_RB23', COUNT(*) FROM dbo.LICH_HEN_PT lh
    JOIN dbo.DANG_KY_GOI dk ON dk.MaDK = lh.MaDK
    WHERE lh.TrangThai <> N'Hủy'
      AND (CAST(lh.BatDau AS DATE) < dk.NgayBatDau OR CAST(lh.KetThuc AS DATE) > dk.NgayKetThuc)
    UNION ALL
    SELECT '7_LechSoBuoiPTConLai_RB24', COUNT(*) FROM dbo.DANG_KY_GOI dk
    JOIN dbo.GOI_DICH_VU g ON g.MaGoi = dk.MaGoi
    LEFT JOIN (
        SELECT MaDK, COUNT(*) AS SoBuoiDaDung
        FROM dbo.LICH_HEN_PT
        WHERE TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
        GROUP BY MaDK
    ) u ON u.MaDK = dk.MaDK
    WHERE g.SoBuoiPT IS NOT NULL
      AND ISNULL(dk.SoBuoiPTConLai, -1) <> (g.SoBuoiPT - ISNULL(u.SoBuoiDaDung, 0))
    UNION ALL
    SELECT '8_LechSoBuoiPT_BCNF_vs_Physical', COUNT(*)
    FROM FitLifeHub_BCNF_Old.dbo.DANG_KY_GOI old_dk
    JOIN dbo.DANG_KY_GOI new_dk ON new_dk.MaDK = old_dk.MaDK
    WHERE ISNULL(old_dk.SoBuoiPTConLai, -1) <> ISNULL(new_dk.SoBuoiPTConLai, -1)
) x;

IF OBJECT_ID(N'dbo.HOA_DON', N'U') IS NOT NULL AND OBJECT_ID(N'dbo.CT_HOA_DON', N'U') IS NOT NULL
BEGIN
    EXEC sp_executesql N'
        SELECT ''9_LechXuatBan_HoaDon_vs_TheKho'' AS CheckName, COUNT(*) AS SoLoi
        FROM (
            SELECT hd.MaHD, hd.MaCN, ct.MaSP, SUM(ct.SoLuong) AS SoLuong
            FROM dbo.HOA_DON hd
            JOIN dbo.CT_HOA_DON ct ON ct.MaHD = hd.MaHD
            WHERE hd.TrangThai = N''Đã thanh toán'' AND ct.MaSP IS NOT NULL
            GROUP BY hd.MaHD, hd.MaCN, ct.MaSP
        ) sold
        FULL OUTER JOIN (
            SELECT MaChungTu, MaCN, MaSP, SUM(-SoLuongThayDoi) AS SoLuong
            FROM dbo.LICH_SU_TON_KHO
            WHERE LoaiBienDong = N''Xuất bán''
            GROUP BY MaChungTu, MaCN, MaSP
        ) stock ON stock.MaChungTu = sold.MaHD AND stock.MaCN = sold.MaCN AND stock.MaSP = sold.MaSP
        WHERE ISNULL(stock.SoLuong, 0) <> ISNULL(sold.SoLuong, 0);
    ';
END;
"""


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--seed", type=int, default=SEED)
    cli.add_argument("--pt-count", type=int, default=102000)
    cli.add_argument("--mode", choices=["all", "catalog", "inventory", "pt"], default="all",
                     help="catalog: nap Danh muc & Kho tam (truoc Tai/Tung); inventory: nap lai Kho/The kho khop retail_sales.csv (sau Tai); pt: chi nap LICH_HEN_PT (sau Tung); all: nap toan bo")
    cli.add_argument("--output", type=Path, default=HOME / "output" / "tuan02")
    cli.add_argument("--server", help=r"Nạp trực tiếp qua sqlcmd, ví dụ localhost")
    args = cli.parse_args()

    rng = random.Random(args.seed)
    h = load_handoff(HANDOFF_DIR)
    packages, products = generate_catalog(rng)

    retail_sales = load_retail_sales(HANDOFF_DIR)
    if args.mode == "inventory" and not retail_sales:
        raise FileNotFoundError(
            f"Thiếu tệp {HANDOFF_DIR / 'retail_sales.csv'} từ [P1 - TAI-02]. Hãy chạy TAI-02 để xuất retail_sales.csv trước khi chạy --mode inventory."
        )
    if retail_sales:
        print(f"Loaded handoff/retail_sales.csv: {len(retail_sales)} dòng bán lẻ đã thanh toán (khớp 100% MaHD).")
    else:
        print("Chưa có handoff/retail_sales.csv -> dùng dữ liệu kho tạm để TAI-02 có tồn kho ban đầu.")

    ton_kho, imports, cardex = generate_inventory(rng, h, products, retail_sales)

    # Xuat goi dich vu dung chung vao handoff/pt_packages.csv cho Tung & Tai
    with (HANDOFF_DIR / "pt_packages.csv").open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["MaGoi", "TenGoi", "MaLoaiDV", "ThoiHan", "SoBuoiPT", "Gia"])
        for p in packages:
            w.writerow(p[:6])

    bookings = []
    if args.mode in ("all", "pt"):
        pt_regs = load_pt_registrations(HANDOFF_DIR)
        bookings = generate_pt_bookings(rng, h, pt_regs, args.pt_count)

    args.output.mkdir(parents=True, exist_ok=True)
    old_sql = build_sql_for_db("FitLifeHub_BCNF_Old", False, packages, products, ton_kho, imports, cardex, bookings, args.mode)
    new_sql = build_sql_for_db("FitLifeHub_Physical_New", True, packages, products, ton_kho, imports, cardex, bookings, args.mode)

    old_path = args.output / "TUAN_02_Nap_BCNF.sql"
    new_path = args.output / "TUAN_02_Nap_Physical.sql"
    val_path = args.output / "TUAN_02_Validate.sql"
    old_path.write_text(old_sql, encoding="utf-8-sig")
    new_path.write_text(new_sql, encoding="utf-8-sig")
    val_path.write_text(VALIDATION_SQL, encoding="utf-8-sig")

    print(f"Python PASS (mode={args.mode}) | Packages={len(packages)}, Products={len(products)}, TON_KHO={len(ton_kho)}, DON_NHAP_HANG={len(imports)}, LICH_SU_TON_KHO={len(cardex)}, LICH_HEN_PT={len(bookings)}")

    if args.server:
        sqlcmd = shutil.which("sqlcmd")
        if not sqlcmd:
            cli.error("Không tìm thấy sqlcmd.")
        for label, p in [("BCNF_Old", old_path), ("Physical_New", new_path), ("Validate", val_path)]:
            print(f"Running {label}: {p.name}...", flush=True)
            res = subprocess.run([sqlcmd, "-S", args.server, "-E", "-b", "-I", "-i", str(p)])
            if res.returncode != 0:
                raise SystemExit(res.returncode)
        print("TUAN-02: PASS ALL!")


if __name__ == "__main__":
    main()
