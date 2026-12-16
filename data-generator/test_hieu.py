"""Chạy bằng python -m unittest -v test_hieu trong data-generator."""
import csv
import gzip
from pathlib import Path
import tempfile
import json
import re
import unittest

from demo_accounts import USERS, LOCAL_FILE, load_demo, new_demo, verify_demo
from handoff_files import export_handoff
from seed_member_hr import TARGETS, UPDATES, checks, stage, upsert, upgrade
from hieu_data import (COLUMNS, SEED, SIZES, check_spans, generate, previous_rows,
                       transfer_cases, validate)


class SeedTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.demo = new_demo()
        cls.data = generate(demo=cls.demo)

    def test_full_size(self):
        report = validate(self.data)
        self.assertEqual(report["rows"], SIZES)
        self.assertEqual(report["employees_by_role"]["HLV"], 220)
        self.assertEqual(report["transfers"], 800)
        self.assertEqual(report["salary_changes"], 800)

    def test_same_seed(self):
        self.assertEqual(generate(demo=self.demo), self.data)

    def test_realistic_branches(self):
        rows = self.data["CHI_NHANH"]
        self.assertTrue(all(r[4] < r[5] and 150 <= r[6] <= 300 for r in rows))
        for city in ("TP.HCM", "Hà Nội", "Đà Nẵng"):
            self.assertTrue(any(city in r[2] for r in rows))
        bad = [rows[0][:6] + (301, rows[0][7])] + rows[1:]
        with self.assertRaisesRegex(ValueError, "sức chứa"):
            validate(dict(self.data, CHI_NHANH=bad))

    def test_all_midmonth_cases(self):
        cases = transfer_cases(self.data)
        self.assertEqual(len(cases), 40)
        self.assertEqual(len({case[0] for case in cases}), 40)
        jobs, pay = self.data["LICH_SU_CONG_TAC"], self.data["LICH_SU_LUONG"]
        for emp, a, b, ca, cb, moved, raised, old, new in cases:
            self.assertNotEqual(a, b)
            self.assertEqual((moved, raised), ("2026-06-15T00:00:00", "2026-06-20T00:00:00"))
            self.assertEqual(new-old, 10_000)
            for at, work, cn, rate in [("2026-06-14T23:59:59", ca, a, old), (moved, cb, b, old),
                                      ("2026-06-19T23:59:59", cb, b, old), (raised, cb, b, new)]:
                self.assertEqual([(r[0], r[2]) for r in jobs if r[1] == emp
                                  and r[4] <= at and (not r[5] or at < r[5])], [(work, cn)])
                self.assertEqual([r[5] for r in pay if r[1] == emp
                                  and r[2] <= at and (not r[3] or at < r[3])], [rate])

    def test_demo_accounts(self):
        active = {r[1]: r for r in self.data["TAI_KHOAN"] if r[6] == "Hoạt động"}
        self.assertEqual(set(active), set(USERS))
        self.assertEqual(len({r[3] for r in active.values()}), 5)
        for user, row in active.items():
            password = self.demo[user]["MatKhau"]
            self.assertNotIn(password, row[2])
            self.assertTrue(verify_demo(password, row[2]))
            self.assertFalse(verify_demo(password + "!", row[2]))
        self.assertFalse(verify_demo("example", "!SEED_DISABLED!"))

    def test_demo_reuse(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            self.assertEqual(load_demo(folder), load_demo(folder))
            (folder / LOCAL_FILE).unlink()
            (folder / "summary.json").write_text('{"active_demo_accounts": 5}')
            with self.assertRaisesRegex(ValueError, "Thiếu"):
                load_demo(folder)

    def test_handoff(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            export_handoff(self.data, folder)
            def read(name):
                with (folder / (name + ".csv")).open(encoding="utf-8-sig", newline="") as f:
                    reader = csv.DictReader(f)
                    self.assertFalse(set(reader.fieldnames) & {"MatKhau", "MatKhauHash", "CCCD", "SDT", "Email"})
                    return list(reader)
            for name, key, table in (("member_ids", "MaHV", "HOI_VIEN"), ("branch_ids", "MaCN", "CHI_NHANH"),
                                     ("employee_ids", "MaNV", "NHAN_VIEN"),
                                     ("branch_services", "MaCungCap", "DICH_VU_CHI_NHANH"),
                                     ("employee_work_history", "MaCongTac", "LICH_SU_CONG_TAC")):
                self.assertEqual([r[key] for r in read(name)], [r[0] for r in self.data[table]])
            coaches = {r[0] for r in self.data["NHAN_VIEN"] if r[3] == "HLV"}
            work = read("pt_work_history")
            pay = read("pt_salary_history")
            self.assertEqual({r["MaNV"] for r in work}, coaches)
            self.assertEqual({r["MaNV"] for r in pay}, coaches)
            self.assertEqual([(r["MaNV"],r["MaCN"],r["MaCongTac"],r["TuLuc"],r["DenLuc"]) for r in work],
                             [(r[1],r[2],r[0],r[4],r[5] or "") for r in self.data["LICH_SU_CONG_TAC"]
                              if r[1] in coaches])
            self.assertEqual([(r["MaNV"],r["MaLuong"],r["TuLuc"],r["DenLuc"],int(r["DonGiaHoaHongPT"])) for r in pay],
                             [(r[1],r[0],r[2],r[3] or "",r[5]) for r in self.data["LICH_SU_LUONG"]
                              if r[1] in coaches])
            self.assertEqual([list(r.values()) for r in read("pt_transfer_demo")],
                             [[str(v) for v in row] for row in transfer_cases(self.data)])

    def test_upgrade_scope(self):
        old = previous_rows(self.data, SEED)
        self.assertEqual({t: len(v) for t,v in old.items()}, {"CHI_NHANH":12, "NHAN_VIEN":4,
                         "LICH_SU_CONG_TAC":600, "LICH_SU_LUONG":82, "TAI_KHOAN":5})
        for table, rows in old.items():
            current = {r[0]:r for r in self.data[table]}
            sql = upgrade(TARGETS["demo"][1], table)
            self.assertIn("INTERSECT SELECT", sql)
            self.assertNotRegex(sql, r"\b(DELETE|TRUNCATE|DROP)\b")
            for row in rows:
                changed = {k for k,a,b in zip(COLUMNS[table], row, current[row[0]]) if a != b}
                self.assertTrue(changed and changed <= set(UPDATES[table]))

    def test_reject_duplicate_email_and_phone(self):
        for index, name in [(2,"SDT"), (3,"Email")]:
            hv = self.data["HOI_VIEN"].copy()
            hv[1] = hv[1][:index] + (hv[0][index].upper(),) + hv[1][index+1:]
            with self.assertRaisesRegex(ValueError, name):
                validate(dict(self.data, HOI_VIEN=hv))

    def test_half_open(self):
        check_spans([(1,3), (3,None)], "đúng", True, (1,None))
        for invalid in ([(1,1)], [(1,4),(3,None)], [(1,None),(3,4)], [(1,2),(3,4)]):
            with self.assertRaises(ValueError):
                check_spans(invalid, "sai", True)

    def test_reject_duplicate_cccd(self):
        hv = self.data["HOI_VIEN"].copy()
        hv[1] = hv[1][:4] + (hv[0][4],) + hv[1][5:]
        with self.assertRaisesRegex(ValueError, "CCCD"):
            validate(dict(self.data, HOI_VIEN=hv))

    def test_reject_unknown_branch(self):
        jobs = self.data["LICH_SU_CONG_TAC"].copy()
        jobs[1] = jobs[1][:2] + ("CN99",) + jobs[1][3:]
        with self.assertRaisesRegex(ValueError, "FK"):
            validate(dict(self.data, LICH_SU_CONG_TAC=jobs))

    def test_commission_at_boundary(self):
        for date, branch, rate in (("2026-06-14","CN01",90000), ("2026-06-15","CN02",90000),
                                   ("2026-06-20","CN02",100000)):
            at = date + "T00:00:00"
            jobs = [r[2] for r in self.data["LICH_SU_CONG_TAC"] if r[1]=="NV0001"
                    and r[4] <= at and (not r[5] or at < r[5])]
            rates = [r[5] for r in self.data["LICH_SU_LUONG"] if r[1]=="NV0001"
                     and r[2] <= at and (not r[3] or at < r[3])]
            self.assertEqual((jobs,rates), ([branch],[rate]))

    def test_sql_payload(self):
        for table in COLUMNS:
            rows = self.data[table]
            sql = stage(table, rows)
            offset = 0
            for block in re.findall(r"\(0x([0-9A-F]+)\)", sql):
                decoded = json.loads(gzip.decompress(bytes.fromhex(block)).decode("utf-16le"))
                self.assertEqual(list(map(tuple, decoded)), rows[offset:offset+len(decoded)])
                offset += len(decoded)
            self.assertEqual(offset, len(rows))

    def test_only_insert_missing(self):
        for target, names in TARGETS.items():
            sql = checks(target)
            for db in names:
                self.assertIn(f"[{db}].dbo.", sql)
                for table in COLUMNS:
                    stmt = upsert(db, table)
                    self.assertIn("WHERE NOT EXISTS", stmt)
                    self.assertIn("EXCEPT SELECT", stmt)
                    self.assertNotRegex(stmt, r"\b(UPDATE|DELETE|TRUNCATE|DROP)\b")


if __name__ == "__main__":
    unittest.main()
