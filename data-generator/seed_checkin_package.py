"""
FitLife Hub — Data Generator cho Slice 1 ([P1 - TUNG-02]).

Sinh du lieu xac dinh (SEED = 23120399) cho:
  - CUA_KIEM_SOAT (~48 cua = 4 cua/chi nhanh x 12 chi nhanh)
  - DANG_KY_GOI (100.000 - 120.000 dong)
  - CHECK_IN (550.000 - 600.000 dong, trai deu 12 thang, ~55% khung 17:00-20:00)
  - LUOT_CHECK_IN_DANG_MO (dong bo 100% cac luot CHECK_IN co ThoiGianRa IS NULL)
  - THONG_KE_LAP_DAY_KHUNG_GIO (backfill 100% tu du lieu CHECK_IN)

Ho tro xuat CSV (UTF-8 BOM) + script BULK INSERT cho ca 2 DB:
  - FitLifeHub_BCNF_Old (Muc 1 - BCNF)
  - FitLifeHub_Physical_New (Muc 2 - Vat ly moi, bat IsBulkSeeding = 1)
"""

from __future__ import annotations

import argparse
import csv
from collections import defaultdict
from datetime import date, datetime, time, timedelta
from pathlib import Path
import random

SEED = 23120399
REF_DATE = date(2026, 12, 16)
START_DATE = date(2025, 12, 17)  # 12 thang (365 ngay) den 2026-12-16

DEFAULT_PACKAGES = [
    ("GOI001", "DV01", 30, None),
    ("GOI002", "DV01", 90, None),
    ("GOI003", "DV01", 180, None),
    ("GOI004", "DV01", 365, None),
    ("GOI005", "DV02", 30, None),
    ("GOI006", "DV02", 90, None),
    ("GOI007", "DV03", 30, None),
    ("GOI008", "DV03", 90, None),
    ("GOI009", "DV04", 60, 12),
    ("GOI010", "DV04", 90, 24),
    ("GOI011", "DV05", 30, None),
    ("GOI012", "DV06", 30, None),
]


def load_package_catalog(handoff_dir: Path | None) -> list[tuple[str, str, int, int | None]]:
    """Doc danh muc goi tu handoff/pt_packages.csv (cua Tuan) hoac dung mac dinh."""
    if handoff_dir and (handoff_dir / "pt_packages.csv").exists():
        catalog = []
        with (handoff_dir / "pt_packages.csv").open("r", encoding="utf-8-sig", newline="") as f:
            for row in csv.DictReader(f):
                thoi_han = int(row["ThoiHan"]) if row.get("ThoiHan", "").strip() else 60
                so_buoi = int(row["SoBuoiPT"]) if row.get("SoBuoiPT", "").strip() else None
                catalog.append((row["MaGoi"].strip(), row["MaLoaiDV"].strip(), thoi_han, so_buoi))
        if catalog:
            return catalog
    return list(DEFAULT_PACKAGES)


def load_package_sales(
    rng: random.Random,
    handoff_dir: Path,
    package_catalog: list[tuple[str, str, int, int | None]],
) -> list[dict]:
    """Doc handoff/package_sales.csv cua Tai va sinh DANG_KY_GOI khop 100% RB06."""
    sales_path = handoff_dir / "package_sales.csv"
    catalog_map = {ma_goi: (ma_loai, thoi_han, so_buoi) for ma_goi, ma_loai, thoi_han, so_buoi in package_catalog}
    packages = []
    idx = 1

    with sales_path.open("r", encoding="utf-8-sig", newline="") as f:
        for row in csv.DictReader(f):
            ma_hd = row["MaHD"].strip()
            ma_cthd = int(row["MaCTHD"])
            ma_hv = row["MaHV"].strip()
            ma_goi = row["MaGoi"].strip()
            ma_loai_csv = row["MaLoaiDV"].strip()
            ngay_bd = date.fromisoformat(row["NgayLap"].strip()[:10])
            so_luong = max(1, int(row["SoLuong"]))
            trang_thai_hd = row["TrangThaiHD"].strip()

            _, thoi_han, so_buoi_pt = catalog_map.get(
                ma_goi, (ma_loai_csv, 60, 12 if ma_loai_csv == "DV04" else None)
            )
            ngay_kt = ngay_bd + timedelta(days=thoi_han)
            trang_thai = "Hoạt động" if trang_thai_hd == "Đã thanh toán" else "Đã hủy"

            for _ in range(so_luong):
                so_buoi_con_lai = None
                if so_buoi_pt is not None:
                    so_buoi_con_lai = rng.randint(0, so_buoi_pt) if trang_thai == "Hoạt động" else so_buoi_pt

                packages.append({
                    "MaDK": f"DK{idx:07d}",
                    "MaHV": ma_hv,
                    "MaGoi": ma_goi,
                    "MaLoaiDV": ma_loai_csv,
                    "MaHD": ma_hd,
                    "MaCTHD": ma_cthd,
                    "NgayBatDau": ngay_bd,
                    "NgayKetThuc": ngay_kt,
                    "TrangThai": trang_thai,
                    "SoBuoiPTConLai": so_buoi_con_lai,
                })
                idx += 1

    return packages


