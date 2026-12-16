"""Dữ liệu giả FitLife Hub, theo hợp đồng cột HIEU-01 v2. Không cần thư viện ngoài."""
from collections import Counter, defaultdict
from datetime import date, datetime, timedelta
from random import Random

from demo_accounts import USERS, demo_hashes, new_demo

AS_OF = date(2026, 12, 16)
SEED = 24120310
MEMBERS = 80_000
COACH, MANAGER, DESK, SALES = "HLV", "Quản lý chi nhánh", "Lễ tân", "Nhân viên bán hàng"
ROLES = (COACH, MANAGER, DESK, SALES)
SERVICES = ("Gym", "Yoga", "GroupX", "PT 1-1", "Spa", "Sauna")
CAPACITIES = (300, 280, 265, 250, 240, 220, 290, 275, 235, 260, 180, 150)
# Ba nhóm đủ 12 HLV và 4 HLV cuối danh sách. Mã số bắt đầu từ 1.
DEMO_COACHES = {f"NV{i:04d}" for i in (*range(1, 13), *range(37, 61), *range(397, 401))}
BRANCHES = (
    ("Quận 1", "TP.HCM"), ("Thủ Đức", "TP.HCM"), ("Tân Bình", "TP.HCM"),
    ("Phú Nhuận", "TP.HCM"), ("Bình Thạnh", "TP.HCM"), ("Quận 7", "TP.HCM"),
    ("Cầu Giấy", "Hà Nội"), ("Đống Đa", "Hà Nội"), ("Tây Hồ", "Hà Nội"),
    ("Hải Châu", "Đà Nẵng"), ("Sơn Trà", "Đà Nẵng"), ("Ninh Kiều", "Cần Thơ"),
)
# Thứ tự cũng là thứ tự nạp. Khóa chính nằm ở cột đầu của mỗi bảng.
SCHEMA = {
    "HANG_HOI_VIEN": "MaHang:v20 TenHang:n20 NguongChiTieu:money",
    "LOAI_DICH_VU": "MaLoaiDV:v20 TenLoaiDV:n100",
    "CHI_NHANH": "MaCN:v20 TenCN:n150 DiaChi:n255 SDT:v15 GioMoCua:time GioDongCua:time SucChuaToiDa:int TrangThai:n30",
    "DICH_VU_CHI_NHANH": "MaCungCap:v20 MaCN:v20 MaLoaiDV:v20 TuLuc:dt DenLuc:dt",
    "NHAN_VIEN": "MaNV:v20 HoTen:n100 SDT:v15 ChucVu:n40 ThoiDiemVaoLam:dt ThoiDiemNghiViec:dt",
    "LICH_SU_CONG_TAC": "MaCongTac:v20 MaNV:v20 MaCN:v20 ChucVu:n40 TuLuc:dt DenLuc:dt LyDo:n255",
    "LICH_SU_LUONG": "MaLuong:v20 MaNV:v20 TuLuc:dt DenLuc:dt LuongCoBan:money DonGiaHoaHongPT:money",
    "HOI_VIEN": "MaHV:v20 HoTen:n100 SDT:v15 Email:n254 CCCD:v20 GioiTinh:n10 NgaySinh:date NgayDangKy:date TrangThai:n20 DiemLoyalty:int MaHang:v20",
    "TAI_KHOAN": "MaTK:v20 TenDangNhap:n128 MatKhauHash:v255 VaiTro:n40 MaHV:v20 MaNV:v20 TrangThai:n20",
}
COLUMNS = {t: dict(field.split(":") for field in cols.split()) for t, cols in SCHEMA.items()}
SIZES = dict(zip(SCHEMA, (3, 6, 12, 80, 400, 1200, 1200, MEMBERS, MEMBERS + 329)))
# Giá trị đánh dấu vô hiệu, không phải thông tin xác thực. Không tạo login SQL.
DISABLED = "!SEED_DISABLED!"
LAST = "Nguyễn Trần Lê Phạm Hoàng Huỳnh Phan Vũ Võ Đặng Bùi Đỗ Hồ Ngô Dương Lý Cao Đinh".split()
MIDDLE = {"Nam": "Minh Gia Đức Quốc Anh Hữu Thành Văn Ngọc".split(),
          "Nữ": "Ngọc Thu Thị Bảo Minh Khánh Thanh Quỳnh Mai".split()}
FIRST = {"Nam": "Khang Sơn Hải Minh Quân Huy Tú Phúc Duy Kiên Khôi Nam Dũng Long Phong Hưng Tâm".split(),
         "Nữ": "An Vy Trang Linh Vân Hân Châu Hà Nhi Yến Hương Phương Ngân Giang Mai Anh Thảo".split()}


