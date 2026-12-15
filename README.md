# SkyPoints — Data Engineer Technical Assessment

A data engineering reference implementation using **Python and Google BigQuery SQL** for airline loyalty member data processing and redemption transaction handling.

The solution demonstrates data standardization, validation, transformation, current-state processing, JSON flattening and data quality checks. Snowflake is not required for this implementation; BigQuery is used in line with the GCP-based solution approach.

## Project Scope

- Standardize India, USA and Australia member workbooks into a common staging structure.
- Define raw, staging and target tables in BigQuery to support source data retention and traceability.
- Parse source dates safely and identify records with invalid mandatory dates.
- Calculate member age and stale-member status using a configurable business date.
- Demonstrate latest-record-wins processing and country-specific current-state tables.
- Flatten nested partner redemption JSON into transaction-level records.
- Implement data quality validation queries.
- Prepare Python unit tests for the local data preparation process.

## Findings from the Supplied Sample Workbooks

| Source | Rows | Findings |
|---|---:|---|
| IND | 3 | 7 columns; includes `Individual or Corporate`; date cells are Excel dates |
| USA | 3 | 5 columns; dates are numeric MMDDYYYY values without leading zero padding |
| AUS | 3 | 6 columns; Mike has no DOB; Jonnathan has invalid enrollment date `2021-13-13` |

All three files contain IDs `1`, `2` and `3`, but the member names differ.

This creates an identity issue. The latest-record-wins approach for country movement assumes that `member_id` is globally unique and stable across countries. The supplied sample does not establish this.

The Python and SQL validations identify member IDs appearing in multiple countries within the same batch. These collisions require investigation and should not automatically be treated as country movements.

Historical country changes across different batches can be handled using the latest-record-wins approach, provided the member ID is a reliable global business key.

## Canonical Staging Structure

The standardized member structure includes:

- `member_id`
- `member_name`
- `agent_name`
- `enrollment_date`
- `flight_date`
- `tier_code`
- `dob`
- `member_type`
- `state`
- `country`
- `postal_code`
- `is_active`
- `age`
- `stale_member`
- `source_file`
- `source_row_number`
- `batch_id`
- `source_updated_at`
- `ingestion_timestamp`
- `record_hash`

Missing optional source fields are represented as NULL. Country is derived from the corresponding source workbook because the supplied workbooks do not consistently contain a country column.

No missing source values are fabricated.

## Date and Business Rule Assumptions

1. USA numeric dates are interpreted as `MMDDYYYY`, based on the supplied sample values. For example, `6152022` is interpreted as `2022-06-15`. This assumption should be confirmed with the source owner.
2. India and Australia date values are read from Excel date cells or parsed from date strings.
3. Member age is calculated in completed years using the configured as-of date.
4. A member is considered stale when the last flight date is more than 90 days before the as-of date. A missing flight date results in NULL.
5. The supplied workbooks do not contain a source update timestamp. The implementation uses ingestion timestamp as a fallback for record ordering. A source-provided update timestamp would be preferable in production.
6. Member ID is assumed to be a globally stable business key for cross-country movement. If IDs are country-specific, the source system must provide a global member identifier.

## Local Setup and Execution

### Requirements

- Python 3.10 or later
- Packages listed in `requirements.txt`

### Install dependencies

```bash
python -m pip install -r requirements.txt
```

### Run the Python data preparation script

Run the following command from the project root:

```bash
python python/prepare_sample_data.py --ind input/IND.xlsx --usa input/USA.xlsx --aus input/AUS.xlsx --output-dir output --as-of-date 2026-12-14 --batch-id SAMPLE_SNAPSHOT
```

### Run unit tests

```bash
python -m pytest -q
```

The Python script generates the following files in the `output` directory:

| Output file | Purpose |
|---|---|
| `member_staging.csv` | Standardized records that pass mandatory field and date checks |
| `rejected_records.csv` | Records that fail mandatory validation |
| `data_quality_issues.csv` | Validation issues, including cross-country ID collisions |

The supplied sample data produces 8 accepted member records and 4 data quality issues.

The local Python implementation prepares the standardized CSV files and does not directly connect to GCP or incur cloud costs.

## BigQuery Implementation

The SQL scripts define the table structures, member transformations, redemption processing and data quality checks.

Run the scripts in the following order after creating the `skypoints` dataset:

1. `sql/create_tables.sql` — creates raw, staging, country-specific and redemption tables.
2. Load the standardized member data into `skypoints.stg_member` and source payloads into the appropriate raw tables.
3. `sql/member_transformations.sql` — calculates derived fields, identifies the latest member records and updates country-specific current-state tables.
4. Load redemption JSON payloads into `skypoints.raw_redemption`.
5. `sql/redemption_json.sql` — flattens redemption JSON, merges transactions and joins member profile details.
6. `sql/data_quality.sql` — runs data quality checks and identifies records requiring investigation.

The SQL scripts are prepared as a BigQuery implementation. They have not been executed against a live GCP project as part of the local Python test run.

## Suggested Live Demonstration

1. Show the three source workbooks and explain the differences in their structures.
2. Demonstrate the USA date parsing and the need to handle missing leading zeros.
3. Show how the invalid Australian enrollment date is identified and rejected.
4. Explain the age and stale-member calculations using a fixed as-of date.
5. Demonstrate `ROW_NUMBER()` to identify the latest member record and explain the global member ID requirement.
6. Explain how `UNNEST(JSON_QUERY_ARRAY(...))` converts nested redemption arrays into transaction-level records.
7. Demonstrate the validation queries and explain how data quality issues are identified.

## Engineering Considerations

- Retain original source records and metadata in the raw layer for traceability.
- Maintain batch-level audit counts for source, accepted, rejected and loaded records.
- Use stable batch identifiers and transaction keys to support idempotent processing.
- For larger data volumes, use GCS for source landing and BigQuery batch loads rather than row-by-row Python processing.
- Use partitioning and clustering where appropriate to improve query performance and manage processing costs.
- Prefer incremental `MERGE` operations over unnecessary full-table reloads.
- The country-specific tables represent the latest current-state member records. A separate history table or SCD Type 2 model can be introduced when historical tracking is required.

## Project Structure

```text
global-airline-data-pipeline/
│
├── input/
│   ├── IND.xlsx
│   ├── USA.xlsx
│   └── AUS.xlsx
│
├── python/
│   └── prepare_sample_data.py
│
├── sql/
│   ├── create_tables.sql
│   ├── member_transformations.sql
│   ├── redemption_json.sql
│   └── data_quality.sql
│
├── tests/
│   └── test_prepare_sample_data.py
│
├── docs/
│   ├── architecture.md
│   ├── commit_plan.md
│   └── test_results.txt
│
├── output/
│   ├── member_staging.csv
│   ├── rejected_records.csv
│   └── data_quality_issues.csv
│
├── .gitignore
├── README.md
└── requirements.txt
```
