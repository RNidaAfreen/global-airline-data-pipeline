-- Set one consistent business date for reproducible backfills.
DECLARE as_of_date DATE DEFAULT CURRENT_DATE();

-- Example staging derivation from typed staging columns.
-- In a production pipeline, populate these fields during the staging INSERT/MERGE.
UPDATE `skypoints.stg_member`
SET
  age = CASE
    WHEN dob IS NULL THEN NULL
    ELSE DATE_DIFF(as_of_date, dob, YEAR)
      - IF(FORMAT_DATE('%m%d', as_of_date) < FORMAT_DATE('%m%d', dob), 1, 0)
  END,
  stale_member = CASE
    WHEN flight_date IS NULL THEN NULL
    ELSE DATE_DIFF(as_of_date, flight_date, DAY) > 90
  END
WHERE TRUE;

-- Identify member IDs appearing in multiple countries in the same batch.
-- These records must not be published until their identity is resolved.
CREATE TEMP TABLE ambiguous_member_batches AS
SELECT
  batch_id,
  member_id
FROM `skypoints.stg_member`
GROUP BY batch_id, member_id
HAVING COUNT(DISTINCT country) > 1;

-- First identify the latest row for each member across all staged batches.
CREATE TEMP TABLE candidate_latest_member AS
SELECT * EXCEPT(row_num)
FROM (
  SELECT
    s.*,
    ROW_NUMBER() OVER (
      PARTITION BY member_id
      ORDER BY
        COALESCE(source_updated_at, ingestion_timestamp) DESC,
        ingestion_timestamp DESC,
        batch_id DESC,
        source_file DESC,
        source_row_number DESC
    ) AS row_num
  FROM `skypoints.stg_member` s
)
WHERE row_num = 1;

-- Exclude members whose latest batch has conflicting country records.
-- Do not fall back to an older country record.
CREATE TEMP TABLE latest_member AS
SELECT c.*
FROM candidate_latest_member c
WHERE NOT EXISTS (
  SELECT 1
  FROM ambiguous_member_batches a
  WHERE a.batch_id = c.batch_id
    AND a.member_id = c.member_id
);

-- Identify members whose latest record is ambiguous.
CREATE TEMP TABLE ambiguous_latest_member_ids AS
SELECT member_id
FROM candidate_latest_member c
WHERE EXISTS (
  SELECT 1
  FROM ambiguous_member_batches a
  WHERE a.batch_id = c.batch_id
    AND a.member_id = c.member_id
);

-- IMPORTANT: This current-state movement logic assumes member_id is globally unique.
-- Run the cross-country collision validation in 04_data_quality.sql first.
-- Remove moved members from their former country table.

BEGIN TRANSACTION;

-- Remove ambiguous members from all current country tables.
DELETE FROM `skypoints.table_india`
WHERE member_id IN (SELECT member_id FROM ambiguous_latest_member_ids);

DELETE FROM `skypoints.table_usa`
WHERE member_id IN (SELECT member_id FROM ambiguous_latest_member_ids);

DELETE FROM `skypoints.table_australia`
WHERE member_id IN (SELECT member_id FROM ambiguous_latest_member_ids);

-- Remove members from their previous country when they have moved.
DELETE FROM `skypoints.table_india`
WHERE member_id IN (SELECT member_id FROM latest_member WHERE country != 'IND');

DELETE FROM `skypoints.table_usa`
WHERE member_id IN (SELECT member_id FROM latest_member WHERE country != 'USA');

DELETE FROM `skypoints.table_australia`
WHERE member_id IN (SELECT member_id FROM latest_member WHERE country != 'AUS');

-- Upsert the latest snapshot into each country table.
MERGE `skypoints.table_india` T
USING (SELECT * FROM latest_member WHERE country = 'IND') S
ON T.member_id = S.member_id
WHEN MATCHED THEN UPDATE SET
  member_name = S.member_name,
  enrollment_date = S.enrollment_date,
  flight_date = S.flight_date,
  tier_code = S.tier_code,
  dob = S.dob,
  member_type = S.member_type,
  agent_name = S.agent_name,
  state = S.state,
  postal_code = S.postal_code,
  is_active = S.is_active,
  age = S.age,
  stale_member = S.stale_member,
  source_file = S.source_file,
  batch_id = S.batch_id,
  source_updated_at = S.source_updated_at,
  ingestion_timestamp = S.ingestion_timestamp,
  record_hash = S.record_hash
WHEN NOT MATCHED THEN INSERT ROW;

MERGE `skypoints.table_usa` T
USING (SELECT * FROM latest_member WHERE country = 'USA') S
ON T.member_id = S.member_id
WHEN MATCHED THEN UPDATE SET
  member_name = S.member_name,
  enrollment_date = S.enrollment_date,
  flight_date = S.flight_date,
  tier_code = S.tier_code,
  dob = S.dob,
  member_type = S.member_type,
  agent_name = S.agent_name,
  state = S.state,
  postal_code = S.postal_code,
  is_active = S.is_active,
  age = S.age,
  stale_member = S.stale_member,
  source_file = S.source_file,
  batch_id = S.batch_id,
  source_updated_at = S.source_updated_at,
  ingestion_timestamp = S.ingestion_timestamp,
  record_hash = S.record_hash
WHEN NOT MATCHED THEN INSERT ROW;

MERGE `skypoints.table_australia` T
USING (SELECT * FROM latest_member WHERE country = 'AUS') S
ON T.member_id = S.member_id
WHEN MATCHED THEN UPDATE SET
  member_name = S.member_name,
  enrollment_date = S.enrollment_date,
  flight_date = S.flight_date,
  tier_code = S.tier_code,
  dob = S.dob,
  member_type = S.member_type,
  agent_name = S.agent_name,
  state = S.state,
  postal_code = S.postal_code,
  is_active = S.is_active,
  age = S.age,
  stale_member = S.stale_member,
  source_file = S.source_file,
  batch_id = S.batch_id,
  source_updated_at = S.source_updated_at,
  ingestion_timestamp = S.ingestion_timestamp,
  record_hash = S.record_hash
WHEN NOT MATCHED THEN INSERT ROW;

COMMIT TRANSACTION;
