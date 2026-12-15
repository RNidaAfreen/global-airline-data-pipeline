-- Use a consistent date for age and stale-member calculations.
DECLARE as_of_date DATE DEFAULT CURRENT_DATE();


-- Calculate member age and identify members with no flight in the last 90 days.
-- Missing DOB or flight dates remain NULL.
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


-- Find member IDs assigned to more than one country in the same batch.
-- Such records are excluded from the country tables until the conflict is resolved.
CREATE TEMP TABLE ambiguous_member_batches AS
SELECT
  batch_id,
  member_id
FROM `skypoints.stg_member`
GROUP BY batch_id, member_id
HAVING COUNT(DISTINCT country) > 1;


-- Select the latest available record for each member across all batches.
-- When the source update timestamp is unavailable, ingestion time is used.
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


-- Keep only the latest records with an unambiguous country assignment.
-- If the latest record is ambiguous, an older record is not used as a replacement.
CREATE TEMP TABLE latest_member AS
SELECT c.*
FROM candidate_latest_member c
WHERE NOT EXISTS (
  SELECT 1
  FROM ambiguous_member_batches a
  WHERE a.batch_id = c.batch_id
    AND a.member_id = c.member_id
);


-- Identify members whose latest records have conflicting country assignments.
CREATE TEMP TABLE ambiguous_latest_member_ids AS
SELECT member_id
FROM candidate_latest_member c
WHERE EXISTS (
  SELECT 1
  FROM ambiguous_member_batches a
  WHERE a.batch_id = c.batch_id
    AND a.member_id = c.member_id
);


-- Member movement is handled using member_id as the globally unique business key.
-- Conflicting IDs must be reviewed before their records are published.

BEGIN TRANSACTION;


-- Remove members with unresolved country assignments from the current country tables.
DELETE FROM `skypoints.table_india`
WHERE member_id IN (SELECT member_id FROM ambiguous_latest_member_ids);

DELETE FROM `skypoints.table_usa`
WHERE member_id IN (SELECT member_id FROM ambiguous_latest_member_ids);

DELETE FROM `skypoints.table_australia`
WHERE member_id IN (SELECT member_id FROM ambiguous_latest_member_ids);


-- Remove members from their previous country when their latest record shows a move.
DELETE FROM `skypoints.table_india`
WHERE member_id IN (SELECT member_id FROM latest_member WHERE country != 'IND');

DELETE FROM `skypoints.table_usa`
WHERE member_id IN (SELECT member_id FROM latest_member WHERE country != 'USA');

DELETE FROM `skypoints.table_australia`
WHERE member_id IN (SELECT member_id FROM latest_member WHERE country != 'AUS');


-- Insert new members and update existing members in the India table.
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


-- Insert new members and update existing members in the USA table.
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


-- Insert new members and update existing members in the Australia table.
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