def person(rng):
    gender = rng.choice(("Nam", "Nữ"))
    return " ".join((rng.choice(LAST), rng.choice(MIDDLE[gender]), rng.choice(FIRST[gender]))), gender


def branch(i):
    return f"CN{i % 12 + 1:02d}"


def stamp(year, month=1, day=1):
    return datetime(year, month, day).isoformat()


def intervals(starts):
    return zip(starts, starts[1:] + [None])


def locations(data):
    for num, name in enumerate(SERVICES, 1):
        data["LOAI_DICH_VU"].append((f"DV{num:02d}", name))
    rows = data["DICH_VU_CHI_NHANH"]
    for idx, (name, city) in enumerate(BRANCHES):
        cn = branch(idx)
        data["CHI_NHANH"].append((cn, "FitLife " + name, f"{10+idx} Đường Mô Phỏng, {name}, {city}",
            f"0002{idx+1:06d}", "05:00:00", "22:00:00", CAPACITIES[idx], "Hoạt động"))
        for service, kind in data["LOAI_DICH_VU"]:
            # 72 dịch vụ đang mở + 8 khoảng Sauna đã kết thúc. PT hoạt động liên tục.
            spans = [(stamp(2017), None)]
            if kind == "Sauna" and idx < 8:
                spans = [(stamp(2017), stamp(2021, 2)), (stamp(2021, 4), None)]
            for start, end in spans:
                rows.append((f"CC{len(rows)+1:04d}", cn, service, start, end))


def account(code, role, hv=None, nv=None):
    return ("TK" + code, code.lower(), DISABLED, role, hv, nv, "Đã khóa")


def employees(data, rng, *, legacy=False):
    jobs, pay = data["LICH_SU_CONG_TAC"], data["LICH_SU_LUONG"]
    # 12 NV trong một nhóm luân chuyển cùng lúc để số HLV/chi nhánh ổn định.
    # Mỗi 4 nhóm có trung bình 3 khoảng/người theo mẫu 3, 1, 5, 3.
    for i in range(400):
        code, group = f"NV{i+1:04d}", i // 12
        role = COACH if i < 216 else MANAGER if i < 228 else DESK if i < 324 else SALES
        if not legacy and i >= 396:
            role = COACH
        join = stamp(rng.randint(2018, 2020), rng.randint(1, 12), rng.randint(1, 28))
        name, _ = person(rng)
        data["NHAN_VIEN"].append((code, name, f"0001{i+1:06d}", role, join, None))
        if role != SALES:
            data["TAI_KHOAN"].append(account(code, role, nv=code))

        # Phối hợp với các nhóm lịch PT. NV0001 đổi CN01 -> CN02 giữa tháng 6/2026.
        pattern = (3, 1, 5, 3)[group % 4] if group < 32 else 3
        if group in (17, 18):  # chia đều 6 khoảng của hai nhóm sát nhau, gồm nhóm quản lý
            pattern = 3
        yrs = {1: [], 3: [2022, 2025], 5: [2021, 2022, 2024, 2025]}[pattern]
        # HLV ngoài nhóm VĐ5 chỉ chuyển vào ngày đầu tháng.
        day = 1 if role == COACH and not legacy else 15
        changes = [stamp(y, (group * 5 + j * 3) % 12 + 1, day) for j, y in enumerate(yrs)]
        if group == 0:
            changes = [stamp(2022, 9, day), stamp(2026, 6, 15)]
        if not legacy and code in DEMO_COACHES:
            changes[-1] = stamp(2026, 6, 15)
        for j, (start, end) in enumerate(intervals([join] + changes)):
            cn = branch(i - 1 + j) if group == 0 else branch(i + j)
            jobs.append((f"CT{len(jobs)+1:05d}", code, cn, role, start, end,
                         "Tiếp nhận" if j == 0 else "Điều chuyển chi nhánh"))
        raises = [stamp(2022, 1 + i % 11), stamp(2025, 1 + (i * 7) % 12)]
        if i == 0:
            raises = [stamp(2023), stamp(2026, 6, 20)]
        if not legacy and code in DEMO_COACHES:
            raises[-1] = stamp(2026, 6, 20)
        base = {COACH: 11, MANAGER: 24, DESK: 8, SALES: 9}[role] * 1_000_000 + rng.randrange(10) * 100_000
        for j, (start, end) in enumerate(intervals([join] + raises)):
            rate = 80_000 + (i % 6) * 5000 + j * 10_000 if role == COACH else 0
            pay.append((f"LG{len(pay)+1:05d}", code, start, end, base + j * 1_000_000, rate))
    # Giám đốc là vai trò ứng dụng, không thêm chức vụ thứ 5 vào lược đồ của nhóm.
    data["TAI_KHOAN"].append(account("GD0001", "Giám đốc", nv="NV0217"))


