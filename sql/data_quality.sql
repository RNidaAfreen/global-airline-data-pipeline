
-- ============================================================
-- SKYPOINTS: DATA QUALITY CHECKS
-- ============================================================

-- Use a consistent date across all date-related validations.
DECLARE as_of_date DATE DEFAULT CURRENT_DATE();


-- 1. Check required member fields.
SELECT *
FROM `skypoints.stg_member`
WHERE member_id IS NULL OR TRIM(member_id) = ''
   OR member_name IS NULL OR TRIM(member_name) = ''
   OR enrollment_date IS NULL
   OR country IS NULL OR TRIM(country) = '';


-- 2. Check for duplicate member IDs within a batch.
SELECT
    batch_id,
    member_id,
    COUNT(*) AS row_count
FROM `skypoints.stg_member`
GROUP BY batch_id, member_id
HAVING COUNT(*) > 1;


-- 3. Identify member IDs associated with multiple countries in a batch.
-- These conflicts should be reviewed with the source owner before loading.
SELECT
    batch_id,
    member_id,
    ARRAY_AGG(DISTINCT country) AS countries
FROM `skypoints.stg_member`
GROUP BY batch_id, member_id
HAVING COUNT(DISTINCT country) > 1;


-- 4. Check for unsupported tier codes.
SELECT *
FROM `skypoints.stg_member`
WHERE tier_code IS NOT NULL
  AND tier_code NOT IN ('GLD', 'SLV', 'PLT');


-- 5. Check for future dates of birth and implausible ages.
SELECT *
FROM `skypoints.stg_member`
WHERE dob > as_of_date
   OR (
       dob IS NOT NULL
       AND DATE_DIFF(as_of_date, dob, YEAR) > 120
   );


-- 6. Check for future flight and enrollment dates.
SELECT *
FROM `skypoints.stg_member`
WHERE flight_date > as_of_date
   OR enrollment_date > as_of_date;


-- 7. Check for missing or unsupported country codes.
SELECT *
FROM `skypoints.stg_member`
WHERE country IS NULL
   OR country NOT IN ('IND', 'USA', 'AUS');


-- 8. Check mandatory redemption fields and invalid mileage values.
SELECT *
FROM `skypoints.fact_redemption`
WHERE txn_id IS NULL OR TRIM(txn_id) = ''
   OR member_id IS NULL OR TRIM(member_id) = ''
   OR txn_date IS NULL
   OR miles_redeemed IS NULL
   OR miles_redeemed < 0;


-- 9. Check for duplicate transaction IDs within a batch.
SELECT
    batch_id,
    txn_id,
    COUNT(*) AS row_count
FROM `skypoints.fact_redemption`
GROUP BY batch_id, txn_id
HAVING COUNT(*) > 1;


-- 10. Find redemption transactions without a matching member profile.
SELECT
    t.member_id,
    COUNT(*) AS transactions
FROM `skypoints.fact_redemption` t
LEFT JOIN `skypoints.stg_member` m
    ON t.member_id = m.member_id
WHERE m.member_id IS NULL
GROUP BY t.member_id;
