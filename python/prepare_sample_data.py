
"""Prepare a standardized member dataset from the three country workbooks.

USA date values are interpreted as MMDDYYYY based on the supplied samples.
India and Australia dates are read from Excel date cells or date strings.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from datetime import date, datetime
from pathlib import Path
from typing import Any

import pandas as pd


def _clean(value: Any) -> str | None:
    if pd.isna(value):
        return None
    text = str(value).strip()
    return text if text else None


def parse_date(value: Any, usa_numeric: bool = False) -> date | None:
    """Convert supported date values into Python dates."""
    if pd.isna(value):
        return None
    if isinstance(value, (pd.Timestamp, datetime)):
        return value.date()
    if isinstance(value, date):
        return value

    text = str(value).strip()
    if not text:
        return None

    if usa_numeric:
        digits = "".join(ch for ch in text.split(".")[0] if ch.isdigit())
        if len(digits) <= 8:
            digits = digits.zfill(8)
        parsed = pd.to_datetime(digits, format="%m%d%Y", errors="coerce")
    else:
        parsed = pd.to_datetime(text, errors="coerce")

    return None if pd.isna(parsed) else parsed.date()


def completed_age(dob: date | None, as_of_date: date) -> int | None:
    if dob is None:
        return None
    return as_of_date.year - dob.year - (
        (as_of_date.month, as_of_date.day) < (dob.month, dob.day)
    )


def normalize_workbook(path: str, country: str, as_of_date: date, batch_id: str, ingestion_timestamp: str):
    df = pd.read_excel(path, dtype=object)
    normalized = []
    issues = []
    source_file = Path(path).name

    for idx, row in df.iterrows():
        # Map each country's source columns to the standard member structure.
        if country == "IND":
            raw = {
                "member_id": row.get("ID"),
                "member_name": row.get("Name"),
                "agent_name": None,
                "dob": row.get("DOB"),
                "tier_code": row.get("TierCode"),
                "enrollment_date": row.get("EnrollmentDate"),
                "flight_date": row.get("Flight Date"),
                "member_type": row.get("Individual or Corporate"),
                "state": None, "postal_code": None, "is_active": None,
            }
        elif country == "USA":
            raw = {
                "member_id": row.get("ID"),
                "member_name": row.get("Name"),
                "agent_name": None,
                "dob": None,
                "tier_code": row.get("TierCode"),
                "enrollment_date": row.get("EnrollmentDate"),
                "flight_date": row.get("FlightDate"),
                "member_type": None,
                "state": None, "postal_code": None, "is_active": None,
            }
        elif country == "AUS":
            raw = {
                "member_id": row.get("Unique ID"),
                "member_name": row.get("Member Name"),
                "agent_name": None,
                "dob": row.get("Date of Birth"),
                "tier_code": row.get("Tier Type"),
                "enrollment_date": row.get("Date of Enrollment"),
                "flight_date": row.get("Date of Flight"),
                "member_type": None,
                "state": None, "postal_code": None, "is_active": None,
            }
        else:
            raise ValueError(f"Unsupported country: {country}")

        usa = country == "USA"
        member_id = _clean(raw["member_id"])
        member_name = _clean(raw["member_name"])
        enrollment_date = parse_date(raw["enrollment_date"], usa_numeric=usa)
        flight_date = parse_date(raw["flight_date"], usa_numeric=usa)
        dob = parse_date(raw["dob"], usa_numeric=False)

        row_issues = []
        if not member_id:
            row_issues.append("MISSING_MEMBER_ID")
        if not member_name:
            row_issues.append("MISSING_MEMBER_NAME")
        if enrollment_date is None:
            row_issues.append("MISSING_OR_INVALID_ENROLLMENT_DATE")

        for issue in row_issues:
            issues.append({
                "country": country, "source_file": source_file,
                "source_row_number": int(idx) + 2,
                "member_id": member_id, "issue_code": issue,
            })

        age = completed_age(dob, as_of_date)
        stale = None if flight_date is None else (as_of_date - flight_date).days > 90

        record = {
            "member_id": member_id,
            "member_name": member_name,
            "agent_name": _clean(raw["agent_name"]),
            "enrollment_date": enrollment_date.isoformat() if enrollment_date else None,
            "flight_date": flight_date.isoformat() if flight_date else None,
            "tier_code": _clean(raw["tier_code"]),
            "dob": dob.isoformat() if dob else None,
            "member_type": _clean(raw["member_type"]),
            "state": _clean(raw["state"]),
            "country": country,
            "postal_code": _clean(raw["postal_code"]),
            "is_active": _clean(raw["is_active"]),
            "age": age,
            "stale_member": stale,
            "source_file": source_file,
            "source_row_number": int(idx) + 2,
            "batch_id": batch_id,
            "source_updated_at": None,
            "ingestion_timestamp": ingestion_timestamp,
            "is_valid": not row_issues,
            "validation_errors": "|".join(row_issues) if row_issues else None,
        }
        record["record_hash"] = hashlib.sha256(
            json.dumps(record, sort_keys=True, default=str).encode("utf-8")
        ).hexdigest()
        normalized.append(record)

    return normalized, issues


def prepare(ind_path: str, usa_path: str, aus_path: str, output_dir: str,
            as_of_date: date, batch_id: str = "SAMPLE_SNAPSHOT"):
    all_rows, all_issues = [], []
    ingestion_timestamp = datetime.now().astimezone().isoformat()
    for path, country in ((ind_path, "IND"), (usa_path, "USA"), (aus_path, "AUS")):
        rows, issues = normalize_workbook(
            path, country, as_of_date, batch_id, ingestion_timestamp
        )
        all_rows.extend(rows)
        all_issues.extend(issues)

    # Flag IDs found in multiple countries within the same snapshot.
    # These require review and should not automatically be treated as member moves.
    id_countries: dict[tuple[str, str], set[str]] = {}
    for row in all_rows:
        if row["member_id"]:
            key = (row["batch_id"], row["member_id"])
            id_countries.setdefault(key, set()).add(row["country"])
    for (batch, member_id), countries in id_countries.items():
        if len(countries) > 1:
            all_issues.append({
                "country": "|".join(sorted(countries)),
                "source_file": "MULTIPLE",
                "source_row_number": None,
                "member_id": member_id,
                "issue_code": "MEMBER_ID_COLLISION_WITHIN_SNAPSHOT",
            })

    out = Path(output_dir)
    out.mkdir(parents=True, exist_ok=True)
    accepted_rows = [row for row in all_rows if row["is_valid"]]
    rejected_rows = [row for row in all_rows if not row["is_valid"]]
    pd.DataFrame(accepted_rows).drop(
        columns=["is_valid", "validation_errors"], errors="ignore"
    ).to_csv(out / "member_staging.csv", index=False)
    pd.DataFrame(rejected_rows).to_csv(out / "rejected_records.csv", index=False)
    pd.DataFrame(all_issues, columns=[
        "country", "source_file", "source_row_number", "member_id", "issue_code"
    ]).to_csv(out / "data_quality_issues.csv", index=False)
    return accepted_rows, all_issues


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--ind", required=True)
    parser.add_argument("--usa", required=True)
    parser.add_argument("--aus", required=True)
    parser.add_argument("--output-dir", default="output")
    parser.add_argument("--as-of-date", default=date.today().isoformat())
    parser.add_argument("--batch-id", default="SAMPLE_SNAPSHOT")
    args = parser.parse_args()
    as_of_date = date.fromisoformat(args.as_of_date)
    rows, issues = prepare(args.ind, args.usa, args.aus, args.output_dir, as_of_date, args.batch_id)
    print(f"Prepared {len(rows)} member rows; found {len(issues)} data-quality issues.")
    print(f"Output directory: {args.output_dir}")


if __name__ == "__main__":
    main()