def generate(seed=SEED, demo=None):
    data = {table: [] for table in SCHEMA}
    data["HANG_HOI_VIEN"] = [("SILVER","Silver",0), ("GOLD","Gold",10_000_000),
                             ("PLATINUM","Platinum",30_000_000)]
    locations(data)
    employees(data, Random(seed))
    rng = Random(seed + 1)
    for i in range(1, MEMBERS + 1):
        code = f"HV{i:06d}"
        name, gender = person(rng)
        start, end = (date(2020, 1, 1), date(2024, 12, 31)) if i <= 65_000 else (date(2025, 1, 1), AS_OF)
        registered = start + timedelta(days=rng.randint(0, (end-start).days))
        born = date(registered.year - rng.randint(18, 65), rng.randint(1, 12), rng.randint(1, 28))
        state = "Hoạt động" if i <= 76_000 else "Tạm khóa" if i <= 78_400 else "Ngừng hoạt động"
        # Dải số mô phỏng. Giữ kiểu chuỗi để không mất số 0 đầu tiên của SĐT.
        data["HOI_VIEN"].append((code, name, f"0000{i:06d}", f"{code.lower()}@example.invalid",
            f"999{i:09d}", gender, born.isoformat(), registered.isoformat(), state, 0, "SILVER"))
        data["TAI_KHOAN"].append(account(code, "Hội viên", hv=code))
    hashes = demo_hashes(new_demo() if demo is None else demo)
    accounts = data["TAI_KHOAN"]
    for idx, (key, username, _, role, hv, nv, _) in enumerate(accounts):
        if username in hashes:
            accounts[idx] = (key, username, hashes[username], role, hv, nv, "Hoạt động")
    return data


def previous_rows(data, seed):
    """Chỉ giữ ảnh trước cập nhật của những dòng thay đổi từ bộ nạp cũ."""
    old = {table: [] for table in SCHEMA}
    locations(old)
    old["CHI_NHANH"] = [row[:6] + (350 + 30 * (i % 6),) + row[7:]
                        for i, row in enumerate(old["CHI_NHANH"])]
    employees(old, Random(seed), legacy=True)
    old["TAI_KHOAN"].append(account("HV000001", "Hội viên", hv="HV000001"))
    changes = {}
    for table in ("CHI_NHANH", "NHAN_VIEN", "LICH_SU_CONG_TAC", "LICH_SU_LUONG", "TAI_KHOAN"):
        current = {r[0]: r for r in data[table]}
        changes[table] = [row for row in old[table] if current[row[0]] != row]
    return changes


def transfer_cases(data):
    """Suy ra ca thử từ giao điểm các khoảng thực tế, không tự điền đơn giá."""
    jobs, pay = defaultdict(list), defaultdict(list)
    for row in data["LICH_SU_CONG_TAC"]:
        if row[3] == COACH:
            jobs[row[1]].append(row)
    for row in data["LICH_SU_LUONG"]:
        pay[row[1]].append(row)
    cases = []
    for emp, history in sorted(jobs.items()):
        history.sort(key=lambda row: row[4])
        for before, after in zip(history, history[1:]):
            at = after[4]
            if at[8:10] == "01":
                continue
            require(before[5] == at == stamp(2026, 6, 15) and before[2] != after[2],
                    "Sai điều chuyển VĐ5 " + emp)
            rate = next((r for r in pay[emp] if r[2] < at and r[3] == stamp(2026, 6, 20)), None)
            new_rate = next((r for r in pay[emp] if r[2] == stamp(2026, 6, 20)), None)
            require(rate and new_rate and 0 < rate[5] < new_rate[5] and after[5] is None,
                    "Sai đổi đơn giá VĐ5 " + emp)
            cases.append((emp, before[2], after[2], before[0], after[0], at,
                          new_rate[2], rate[5], new_rate[5]))
    require(len(cases) == 40 and {r[0] for r in cases} == DEMO_COACHES,
            "Cần đúng 40 HLV chuyển chi nhánh và đổi đơn giá trong tháng")
    return cases


def require(ok, message):
    if not ok:
        raise ValueError(message)


def check_spans(rows, label, continuous=False, bounds=None):
    rows = sorted(rows, key=lambda r: r[0])
    require(bool(rows), "Thiếu khoảng " + label)
    if bounds:
        require((rows[0][0], rows[-1][1]) == bounds, "Sai biên " + label)
    for idx, (start, end) in enumerate(rows):
        require(end is None or start < end, "Khoảng rỗng hoặc đảo " + label)
        if idx:
            prior = rows[idx-1][1]
            require(prior is not None and prior <= start, "Chồng lấn " + label)
            require(not continuous or prior == start, "Khoảng hở " + label)