def load_branches(handoff_dir: Path | None) -> list[dict]:
    """Doc 12 chi nhanh tu handoff/branch_ids.csv hoac tao danh sach mac dinh."""
    if handoff_dir and (handoff_dir / "branch_ids.csv").exists():
        branches = []
        with (handoff_dir / "branch_ids.csv").open("r", encoding="utf-8-sig", newline="") as f:
            for row in csv.DictReader(f):
                branches.append({
                    "MaCN": row["MaCN"].strip(),
                    "GioMoCua": time.fromisoformat(row["GioMoCua"].strip()),
                    "GioDongCua": time.fromisoformat(row["GioDongCua"].strip()),
                    "SucChuaToiDa": int(row["SucChuaToiDa"]),
                })
        return branches

    return [
        {
            "MaCN": f"CN{i:02d}",
            "GioMoCua": time(5, 0, 0),
            "GioDongCua": time(22, 0, 0),
            "SucChuaToiDa": 200 + ((i * 15) % 110),
        }
        for i in range(1, 13)
    ]


def load_branch_services(handoff_dir: Path | None, branches: list[dict]) -> dict[str, set[str]]:
    """Doc danh sach MaLoaiDV dang cung cap tai moi chi nhanh."""
    services: dict[str, set[str]] = defaultdict(set)
    if handoff_dir and (handoff_dir / "branch_services.csv").exists():
        with (handoff_dir / "branch_services.csv").open("r", encoding="utf-8-sig", newline="") as f:
            for row in csv.DictReader(f):
                if not row.get("DenLuc", "").strip():
                    services[row["MaCN"].strip()].add(row["MaLoaiDV"].strip())
        return services

    for b in branches:
        services[b["MaCN"]].update({"DV01", "DV02", "DV03", "DV04", "DV05", "DV06"})
    return services


def load_members(handoff_dir: Path | None, fallback_count: int = 80_000) -> list[dict]:
    """Doc 80.000 hoi vien tu handoff/member_ids.csv hoac tao danh sach mac dinh."""
    if handoff_dir and (handoff_dir / "member_ids.csv").exists():
        members = []
        with (handoff_dir / "member_ids.csv").open("r", encoding="utf-8-sig", newline="") as f:
            for row in csv.DictReader(f):
                members.append({
                    "MaHV": row["MaHV"].strip(),
                    "NgayDangKy": date.fromisoformat(row["NgayDangKy"].strip()),
                    "TrangThai": row["TrangThai"].strip(),
                })
        return members

    rng = random.Random(SEED + 1)
    members = []
    for i in range(1, fallback_count + 1):
        reg_days = rng.randint(0, 1500)
        reg_date = REF_DATE - timedelta(days=reg_days)
        status = "Hoạt động" if rng.random() < 0.94 else "Ngừng hoạt động"
        members.append({"MaHV": f"HV{i:06d}", "NgayDangKy": reg_date, "TrangThai": status})
    return members


