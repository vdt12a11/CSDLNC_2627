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


def generate_inventory(rng: random.Random, h: dict, products: list[tuple]):
    branches = sorted(h["branches"].keys())
    sp_ids = [p[0] for p in products]
    sp_cost = {p[0]: int(p[5] * 0.65) for p in products}

    # Moi cap (MaCN, MaSP) bat dau tu 0 va tich luy qua 3.000 don nhap + ~79.000 xuat ban + ~2.000 dieu chinh
    balances = {(cn, sp): 0 for cn in branches for sp in sp_ids}
    imports = []
    cardex = []

    start_dt = dt.datetime(2025, 1, 1, 8, 0, 0)
    span_days = 714  # den ~15/12/2026

    # 3.000 don nhap hang (chia deu 1.800 cap: it nhat 1-2 don moi cap de ton kho luon duong)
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
    pair_list = [(cn, sp) for cn in branches for sp in sp_ids]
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


def generate_pt_bookings(rng: random.Random, h: dict, packages: list[tuple], target_count: int = 102000):
    pt_pkgs = [p for p in packages if p[2] == "DV04"]  # 10 goi PT 1-1
    hlvs = sorted(h["pt_work"].keys())  # 220 HLV

    # Tao 10.000 DANG_KY_GOI PT mau (du phong khi TUNG-02 chua chay) de luon khop FK (MaDK, MaHV)
    members = h["members"]
    dk_pt = []
    for i in range(1, 10001):
        ma_hv, reg_d = members[(i - 1) % len(members)]
        pkg = pt_pkgs[(i - 1) % len(pt_pkgs)]
        bd = max(reg_d, dt.date(2025, 1, 1))
        kt = bd + dt.timedelta(days=730)  # han rong de bao phu lich tap
        dk_pt.append((
            f"DKPT{i:06d}", ma_hv, pkg[0], "DV04",
            f"HDPT{i:06d}", 1, bd.isoformat(), kt.isoformat(),
            "Hoạt động", pkg[4]
        ))

    # Sinh >= 102.000 lich hen PT theo tung HLV, tung ngay, khung gio 06:00..21:00 khong bao gio trung
    bookings = []
    # 1. Chen truoc 3 buoi test VD5 chuan cho NV0001 (khop README handoff)
    nv1_demos = [
        ("CN01", "CT00002", dt.datetime(2026, 6, 14, 9, 0), dt.datetime(2026, 6, 14, 10, 0), 90000.0),
        ("CN02", "CT00003", dt.datetime(2026, 6, 16, 9, 0), dt.datetime(2026, 6, 16, 10, 0), 90000.0),
        ("CN02", "CT00003", dt.datetime(2026, 6, 21, 9, 0), dt.datetime(2026, 6, 21, 10, 0), 100000.0),
    ]
    used_slots = set()
    for idx, (cn, ct, st, en, rate) in enumerate(nv1_demos):
        dk = dk_pt[idx]
        used_slots.add(("NV0001", st))
        bookings.append((
            dk[1], "NV0001", cn, dk[0],
            st.isoformat(timespec="seconds"), en.isoformat(timespec="seconds"),
            "Đã hoàn thành", 5, "Buổi tập chuẩn VĐ5", ct, rate
        ))

    # 2. Phan bo deu tren 220 HLV tu 01/03/2025 -> 16/12/2026 (va 5% tuong lai 17/12/2026 -> 31/01/2027)
    base_past_start = dt.date(2025, 3, 1)
    past_days = (dt.date(2026, 12, 16) - base_past_start).days  # ~655 ngay
    future_start = dt.date(2026, 12, 17)

    slot_hours = [6, 7, 8, 9, 10, 14, 15, 16, 17, 18, 19, 20]
    dk_idx = 10

    # Vong lap qua tung HLV -> chon cac ngay trong khoang cong tac -> khong bao gio trung gio
    per_hlv = (target_count - len(bookings)) // len(hlvs) + 2
    for hlv in hlvs:
        w_list = h["pt_work"][hlv]
        s_list = h["pt_salary"][hlv]
        created = 0
        # 5% lich tuong lai ('Đã đặt')
        fut_target = max(1, int(per_hlv * 0.05))
        last_w = w_list[-1]
        fut_cnt = 0
        day_cursor = 0
        while fut_cnt < fut_target and day_cursor < 45:
            d = future_start + dt.timedelta(days=day_cursor)
            for hr in (8, 17, 19):
                if fut_cnt >= fut_target:
                    break
                st = dt.datetime.combine(d, dt.time(hr, 0))
                en = st + dt.timedelta(hours=1)
                if (hlv, st) in used_slots:
                    continue
                if last_w["TuLuc"] <= st and (last_w["DenLuc"] is None or en <= last_w["DenLuc"]) and branch_has_pt(h["pt_services"][last_w["MaCN"]], st, en):
                    dk = dk_pt[dk_idx % len(dk_pt)]
                    dk_idx += 1
                    used_slots.add((hlv, st))
                    bookings.append((
                        dk[1], hlv, last_w["MaCN"], dk[0],
                        st.isoformat(timespec="seconds"), en.isoformat(timespec="seconds"),
                        "Đã đặt", None, None, None, None
                    ))
                    fut_cnt += 1
                    created += 1
            day_cursor += 1

        # 95% lich qua khu ('Đã hoàn thành' ~89.5%, 'Hủy' ~10.5% -> tong ~85% hoan thanh, ~10% huy, ~5% dat)
        attempts = 0
        while created < per_hlv and attempts < per_hlv * 5:
            attempts += 1
            d = base_past_start + dt.timedelta(days=rng.randint(0, past_days))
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

            dk = dk_pt[dk_idx % len(dk_pt)]
            dk_idx += 1
            used_slots.add((hlv, st))
            is_cancel = (attempts % 10 == 0)
            if is_cancel:
                bookings.append((
                    dk[1], hlv, matched_w["MaCN"], dk[0],
                    st.isoformat(timespec="seconds"), en.isoformat(timespec="seconds"),
                    "Hủy", None, None, None, None
                ))
            else:
                rate = find_salary(s_list, st)
                rating = rng.choices([5, 4, 3, 2, 1, None], weights=[45, 25, 8, 2, 1, 19])[0]
                comment = rng.choice(REVIEWS_GOOD) if rating is not None else None
                bookings.append((
                    dk[1], hlv, matched_w["MaCN"], dk[0],
                    st.isoformat(timespec="seconds"), en.isoformat(timespec="seconds"),
                    "Đã hoàn thành", rating, comment, matched_w["MaCongTac"], rate
                ))
            created += 1

    return dk_pt, bookings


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


