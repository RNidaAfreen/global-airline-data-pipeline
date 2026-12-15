# SkyPoints — Data Engineer Technical Assessment

Reference implementation using **BigQuery SQL + Python**. Snowflake is not required by the assessment; it is mentioned only as an example. This implementation uses technologies aligned with the candidate's existing GCP/BigQuery experience.

## Scope

- Standardize the India, USA and Australia member workbooks into a common staging layout.
- Preserve source values and file lineage in the raw layer.
- Parse dates safely; quarantine malformed mandatory dates.
- Derive `age` and `stale_member` using a configurable as-of date.
- Demonstrate country-specific current-state tables and latest-record-wins processing.
- Flatten nested partner redemption JSON into transaction-level rows.
- Include data-quality queries and Python unit tests.

## Important findings from the supplied sample workbooks

| Source | Rows | Findings |
|---|---:|---|
| IND | 3 | 7 columns; includes `Individual or Corporate`; date cells are Excel dates |
| USA | 3 | 5 columns; dates are numeric MMDDYYYY values without leading zero padding |
| AUS | 3 | 6 columns; Mike has no DOB; Jonnathan has invalid enrollment date `2021-13-13` |

All three files contain IDs `1`, `2`, and `3`, but the names differ. This is a material identity issue: the assessment requires latest-record-wins when a member changes country, which is only safe if `member_id` is globally unique and stable across countries. The sample does not establish that. The Python and SQL checks flag an ID appearing in more than one country within the same batch/snapshot. Historical country changes across different batches are expected and are handled by latest-record-wins.

## Canonical staging columns

`member_id STRING`, `member_name STRING`, `enrollment_date DATE`, `flight_date DATE`, `tier_code STRING`, `dob DATE`, `member_type STRING`, `state STRING`, `country STRING`, `postal_code STRING`, `is_active STRING`, `age INT64`, `stale_member BOOL`, plus `source_file`, `batch_id`, `source_updated_at`, and `ingestion_timestamp`.

Missing optional fields are NULL. Country is derived from the supplied country-specific file because these workbooks do not consistently contain a country column. No values are fabricated.

## Date and business-rule assumptions

1. USA numeric dates are interpreted as `MMDDYYYY` (e.g. `6152022` => 2022-06-15), based on the values in the workbook. Confirm this with the source owner.
2. India and Australia date cells are read as Excel dates; ISO date strings are parsed as ISO.
3. `age` is calculated as completed years as of `@as_of_date`, not simply year subtraction.
4. `stale_member` is TRUE when `DATE_DIFF(@as_of_date, flight_date, DAY) > 90`; NULL flight date yields NULL.
5. The supplied files have no source update timestamp. The example uses ingestion timestamp as a tie-breaker, but a true source `last_updated_at` / effective timestamp is preferred.
6. Member ID should be a globally stable business key for cross-country movement. If IDs are country-local, the source must provide a global member key; `(country, member_id)` cannot identify a move between countries.

## Run locally

Requires Python 3.10+ and packages listed in `requirements.txt`.

```bash
python -m pip install -r requirements.txt
python python/prepare_sample_data.py \
  --ind "IND.xlsx" --usa "USA.xlsx" --aus "AUS.xlsx" \
  --output-dir output --as-of-date 2026-12-14 --batch-id SAMPLE_SNAPSHOT

python -m unittest discover -s tests -v
```

The script writes:
- `member_staging.csv` — standardized records that pass mandatory-field/date parsing.
- `rejected_records.csv` — rows that fail mandatory checks (for example, Jonnathan's invalid Australian enrollment date).
- `data_quality_issues.csv` — row-level validation issues plus same-snapshot cross-country ID collisions.

The script does not connect to GCP or incur cloud costs. Load the generated CSV to BigQuery using the UI, `bq load`, or a GCS + `LOAD DATA` workflow.

## BigQuery setup

1. Create a GCP project and dataset named `skypoints` (or replace the dataset name in SQL).
2. Run `sql/01_create_tables.sql`.
3. Load standardized records into `skypoints.stg_member` after landing raw source data.
4. Run `sql/02_member_transformations.sql`.
5. Run `sql/03_redemption_json.sql` after loading raw JSON payloads to `skypoints.raw_redemption`.
6. Run `sql/04_data_quality.sql` and review every returned issue.

## Suggested live demonstration

1. Show source workbook profiling and the standardized output.
2. Explain why the USA date values need zero-padding before `MMDDYYYY` parsing.
3. Show the invalid Australian enrollment date being flagged without crashing the batch.
4. Show the age/stale calculations with a fixed as-of date.
5. Show `ROW_NUMBER()` selecting the latest member record and explain the global-ID requirement.
6. Show `UNNEST(JSON_QUERY_ARRAY(...))` flattening redemption arrays.
7. Run the validation queries and explain how failures are handled.

## Engineering notes

- Raw data should be immutable and retain original payload, source filename, batch ID and ingestion timestamp.
- Use batch-level audit counts: source rows, accepted rows, rejected rows and loaded rows.
- Make loads idempotent using stable batch IDs and transaction IDs.
- For large volumes, use GCS landing, BigQuery batch loads, partitioning on ingestion/business date where appropriate, clustering on member/transaction keys, and incremental `MERGE`; avoid row-by-row Python processing.
- The country tables represent current-state snapshots. If full history is required, use a separate history table or SCD Type 2 model.