def generate_gates(branches: list[dict]) -> list[dict]:
    """Sinh 48 cua kiem soat (4 cua/chi nhanh x 12 chi nhanh)."""
    gates = []
    idx = 1
    for b in branches:
        for slot in range(1, 5):
            status = "Hoạt động"
            if idx == 47:
                status = "Tạm ngưng"
            elif idx == 48:
                status = "Ngừng sử dụng"
            gates.append({
                "MaCua": f"CUA{idx:03d}",
                "MaCN": b["MaCN"],
                "TenCua": f"Cửa {slot} - {b['MaCN']}",
                "TrangThai": status,
            })
            idx += 1
    return gates


def generate_packages(
    rng: random.Random,
    members: list[dict],
    package_catalog: list[tuple[str, str, int, int | None]],
    num_packages: int,
) -> list[dict]:
    """Sinh 100.000 - 120.000 dong DANG_KY_GOI tuan thu NgayBatDau >= NgayDangKy."""
    packages = []
    num_members = len(members)
    # Bao dam phan lon hoi vien hoat dong deu co it nhat 1 goi con hieu luc
    active_members = [m for m in members if m["TrangThai"] == "Hoạt động"]

    for idx in range(1, num_packages + 1):
        if idx <= len(active_members):
            m = active_members[idx - 1]
            force_active = True
        else:
            m = members[rng.randrange(num_members)]
            force_active = False

        ma_goi, ma_loai, thoi_han, so_buoi_pt = package_catalog[rng.randrange(len(package_catalog))]
        min_start = max(m["NgayDangKy"], START_DATE - timedelta(days=180))

        if force_active:
            # Goi con hieu luc bao phu REF_DATE va mot phan nam 2026
            start_offset = rng.randint(0, max(1, (REF_DATE - min_start).days))
            ngay_bd = min(REF_DATE, min_start + timedelta(days=start_offset))
            if (REF_DATE - ngay_bd).days >= thoi_han:
                ngay_bd = max(m["NgayDangKy"], REF_DATE - timedelta(days=rng.randint(1, max(1, thoi_han - 1))))
            ngay_kt = ngay_bd + timedelta(days=thoi_han)
            trang_thai = "Hoạt động"
        else:
            span = max(1, (REF_DATE - min_start).days)
            ngay_bd = min_start + timedelta(days=rng.randint(0, span))
            ngay_kt = ngay_bd + timedelta(days=thoi_han)
            trang_thai = "Đã hủy" if rng.random() < 0.05 else "Hoạt động"

        so_buoi_con_lai = None
        if so_buoi_pt is not None:
            so_buoi_con_lai = rng.randint(0, so_buoi_pt)

        ma_hd = f"HD{(idx - 1) // 2 + 1:07d}"
        ma_cthd = 1 if idx % 2 == 1 else 2

        packages.append({
            "MaDK": f"DK{idx:07d}",
            "MaHV": m["MaHV"],
            "MaGoi": ma_goi,
            "MaLoaiDV": ma_loai,
            "MaHD": ma_hd,
            "MaCTHD": ma_cthd,
            "NgayBatDau": ngay_bd,
            "NgayKetThuc": ngay_kt,
            "TrangThai": trang_thai,
            "SoBuoiPTConLai": so_buoi_con_lai,
        })
    return packages


def pick_checkin_time(rng: random.Random, open_t: time, close_t: time) -> time:
    """Chon gio check-in: ~55% vao 17:00-20:00, ~20% sang som, ~25% cac gio con lai."""
    p = rng.random()
    if p < 0.55:
        sec = rng.randint(17 * 3600, 19 * 3600 + 59 * 60 + 59)
    elif p < 0.75:
        start_sec = max(open_t.hour * 3600 + open_t.minute * 60, 5 * 3600 + 30 * 60)
        sec = rng.randint(start_sec, 8 * 3600 + 59 * 60)
    else:
        # 09:00 - 16:59 hoac 20:00 - (close - 30m)
        if rng.random() < 0.85:
            sec = rng.randint(9 * 3600, 16 * 3600 + 59 * 60)
        else:
            max_sec = close_t.hour * 3600 + close_t.minute * 60 - 1800
            sec = rng.randint(20 * 3600, max(20 * 3600, max_sec))
    h, rem = divmod(sec, 3600)
    m, s = divmod(rem, 60)
    return time(h, m, s)