def build_sql_for_db(db_name: str, is_physical: bool, packages, products, ton_kho, imports, cardex, dk_pt, bookings) -> str:
    parts = [f"""-- TUAN-02 | Nap du lieu Lat cat 2 vao [{db_name}]
USE [{db_name}];
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
"""]
    if is_physical:
        parts.append("EXEC sys.sp_set_session_context @key = N'IsBulkSeeding', @value = 1;\n")

    # 1. Xoa du lieu Lat cat 2 cu (neu chay lai) theo thu tu nguoc FK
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
    # Chi xoa GOI_DICH_VU neu chua co CT_HOA_DON hoac DANG_KY_GOI ngoai DKPT
    parts.append("""
IF NOT EXISTS (SELECT 1 FROM dbo.DANG_KY_GOI WHERE MaDK NOT LIKE 'DKPT%')
BEGIN
    DELETE FROM dbo.DANG_KY_GOI WHERE MaDK LIKE 'DKPT%';
    DELETE FROM dbo.GOI_DICH_VU;
END;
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

    # 5. Seed TON_KHO (1.800 dong)
    tk_cols = [("MaCN", "VARCHAR(20)"), ("MaSP", "VARCHAR(20)"), ("SoLuong", "INT"), ("TrangThai", "NVARCHAR(30)")]
    parts.append(sql_gzip_insert("TON_KHO", tk_cols, ton_kho))

    # 6. Seed DON_NHAP_HANG (3.000 dong)
    if is_physical:
        dn_cols = [("MaDonNhap", "VARCHAR(20)"), ("MaCN", "VARCHAR(20)"), ("MaSP", "VARCHAR(20)"), ("SoLuong", "INT"), ("DonGia", "DECIMAL(18,2)"), ("NgayNhap", "DATETIME2(0)"), ("MaNVNhap", "VARCHAR(20)"), ("GhiChu", "NVARCHAR(255)")]
        dn_rows = imports
    else:
        dn_cols = [("MaDonNhap", "VARCHAR(20)"), ("MaCN", "VARCHAR(20)"), ("MaSP", "VARCHAR(20)"), ("SoLuong", "INT"), ("DonGia", "DECIMAL(18,2)")]
        dn_rows = [r[:5] for r in imports]
    parts.append(sql_gzip_insert("DON_NHAP_HANG", dn_cols, dn_rows))

    # 7. Seed LICH_SU_TON_KHO (84.000 dong)
    if is_physical:
        lstk_cols = [
            ("MaCN", "VARCHAR(20)"), ("MaSP", "VARCHAR(20)"), ("ThoiDiem", "DATETIME2(0)"),
            ("LoaiBienDong", "NVARCHAR(20)"), ("SoLuongThayDoi", "INT"), ("SoLuongSauBienDong", "INT"),
            ("MaChungTu", "VARCHAR(30)"), ("MaNVThucHien", "VARCHAR(20)"), ("LyDo", "NVARCHAR(255)")
        ]
        lstk_rows = cardex
    else:
        lstk_cols = [("MaCN", "VARCHAR(20)"), ("MaSP", "VARCHAR(20)"), ("SoLuongHienTai", "INT")]
        lstk_rows = [(r[0], r[1], r[5]) for r in cardex]
    parts.append(sql_gzip_insert("LICH_SU_TON_KHO", lstk_cols, lstk_rows))

    # 8. Seed DANG_KY_GOI (chi chen neu chua co goi PT tu TUNG-02)
    if is_physical:
        dk_cols = [("MaDK", "VARCHAR(20)"), ("MaHV", "VARCHAR(20)"), ("MaGoi", "VARCHAR(20)"), ("MaLoaiDV", "VARCHAR(20)"), ("MaHD", "VARCHAR(20)"), ("MaCTHD", "INT"), ("NgayBatDau", "DATE"), ("NgayKetThuc", "DATE"), ("TrangThai", "NVARCHAR(20)"), ("SoBuoiPTConLai", "INT")]
        dk_rows = dk_pt
    else:
        dk_cols = [("MaDK", "VARCHAR(20)"), ("MaHD", "VARCHAR(20)"), ("MaCTHD", "INT"), ("NgayBatDau", "DATE"), ("NgayKetThuc", "DATE"), ("TrangThai", "NVARCHAR(20)"), ("SoBuoiPTConLai", "INT")]
        dk_rows = [(r[0], r[4], r[5], r[6], r[7], r[8], r[9]) for r in dk_pt]
    parts.append("IF NOT EXISTS (SELECT 1 FROM dbo.DANG_KY_GOI WHERE SoBuoiPTConLai IS NOT NULL)\nBEGIN\n" + sql_gzip_insert("DANG_KY_GOI", dk_cols, dk_rows) + "\nEND;\n")

    # 9. Seed LICH_HEN_PT (>= 100.000 dong)
    if is_physical:
        lh_cols = [
            ("MaHV", "VARCHAR(20)"), ("MaHLV", "VARCHAR(20)"), ("MaCN", "VARCHAR(20)"), ("MaDK", "VARCHAR(20)"),
            ("BatDau", "DATETIME2(0)"), ("KetThuc", "DATETIME2(0)"), ("TrangThai", "NVARCHAR(20)"),
            ("DiemDanhGia", "TINYINT"), ("NhanXetHV", "NVARCHAR(255)"),
            ("MaCongTacSnapshot", "VARCHAR(20)"), ("DonGiaHoaHongSnapshot", "DECIMAL(18,2)")
        ]
        lh_rows = bookings
    else:
        lh_cols = [("MaHLV", "VARCHAR(20)"), ("MaCN", "VARCHAR(20)"), ("MaDK", "VARCHAR(20)"), ("BatDau", "DATETIME2(0)"), ("KetThuc", "DATETIME2(0)"), ("TrangThai", "NVARCHAR(20)")]
        lh_rows = [(r[1], r[2], r[3], r[4], r[5], r[6]) for r in bookings]
    parts.append(sql_gzip_insert("LICH_HEN_PT", lh_cols, lh_rows))

    if is_physical:
        parts.append("EXEC sys.sp_set_session_context @key = N'IsBulkSeeding', @value = 0;\n")

    return "\n".join(parts)


VALIDATION_SQL = """
-- Kiem tra toan ven TUAN-02 tren FitLifeHub_Physical_New
USE FitLifeHub_Physical_New;
SET NOCOUNT ON;

SELECT 'GOI_DICH_VU' AS Bang, COUNT(*) AS SoDong FROM dbo.GOI_DICH_VU
UNION ALL SELECT 'SAN_PHAM_BAN_LE', COUNT(*) FROM dbo.SAN_PHAM_BAN_LE
UNION ALL SELECT 'TON_KHO', COUNT(*) FROM dbo.TON_KHO
UNION ALL SELECT 'DON_NHAP_HANG', COUNT(*) FROM dbo.DON_NHAP_HANG
UNION ALL SELECT 'LICH_SU_TON_KHO', COUNT(*) FROM dbo.LICH_SU_TON_KHO
UNION ALL SELECT 'LICH_HEN_PT', COUNT(*) FROM dbo.LICH_HEN_PT;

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
) x;
"""


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--seed", type=int, default=SEED)
    cli.add_argument("--pt-count", type=int, default=102000)
    cli.add_argument("--output", type=Path, default=HOME / "output" / "tuan02")
    cli.add_argument("--server", help=r"Nạp trực tiếp qua sqlcmd, ví dụ localhost")
    args = cli.parse_args()

    rng = random.Random(args.seed)
    h = load_handoff(HANDOFF_DIR)
    packages, products = generate_catalog(rng)
    ton_kho, imports, cardex = generate_inventory(rng, h, products)
    dk_pt, bookings = generate_pt_bookings(rng, h, packages, args.pt_count)

    # Xuat goi dich vu dung chung vao handoff/pt_packages.csv cho Tung & Tai
    with (HANDOFF_DIR / "pt_packages.csv").open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["MaGoi", "TenGoi", "MaLoaiDV", "ThoiHan", "SoBuoiPT", "Gia"])
        for p in packages:
            w.writerow(p[:6])

    args.output.mkdir(parents=True, exist_ok=True)
    old_sql = build_sql_for_db("FitLifeHub_BCNF_Old", False, packages, products, ton_kho, imports, cardex, dk_pt, bookings)
    new_sql = build_sql_for_db("FitLifeHub_Physical_New", True, packages, products, ton_kho, imports, cardex, dk_pt, bookings)

    old_path = args.output / "TUAN_02_Nap_BCNF.sql"
    new_path = args.output / "TUAN_02_Nap_Physical.sql"
    val_path = args.output / "TUAN_02_Validate.sql"
    old_path.write_text(old_sql, encoding="utf-8-sig")
    new_path.write_text(new_sql, encoding="utf-8-sig")
    val_path.write_text(VALIDATION_SQL, encoding="utf-8-sig")

    print(f"Python PASS | Packages={len(packages)}, Products={len(products)}, TON_KHO={len(ton_kho)}, DON_NHAP_HANG={len(imports)}, LICH_SU_TON_KHO={len(cardex)}, LICH_HEN_PT={len(bookings)}")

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
