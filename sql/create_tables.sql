-- Create the raw member table to retain records received from source files.
CREATE TABLE IF NOT EXISTS `skypoints.raw_member` (
  batch_id STRING NOT NULL,
  source_file STRING NOT NULL,
  source_country STRING NOT NULL,
  source_row_number INT64,
  raw_record STRING,
  raw_member_id STRING,
  raw_member_name STRING,
  raw_enrollment_date STRING,
  raw_flight_date STRING,
  raw_dob STRING,
  raw_tier_code STRING,
  raw_agent_name STRING,
  raw_member_type STRING,
  raw_state STRING,
  raw_postal_code STRING,
  raw_is_active STRING,
  ingestion_timestamp TIMESTAMP NOT NULL
)
PARTITION BY DATE(ingestion_timestamp)
CLUSTER BY source_country, raw_member_id;


-- Store member records that fail validation for further investigation.
CREATE TABLE IF NOT EXISTS `skypoints.rejected_member` (
  batch_id STRING NOT NULL,
  source_file STRING NOT NULL,
  source_country STRING NOT NULL,
  source_row_number INT64,
  raw_record STRING,
  rejection_reason STRING NOT NULL,
  ingestion_timestamp TIMESTAMP NOT NULL
)
PARTITION BY DATE(ingestion_timestamp)
CLUSTER BY source_country, batch_id;


-- Store standardized member records after initial data preparation.
CREATE TABLE IF NOT EXISTS `skypoints.stg_member` (
  member_id STRING NOT NULL,
  member_name STRING NOT NULL,
  agent_name STRING,
  enrollment_date DATE NOT NULL,
  flight_date DATE,
  tier_code STRING,
  dob DATE,
  member_type STRING,
  state STRING,
  country STRING NOT NULL,
  postal_code STRING,
  is_active STRING,
  age INT64,
  stale_member BOOL,
  source_file STRING NOT NULL,
  source_row_number INT64,
  batch_id STRING NOT NULL,
  source_updated_at TIMESTAMP,
  ingestion_timestamp TIMESTAMP NOT NULL,
  record_hash STRING
)
PARTITION BY enrollment_date
CLUSTER BY country, member_id;


-- Create separate current member tables for each country.
CREATE TABLE IF NOT EXISTS `skypoints.table_india`
LIKE `skypoints.stg_member`;

CREATE TABLE IF NOT EXISTS `skypoints.table_usa`
LIKE `skypoints.stg_member`;

CREATE TABLE IF NOT EXISTS `skypoints.table_australia`
LIKE `skypoints.stg_member`;


-- Retain the original JSON payloads received from redemption partners.
CREATE TABLE IF NOT EXISTS `skypoints.raw_redemption` (
  batch_id STRING NOT NULL,
  source_file STRING,
  payload JSON NOT NULL,
  ingestion_timestamp TIMESTAMP NOT NULL
)
PARTITION BY DATE(ingestion_timestamp)
CLUSTER BY batch_id;


-- Store redemption data at transaction level after JSON flattening.
CREATE TABLE IF NOT EXISTS `skypoints.fact_redemption` (
  txn_id STRING NOT NULL,
  member_id STRING NOT NULL,
  feed_date DATE,
  txn_date DATE,
  partner STRING,
  miles_redeemed INT64,
  status STRING,
  batch_id STRING,
  source_file STRING,
  ingestion_timestamp TIMESTAMP NOT NULL
)
PARTITION BY txn_date
CLUSTER BY member_id, txn_id;


-- Track file processing counts, execution status and errors.
CREATE TABLE IF NOT EXISTS `skypoints.file_audit` (
  batch_id STRING NOT NULL,
  source_file STRING,
  source_country STRING,
  total_records INT64,
  accepted_records INT64,
  rejected_records INT64,
  batch_status STRING,
  start_timestamp TIMESTAMP,
  end_timestamp TIMESTAMP,
  error_message STRING
);