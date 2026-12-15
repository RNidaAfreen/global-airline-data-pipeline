# Architecture and design decisions

## Logical flow

Source workbooks / member flat files and partner JSON
→ immutable raw landing with batch/file lineage
→ standardized typed staging
→ data-quality checks and quarantine
→ latest member snapshot
→ country-specific current-state tables

Partner JSON
→ raw JSON (BigQuery JSON type)
→ `UNNEST(JSON_QUERY_ARRAY(...))`
→ transaction fact table
→ `LEFT JOIN` to current member snapshot on stable `member_id`

## Why BigQuery

The assessment gives Snowflake only as an example. BigQuery is selected because the implementation can be demonstrated using the candidate's existing GCP and SQL experience. The core design (raw/staging/curated, window functions, MERGE, JSON flattening) is portable to other cloud warehouses.

## Identity and country movement

A stable global member identifier is mandatory for latest-record-wins across countries. The supplied sample has IDs 1, 2, and 3 in every country file, with different member names. These are flagged as same-snapshot cross-country collisions. Historical appearances in different countries across different batches can represent a legitimate move and are resolved by the latest source update timestamp. The source must confirm that member_id is a globally stable key.

## Reprocessing and scale

- Immutable raw layer with `batch_id`, filename and ingestion timestamp.
- Deterministic parsing and transformations.
- Idempotent `MERGE` by stable business key / transaction ID.
- Partition by ingestion date or transaction date, and cluster by member ID / country where access patterns justify it.
- Bulk file loads and set-based SQL; no per-row Python inserts.
- Reconcile source, accepted, rejected and target counts per batch.
- For billions of daily rows, design file sizing, load parallelism, warehouse capacity, retention and cost controls with measured workload tests.