def compute_occupancy_stats(
    events_by_bucket: dict[tuple[date, int, str], list[tuple[int, int]]],
    branch_cap: dict[str, int],
    checkin_counts: dict[tuple[date, int, str], int],
) -> list[dict]:
    """Tinh TongLuotVao va SoNguoiDongThoiMax bang sweep-line theo (Ngay, KhungGio, MaCN)."""
    rows = []
    all_keys = sorted(set(checkin_counts.keys()) | set(events_by_bucket.keys()))
    for ngay, gio, ma_cn in all_keys:
        total_in = checkin_counts.get((ngay, gio, ma_cn), 0)
        events = events_by_bucket.get((ngay, gio, ma_cn), [])
        events.sort(key=lambda x: (x[0], -x[1]))
        cur = 0
        max_conc = 0
        for _, delta in events:
            cur += delta
            if cur > max_conc:
                max_conc = cur
        if max_conc < 1 and total_in > 0:
            max_conc = 1
        rows.append({
            "Ngay": ngay.isoformat(),
            "KhungGio": gio,
            "MaCN": ma_cn,
            "TongLuotVao": total_in,
            "SoNguoiDongThoiMax": max_conc,
            "SucChuaSnapshot": branch_cap[ma_cn],
        })
    return rows


def generate_checkins_and_stats(
    rng: random.Random,
    branches: list[dict],
    branch_services: dict[str, set[str]],
    gates: list[dict],
    packages: list[dict],
    num_checkins: int,
    num_open_end: int = 240,
) -> tuple[list[dict], list[dict]]:
    """Sinh 550.000 - 600.000 dong CHECK_IN trai deu 12 thang + backfill thong ke lap day."""
    active_gates_by_cn: dict[str, list[str]] = defaultdict(list)
    for g in gates:
        if g["TrangThai"] == "Hoạt động":
            active_gates_by_cn[g["MaCN"]].append(g["MaCua"])

    branch_map = {b["MaCN"]: b for b in branches}
    branch_cap = {b["MaCN"]: b["SucChuaToiDa"] for b in branches}

    # Chi lay cac goi dang hoat dong co hieu luc giao voi [START_DATE, REF_DATE]
    eligible = []
    for p in packages:
        if p["TrangThai"] != "Hoạt động":
            continue
        if p["SoBuoiPTConLai"] is not None and p["SoBuoiPTConLai"] <= 0:
            continue
        w_start = max(p["NgayBatDau"], START_DATE)
        w_end = min(p["NgayKetThuc"], REF_DATE)
        if w_start <= w_end:
            eligible.append((p["MaHV"], p["MaLoaiDV"], w_start, w_end))

    # Map (MaLoaiDV) -> danh sach MaCN dang cung cap
    cns_by_service: dict[str, list[str]] = defaultdict(list)
    for cn, dvs in branch_services.items():
        if active_gates_by_cn[cn]:
            for dv in dvs:
                cns_by_service[dv].append(cn)

    total_days = (REF_DATE - START_DATE).days + 1
    checkins = []
    checkin_counts: dict[tuple[date, int, str], int] = defaultdict(int)
    events_by_bucket: dict[tuple[date, int, str], list[tuple[int, int]]] = defaultdict(list)

    # Chon tap hoi vien co luot dang mo (ThoiGianRa IS NULL) vao ngay REF_DATE (<= 1/HV)
    open_members_seen: set[str] = set()
    open_target_start = num_checkins - num_open_end

    n_elig = len(eligible)
    for ci_id in range(1, num_checkins + 1):
        is_open = ci_id > open_target_start
        if is_open:
            # Bao dam moi MaHV chi co toi da 1 luot dang mo trong ngay REF_DATE
            for _ in range(20):
                ma_hv, ma_loai, w_start, w_end = eligible[rng.randrange(n_elig)]
                if w_end == REF_DATE and ma_hv not in open_members_seen:
                    open_members_seen.add(ma_hv)
                    ngay = REF_DATE
                    break
            else:
                ma_hv, ma_loai, w_start, w_end = eligible[rng.randrange(n_elig)]
                is_open = False
                span = (w_end - w_start).days
                ngay = w_start + timedelta(days=rng.randint(0, span))
        else:
            ma_hv, ma_loai, w_start, w_end = eligible[rng.randrange(n_elig)]
            span = (w_end - w_start).days
            # Giu phan bo deu theo thang trong [START_DATE, REF_DATE]
            if span >= 30 and rng.random() < 0.35:
                ngay = START_DATE + timedelta(days=rng.randrange(total_days))
                if not (w_start <= ngay <= w_end):
                    ngay = w_start + timedelta(days=rng.randint(0, span))
            else:
                ngay = w_start + timedelta(days=rng.randint(0, span))

        cn_choices = cns_by_service.get(ma_loai) or list(active_gates_by_cn.keys())
        ma_cn = cn_choices[rng.randrange(len(cn_choices))]
        ma_cua = active_gates_by_cn[ma_cn][rng.randrange(len(active_gates_by_cn[ma_cn]))]

        b_info = branch_map[ma_cn]
        t_in = pick_checkin_time(rng, b_info["GioMoCua"], b_info["GioDongCua"])
        dt_in = datetime.combine(ngay, t_in)

        if is_open:
            dt_out = None
            end_dt_for_stat = datetime.combine(ngay, b_info["GioDongCua"])
        else:
            dur_min = rng.randint(45, 120)
            close_dt = datetime.combine(ngay, b_info["GioDongCua"])
            dt_out = min(close_dt, dt_in + timedelta(minutes=dur_min))
            if dt_out < dt_in:
                dt_out = dt_in
            end_dt_for_stat = dt_out

        checkins.append({
            "MaCheckIn": ci_id,
            "MaHV": ma_hv,
            "MaCN": ma_cn,
            "MaCua": ma_cua,
            "ThoiGianVao": dt_in.strftime("%Y-%m-%d %H:%M:%S"),
            "ThoiGianRa": dt_out.strftime("%Y-%m-%d %H:%M:%S") if dt_out else "",
        })

        # Cap nhat thong ke lap day theo tung gio ma luot tap hien dien
        checkin_counts[(ngay, dt_in.hour, ma_cn)] += 1
        start_hour = dt_in.hour
        end_hour = min(23, end_dt_for_stat.hour)
        for h in range(start_hour, end_hour + 1):
            b_start = datetime.combine(ngay, time(h, 0, 0))
            b_end = datetime.combine(ngay, time(h, 59, 59))
            s_sec = max(0, int((max(dt_in, b_start) - b_start).total_seconds()))
            e_sec = min(3599, int((min(end_dt_for_stat, b_end) - b_start).total_seconds()))
            if e_sec >= s_sec:
                events_by_bucket[(ngay, h, ma_cn)].append((s_sec, 1))
                events_by_bucket[(ngay, h, ma_cn)].append((e_sec + 1, -1))

    stats = compute_occupancy_stats(events_by_bucket, branch_cap, checkin_counts)
    return checkins, stats


