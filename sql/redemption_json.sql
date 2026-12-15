
-- Extract individual redemption transactions from the JSON payload.
-- Each element in the redemptions array is stored as a separate row.
CREATE TEMP TABLE parsed_redemptions AS
SELECT
  JSON_VALUE(r.payload, '$.member_id') AS member_id,
  SAFE.PARSE_DATE('%Y%m%d', JSON_VALUE(r.payload, '$.feed_date')) AS feed_date,
  JSON_VALUE(txn, '$.txn_id') AS txn_id,
  SAFE.PARSE_DATE('%Y%m%d', JSON_VALUE(txn, '$.txn_date')) AS txn_date,
  JSON_VALUE(txn, '$.partner') AS partner,
  SAFE_CAST(JSON_VALUE(txn, '$.miles_redeemed') AS INT64) AS miles_redeemed,
  JSON_VALUE(txn, '$.status') AS status,
  r.batch_id,
  r.source_file,
  r.ingestion_timestamp
FROM `skypoints.raw_redemption` r
CROSS JOIN UNNEST(JSON_QUERY_ARRAY(r.payload, '$.redemptions')) AS txn;


-- Keep one latest record per transaction and apply an upsert
-- to avoid inserting the same transaction more than once.
-- This assumes txn_id is globally unique.
MERGE `skypoints.fact_redemption` T
USING (
  SELECT * EXCEPT(rn)
  FROM (
    SELECT
      p.*,
      ROW_NUMBER() OVER (
        PARTITION BY txn_id
        ORDER BY
          feed_date DESC,
          ingestion_timestamp DESC,
          batch_id DESC,
          source_file DESC
      ) AS rn
    FROM parsed_redemptions p
    WHERE txn_id IS NOT NULL
  )
  WHERE rn = 1
) S
ON T.txn_id = S.txn_id
WHEN MATCHED THEN UPDATE SET
  member_id = S.member_id,
  feed_date = S.feed_date,
  txn_date = S.txn_date,
  partner = S.partner,
  miles_redeemed = S.miles_redeemed,
  status = S.status,
  batch_id = S.batch_id,
  source_file = S.source_file,
  ingestion_timestamp = S.ingestion_timestamp
WHEN NOT MATCHED THEN INSERT (
  txn_id,
  member_id,
  feed_date,
  txn_date,
  partner,
  miles_redeemed,
  status,
  batch_id,
  source_file,
  ingestion_timestamp
)
VALUES (
  S.txn_id,
  S.member_id,
  S.feed_date,
  S.txn_date,
  S.partner,
  S.miles_redeemed,
  S.status,
  S.batch_id,
  S.source_file,
  S.ingestion_timestamp
);


-- Identify member IDs associated with multiple countries in the same batch.
WITH ambiguous_member_batches AS (
  SELECT batch_id, member_id
  FROM `skypoints.stg_member`
  GROUP BY batch_id, member_id
  HAVING COUNT(DISTINCT country) > 1
),

-- Select the latest available profile record for each member.
candidate_latest_member AS (
  SELECT *
  FROM `skypoints.stg_member`
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY member_id
    ORDER BY
      COALESCE(source_updated_at, ingestion_timestamp) DESC,
      ingestion_timestamp DESC,
      batch_id DESC,
      source_file DESC,
      source_row_number DESC
  ) = 1
),

-- Exclude profiles where the latest country assignment is ambiguous.
latest_valid_member AS (
  SELECT c.*
  FROM candidate_latest_member c
  WHERE NOT EXISTS (
    SELECT 1
    FROM ambiguous_member_batches a
    WHERE a.batch_id = c.batch_id
      AND a.member_id = c.member_id
  )
)

-- Enrich redemption transactions with the latest available member details.
SELECT
  t.*,
  m.member_name,
  m.country,
  m.tier_code,
  m.is_active
FROM `skypoints.fact_redemption` t
LEFT JOIN latest_valid_member m
USING (member_id);
