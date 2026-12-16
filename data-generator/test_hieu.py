"""Chạy bằng python -m unittest -v test_hieu trong data-generator."""
import gzip
import json
import re
import unittest

from generate_hieu import TARGETS, checks, stage, upsert
from hieu_data import COLUMNS, SIZES, check_spans, generate, validate


class SeedTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = generate()

    def test_full_size(self):
        report = validate(self.data)
        self.assertEqual(report["rows"], SIZES)
        self.assertEqual(report["employees_by_role"]["HLV"], 216)
        self.assertEqual(report["transfers"], 800)
        self.assertEqual(report["salary_changes"], 800)

    def test_same_seed(self):
        self.assertEqual(generate(), self.data)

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