def write_csv(path: Path, fieldnames: list[str], rows: list[dict]) -> None:
    """Ghi CSV chuan UTF-8 BOM de BULK INSERT trong SQL Server doc dung tieng Viet."""
    with path.open("w", encoding="utf-8-sig", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def write_bulk_sql(out_dir: Path) -> Path:
    """Tao script BULK INSERT nap vao ca FitLifeHub_BCNF_Old va FitLifeHub_Physical_New."""
    sql_path = out_dir / "load_checkin_package.sql"
    p = str(out_dir.resolve())
    sql = f"""-- ============================================================================
-- load_checkin_package.sql (Generated by seed_checkin_package.py)
-- Nap du lieu dong bo vao FitLifeHub_BCNF_Old va FitLifeHub_Physical_New.
-- ============================================================================
SET NOCOUNT ON;
GO

-- 1. Nap vao DB Muc 1: FitLifeHub_BCNF_Old
USE FitLifeHub_BCNF_Old;
GO

BULK INSERT dbo.CUA_KIEM_SOAT
FROM N'{p}\\cua_kiem_soat.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a', CODEPAGE = '65001', CHECK_CONSTRAINTS, TABLOCK);

BULK INSERT dbo.DANG_KY_GOI
FROM N'{p}\\dang_ky_goi_bcnf.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a', CODEPAGE = '65001', CHECK_CONSTRAINTS, TABLOCK);

BULK INSERT dbo.CHECK_IN
FROM N'{p}\\check_in_bcnf.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a', CODEPAGE = '65001', KEEPIDENTITY, CHECK_CONSTRAINTS, TABLOCK);

ALTER TABLE dbo.CUA_KIEM_SOAT WITH CHECK CHECK CONSTRAINT ALL;
ALTER TABLE dbo.DANG_KY_GOI   WITH CHECK CHECK CONSTRAINT ALL;
ALTER TABLE dbo.CHECK_IN      WITH CHECK CHECK CONSTRAINT ALL;
GO

-- 2. Nap vao DB Muc 2: FitLifeHub_Physical_New (bat IsBulkSeeding = 1)
USE FitLifeHub_Physical_New;
GO

EXEC sys.sp_set_session_context @key = N'IsBulkSeeding', @value = 1;
GO

BULK INSERT dbo.CUA_KIEM_SOAT
FROM N'{p}\\cua_kiem_soat.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a', CODEPAGE = '65001', CHECK_CONSTRAINTS, TABLOCK);

BULK INSERT dbo.DANG_KY_GOI
FROM N'{p}\\dang_ky_goi_physical.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a', CODEPAGE = '65001', CHECK_CONSTRAINTS, TABLOCK);

BULK INSERT dbo.CHECK_IN
FROM N'{p}\\check_in_physical.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a', CODEPAGE = '65001', KEEPIDENTITY, CHECK_CONSTRAINTS, TABLOCK);

-- Dong bo 100% LUOT_CHECK_IN_DANG_MO tu CHECK_IN
INSERT INTO dbo.LUOT_CHECK_IN_DANG_MO (MaHV, MaCheckIn, MaCN, MaCua, ThoiGianVao)
SELECT MaHV, MaCheckIn, MaCN, MaCua, ThoiGianVao
FROM dbo.CHECK_IN
WHERE ThoiGianRa IS NULL;

-- Backfill THONG_KE_LAP_DAY_KHUNG_GIO khop 100% voi CHECK_IN
BULK INSERT dbo.THONG_KE_LAP_DAY_KHUNG_GIO
FROM N'{p}\\thong_ke_lap_day_khung_gio.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a', CODEPAGE = '65001', CHECK_CONSTRAINTS, TABLOCK);

ALTER TABLE dbo.CUA_KIEM_SOAT               WITH CHECK CHECK CONSTRAINT ALL;
ALTER TABLE dbo.DANG_KY_GOI                 WITH CHECK CHECK CONSTRAINT ALL;
ALTER TABLE dbo.CHECK_IN                    WITH CHECK CHECK CONSTRAINT ALL;
ALTER TABLE dbo.LUOT_CHECK_IN_DANG_MO       WITH CHECK CHECK CONSTRAINT ALL;
ALTER TABLE dbo.THONG_KE_LAP_DAY_KHUNG_GIO  WITH CHECK CHECK CONSTRAINT ALL;

EXEC sys.sp_set_session_context @key = N'IsBulkSeeding', @value = NULL;
GO

-- 3. Kiem chung COUNT(*) giua 2 DB
SELECT N'CUA_KIEM_SOAT' AS Bang,
       (SELECT COUNT(*) FROM FitLifeHub_BCNF_Old.dbo.CUA_KIEM_SOAT) AS BCNF_Old,
       (SELECT COUNT(*) FROM FitLifeHub_Physical_New.dbo.CUA_KIEM_SOAT) AS Physical_New
UNION ALL
SELECT N'DANG_KY_GOI',
       (SELECT COUNT(*) FROM FitLifeHub_BCNF_Old.dbo.DANG_KY_GOI),
       (SELECT COUNT(*) FROM FitLifeHub_Physical_New.dbo.DANG_KY_GOI)
UNION ALL
SELECT N'CHECK_IN',
       (SELECT COUNT(*) FROM FitLifeHub_BCNF_Old.dbo.CHECK_IN),
       (SELECT COUNT(*) FROM FitLifeHub_Physical_New.dbo.CHECK_IN)
UNION ALL
SELECT N'LUOT_CHECK_IN_DANG_MO',
       (SELECT COUNT(*) FROM FitLifeHub_Physical_New.dbo.CHECK_IN WHERE ThoiGianRa IS NULL),
       (SELECT COUNT(*) FROM FitLifeHub_Physical_New.dbo.LUOT_CHECK_IN_DANG_MO)
UNION ALL
SELECT N'THONG_KE_LAP_DAY_KHUNG_GIO (TongLuotVao vs CHECK_IN)',
       (SELECT COUNT(*) FROM FitLifeHub_Physical_New.dbo.CHECK_IN),
       (SELECT SUM(TongLuotVao) FROM FitLifeHub_Physical_New.dbo.THONG_KE_LAP_DAY_KHUNG_GIO);
GO
"""
    sql_path.write_text(sql, encoding="utf-8-sig")
    return sql_path


def main() -> None:
    parser = argparse.ArgumentParser(description="FitLife Hub Slice 1 Data Generator ([P1 - TUNG-02])")
    parser.add_argument("--handoff-dir", type=Path, default=Path(__file__).resolve().parent / "handoff")
    parser.add_argument("--out-dir", type=Path, default=Path(__file__).resolve().parent / "output")
    parser.add_argument("--num-packages", type=int, default=110_000)
    parser.add_argument("--num-checkins", type=int, default=570_000)
    parser.add_argument("--num-open", type=int, default=240)
    args = parser.parse_args()

    rng = random.Random(SEED)
    handoff = args.handoff_dir if args.handoff_dir.exists() else None
    args.out_dir.mkdir(parents=True, exist_ok=True)

    print(f"[1/5] Doc du lieu nguon (handoff={'CO' if handoff else 'MAC DINH'})...")
    branches = load_branches(handoff)
    branch_services = load_branch_services(handoff, branches)
    members = load_members(handoff)
    package_catalog = load_package_catalog(handoff)

    print("[2/5] Sinh CUA_KIEM_SOAT (~48 cua)...")
    gates = generate_gates(branches)
    write_csv(args.out_dir / "cua_kiem_soat.csv", ["MaCua", "MaCN", "TenCua", "TrangThai"], gates)

    if handoff and (handoff / "package_sales.csv").exists():
        print("[3/5] Doc handoff/package_sales.csv cua Tai & sinh DANG_KY_GOI (RB06)...")
        packages = load_package_sales(rng, handoff, package_catalog)
    else:
        print(f"[3/5] Sinh DANG_KY_GOI mac dinh ({args.num_packages:,} dong)...")
        packages = generate_packages(rng, members, package_catalog, args.num_packages)
    bcnf_pkg_rows = [
        {
            "MaDK": p["MaDK"],
            "MaHD": p["MaHD"],
            "MaCTHD": p["MaCTHD"],
            "NgayBatDau": p["NgayBatDau"].isoformat(),
            "NgayKetThuc": p["NgayKetThuc"].isoformat(),
            "TrangThai": p["TrangThai"],
            "SoBuoiPTConLai": "" if p["SoBuoiPTConLai"] is None else p["SoBuoiPTConLai"],
        }
        for p in packages
    ]
    phys_pkg_rows = [
        {
            "MaDK": p["MaDK"],
            "MaHV": p["MaHV"],
            "MaGoi": p["MaGoi"],
            "MaLoaiDV": p["MaLoaiDV"],
            "MaHD": p["MaHD"],
            "MaCTHD": p["MaCTHD"],
            "NgayBatDau": p["NgayBatDau"].isoformat(),
            "NgayKetThuc": p["NgayKetThuc"].isoformat(),
            "TrangThai": p["TrangThai"],
            "SoBuoiPTConLai": "" if p["SoBuoiPTConLai"] is None else p["SoBuoiPTConLai"],
        }
        for p in packages
    ]
    write_csv(
        args.out_dir / "dang_ky_goi_bcnf.csv",
        ["MaDK", "MaHD", "MaCTHD", "NgayBatDau", "NgayKetThuc", "TrangThai", "SoBuoiPTConLai"],
        bcnf_pkg_rows,
    )
    write_csv(
        args.out_dir / "dang_ky_goi_physical.csv",
        ["MaDK", "MaHV", "MaGoi", "MaLoaiDV", "MaHD", "MaCTHD", "NgayBatDau", "NgayKetThuc", "TrangThai", "SoBuoiPTConLai"],
        phys_pkg_rows,
    )

    # Xuat handoff/pt_registrations.csv cho Lat cat 2 (TUAN-02) doc truc tiep
    handoff_out = Path(__file__).resolve().parent / "handoff"
    handoff_out.mkdir(parents=True, exist_ok=True)
    pt_reg_rows = [
        {
            "MaDK": p["MaDK"],
            "MaHV": p["MaHV"],
            "NgayBatDau": p["NgayBatDau"].isoformat(),
            "NgayKetThuc": p["NgayKetThuc"].isoformat(),
            "SoBuoiPTConLai": p["SoBuoiPTConLai"],
        }
        for p in packages
        if p["MaLoaiDV"] == "DV04" and p["TrangThai"] == "Hoạt động"
    ]
    write_csv(
        handoff_out / "pt_registrations.csv",
        ["MaDK", "MaHV", "NgayBatDau", "NgayKetThuc", "SoBuoiPTConLai"],
        pt_reg_rows,
    )

    print(f"[4/5] Sinh CHECK_IN ({args.num_checkins:,} dong) & Backfill THONG_KE_LAP_DAY_KHUNG_GIO...")
    checkins, stats = generate_checkins_and_stats(
        rng, branches, branch_services, gates, packages, args.num_checkins, args.num_open
    )
    bcnf_ci_rows = [
        {
            "MaCheckIn": c["MaCheckIn"],
            "MaHV": c["MaHV"],
            "MaCua": c["MaCua"],
            "ThoiGianVao": c["ThoiGianVao"],
            "ThoiGianRa": c["ThoiGianRa"],
        }
        for c in checkins
    ]
    write_csv(
        args.out_dir / "check_in_bcnf.csv",
        ["MaCheckIn", "MaHV", "MaCua", "ThoiGianVao", "ThoiGianRa"],
        bcnf_ci_rows,
    )
    write_csv(
        args.out_dir / "check_in_physical.csv",
        ["MaCheckIn", "MaHV", "MaCN", "MaCua", "ThoiGianVao", "ThoiGianRa"],
        checkins,
    )
    write_csv(
        args.out_dir / "thong_ke_lap_day_khung_gio.csv",
        ["Ngay", "KhungGio", "MaCN", "TongLuotVao", "SoNguoiDongThoiMax", "SucChuaSnapshot"],
        stats,
    )

    sql_path = write_bulk_sql(args.out_dir)

    peak_count = sum(1 for c in checkins if 17 <= int(c["ThoiGianVao"][11:13]) < 20)
    open_count = sum(1 for c in checkins if c["ThoiGianRa"] == "")
    print("[5/5] Hoan tat!")
    print(f"  - CUA_KIEM_SOAT: {len(gates):,}")
    print(f"  - DANG_KY_GOI  : {len(packages):,} (PT hoat dong handoff: {len(pt_reg_rows):,})")
    print(f"  - CHECK_IN     : {len(checkins):,} (17h-20h: {peak_count:,} = {peak_count/len(checkins)*100:.1f}%, dang mo: {open_count})")
    print(f"  - THONG_KE     : {len(stats):,} dong (TongLuotVao = {sum(s['TongLuotVao'] for s in stats):,})")
    print(f"  - SQL loader   : {sql_path}")


if __name__ == "__main__":
    main()
