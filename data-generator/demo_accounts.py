"""Năm tài khoản giả cho Web App. File demo cục bộ nằm ngoài Git và gói bàn giao ID."""
import base64
import hashlib
import hmac
import json
from pathlib import Path
import secrets

USERS = {
    "hv000001": ("Hội viên", "HV000001"),
    "nv0229": ("Lễ tân", "NV0229"),
    "nv0001": ("HLV", "NV0001"),
    "nv0218": ("Quản lý chi nhánh", "NV0218"),
    "gd0001": ("Giám đốc", "NV0217"),
}
LOCAL_FILE = "tai_khoan_demo.local.json"
ROUNDS = 600_000


def encode(password, salt):
    digest = hashlib.pbkdf2_hmac("sha256", password.encode(), salt.encode(), ROUNDS)
    return f"pbkdf2_sha256${ROUNDS}${salt}${base64.b64encode(digest).decode()}"


def verify_demo(password, encoded):
    """Hàm mẫu cho backend. Chỉ gọi sau khi kiểm tra trạng thái tài khoản."""
    parts = encoded.split("$")
    return (len(parts) == 4 and parts[:2] == ["pbkdf2_sha256", str(ROUNDS)]
            and hmac.compare_digest(encode(password, parts[2]), encoded))


def new_demo():
    return {user: {"VaiTro": role, "Ma": owner, "MatKhau": secrets.token_urlsafe(15),
                   "Salt": secrets.token_hex(16)} for user, (role, owner) in USERS.items()}


def load_demo(folder):
    # Mỗi bộ SQL có file riêng để chạy lại không đổi tài khoản ngoài ý muốn.
    file = Path(folder) / LOCAL_FILE
    if not file.exists():
        if (file.parent / "summary.json").is_file():
            old = json.loads((file.parent / "summary.json").read_text(encoding="utf-8"))
            if old.get("active_demo_accounts"):
                raise ValueError(f"Thiếu {file}. Khôi phục file cùng bộ SQL hoặc dùng --output mới.")
        with file.open("x", encoding="utf-8") as out:
            file.chmod(0o600)
            json.dump(new_demo(), out, ensure_ascii=False, indent=2)
            out.write("\n")
    return json.loads(file.read_text(encoding="utf-8"))


def demo_hashes(demo):
    if set(demo) != set(USERS):
        raise ValueError("Cần đúng 5 tài khoản mẫu")
    result = {}
    for user, (role, owner) in USERS.items():
        record = demo[user]
        if ((record["VaiTro"], record["Ma"]) != (role, owner)
                or not record["MatKhau"] or not record["Salt"]):
            raise ValueError("Sai dữ liệu demo của " + user)
        result[user] = encode(record["MatKhau"], record["Salt"])
    return result
