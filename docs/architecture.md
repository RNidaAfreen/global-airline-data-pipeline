# Architecture and Design Decisions

## 1. Logical Data Flow

### Member Data Pipeline

Source workbooks (India, USA and Australia) / member flat files

→ Raw data landing with source filename, batch ID and ingestion metadata

→ Standardized and typed staging records

→ Data quality validation and rejected-record handling

→ Latest member record selection

→ Country-specific current-state tables

The local Python script standardizes the supplied workbooks and generates CSV outputs. The BigQuery SQL scripts define the warehouse tables and implement the staging transformations and current-state processing.

### Redemption Data Pipeline

Partner redemption JSON

→ Raw JSON landing in BigQuery

→ JSON parsing and flattening using `UNNEST(JSON_QUERY_ARRAY(...))`

→ Transaction-level fact table

→ `LEFT JOIN` with the latest valid member profile using `member_id`

This keeps redemption transaction processing separate from member profile processing while allowing the two datasets to be joined for reporting.

## 2. Technology Selection

The assessment mentions Snowflake as an example, but does not require it.

BigQuery is selected because the solution is based on the candidate's existing GCP and SQL experience.

The design uses common data engineering concepts that can also be implemented in other cloud data warehouses:

- Raw, staging and curated data layers.
- SQL transformations and window functions.
- Incremental processing using `MERGE`.
- JSON parsing and flattening.
- Data quality validation and reconciliation.

## 3. Identity Management and Country Movement

A globally stable member identifier is required to identify the same member across countries.

The supplied sample contains member IDs `1`, `2` and `3` in all three country files, but the associated member names differ.

These records are flagged as same-batch cross-country ID collisions. They should be investigated with the source owner rather than automatically treated as country movements.

For historical records across different batches, the latest available member record determines the current country assignment.

The preferred ordering field is a source-provided update timestamp. Since the supplied workbooks do not contain one, ingestion timestamp is used as a fallback.

The assumption that `member_id` is globally unique must be confirmed before production deployment.

## 4. Reprocessing and Data Reliability

The following practices support reliable and repeatable processing:

- Retain original source data in the raw layer with batch ID, source filename and ingestion timestamp.
- Use consistent parsing and transformation rules.
- Apply mandatory-field and business-rule validations before publishing records.
- Maintain rejected records and data quality issues for investigation.
- Use idempotent `MERGE` operations based on stable member and transaction identifiers.
- Reconcile source, accepted, rejected and target record counts for each batch.

## 5. Performance and Scalability

For larger data volumes, the following practices can be applied:

- Use GCS for source file landing and BigQuery batch loads for bulk ingestion.
- Partition tables by ingestion date or transaction date, depending on query patterns.
- Cluster tables by frequently filtered columns such as member ID and country.
- Use set-based SQL transformations instead of row-by-row Python inserts.
- Prefer incremental processing over unnecessary full-table reloads.
- Monitor query performance, data volumes, retention and processing costs.

For very large workloads, including billions of daily records, file sizing, load parallelism, resource capacity and cost controls should be evaluated through workload testing.

## 6. Current-State and Historical Data

The country-specific tables represent the latest available member state for each country.

If the business requires a complete history of member changes, a separate history table using a Slowly Changing Dimension Type 2 approach can be introduced.

This keeps current-state reporting simple while allowing historical tracking to be added when required.