def validate(data):
    for table, fields in COLUMNS.items():
        rows = data[table]
        require(len(rows) == SIZES[table], f"{table} có {len(rows)} dòng, cần {SIZES[table]}")
        require(len({r[0] for r in rows}) == len(rows), "Trùng PK " + table)
        require(all(len(r) == len(fields) for r in rows), "Sai số cột " + table)
    require(data["HANG_HOI_VIEN"] == [("SILVER","Silver",0), ("GOLD","Gold",10_000_000),
                                     ("PLATINUM","Platinum",30_000_000)], "Sai ngưỡng hạng")
    hv = data["HOI_VIEN"]
    for column in ("SDT", "CCCD", "Email"):
        pos = list(COLUMNS["HOI_VIEN"]).index(column)
        require(all(r[pos] and r[pos].strip() for r in hv)
                and len({r[pos].strip().casefold() for r in hv}) == MEMBERS, "Trùng hoặc thiếu " + column)
    require(all(r[6] < r[7] <= AS_OF.isoformat() and r[9:] == (0, "SILVER") for r in hv), "Sai hồ sơ hội viên")
    branches = {r[0] for r in data["CHI_NHANH"]}
    require(all(r[4] < r[5] and 150 <= r[6] <= 300 for r in data["CHI_NHANH"]),
            "Sai giờ hoặc sức chứa chi nhánh")
    types = {r[0] for r in data["LOAI_DICH_VU"]}
    staff = {r[0]: r for r in data["NHAN_VIEN"]}
    require(Counter(r[3] for r in staff.values()) == {COACH: 220, MANAGER: 12, DESK: 96, SALES: 72},
            "Sai cơ cấu nhân viên")
    service, jobs, pay, managers = [defaultdict(list) for _ in range(4)]
    for _, cn, kind, a, b in data["DICH_VU_CHI_NHANH"]:
        require(cn in branches and kind in types, "Sai FK dịch vụ")
        service[cn, kind].append((a,b))
    for _, emp, cn, role, a, b, _ in data["LICH_SU_CONG_TAC"]:
        require(cn in branches and emp in staff and role == staff[emp][3], "Sai FK hoặc chức vụ " + emp)
        jobs[emp].append((a,b))
        if role == MANAGER:
            managers[cn].append((a,b))
    for _, emp, a, b, base, rate in data["LICH_SU_LUONG"]:
        require(emp in staff and base >= 0 and rate >= 0, "Sai lương " + emp)
        require((rate > 0) == (staff[emp][3] == COACH), "Sai đơn giá HLV " + emp)
        pay[emp].append((a,b))
    for k, spans in service.items():
        check_spans(spans, str(k))
    for cn in branches:
        check_spans(managers[cn], "quản lý " + cn, True)
        require(any(b is None for a,b in service[cn,"DV04"]), "Thiếu PT " + cn)
    for emp, row in staff.items():
        check_spans(jobs[emp], "công tác " + emp, True, row[4:])
        check_spans(pay[emp], "lương " + emp, True, row[4:])
    cases = transfer_cases(data)
    ids = {r[0] for r in hv}
    accounts = data["TAI_KHOAN"]
    require(len({r[1].casefold() for r in accounts}) == len(accounts), "Trùng tên đăng nhập")
    require({r[1]: (r[3], r[4] or r[5]) for r in accounts if r[6] == "Hoạt động"} == USERS,
            "Cần đúng 5 tài khoản demo")
    for _, username, marker, role, member, emp, state in accounts:
        valid = (member in ids and emp is None) if role == "Hội viên" else (
            emp in staff and member is None and role in (staff[emp][3], "Giám đốc"))
        enabled = (state == "Hoạt động" and marker.startswith("pbkdf2_sha256$600000$")
                   and len(marker) <= 255)
        locked = state == "Đã khóa" and marker == DISABLED
        require(valid and role in ("Hội viên", COACH, DESK, MANAGER, "Giám đốc")
                and (enabled if username in USERS else locked), "Tài khoản sai " + username)
    require(Counter(r[4] for r in accounts if r[4]) == Counter(ids), "Thiếu hoặc trùng tài khoản hội viên")
    return {"as_of": AS_OF.isoformat(), "rows": {t: len(r) for t,r in data.items()},
            "members_by_status": dict(Counter(r[8] for r in hv)),
            "employees_by_role": dict(Counter(r[3] for r in staff.values())),
            "midmonth_coaches_with_new_rate": len(cases),
            "capacity_range": [min(CAPACITIES), max(CAPACITIES)],
            "active_demo_accounts": len(USERS),
            "transfers": sum(len(v)-1 for v in jobs.values()),
            "employees_transferred": sum(len(v)>1 for v in jobs.values()),
            "salary_changes": sum(len(v)-1 for v in pay.values()),
            "accounts_by_role": dict(Counter(r[3] for r in accounts))}
