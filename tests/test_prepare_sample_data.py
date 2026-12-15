import sys
import unittest
from datetime import date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "python"))
from prepare_sample_data import parse_date, completed_age


class TestDateAndDerivedLogic(unittest.TestCase):
    def test_usa_date_with_missing_leading_zero(self):
        self.assertEqual(parse_date(6152022, usa_numeric=True), date(2022, 6, 15))

    def test_usa_date_january(self):
        self.assertEqual(parse_date(1052022, usa_numeric=True), date(2022, 1, 5))

    def test_invalid_date_is_null(self):
        self.assertIsNone(parse_date("2021-13-13"))

    def test_completed_age_before_birthday(self):
        self.assertEqual(completed_age(date(2000, 12, 20), date(2026, 12, 14)), 25)

    def test_completed_age_after_birthday(self):
        self.assertEqual(completed_age(date(2000, 1, 1), date(2026, 12, 14)), 26)

    def test_missing_dob(self):
        self.assertIsNone(completed_age(None, date(2026, 12, 14)))


if __name__ == "__main__":
    unittest.main()
