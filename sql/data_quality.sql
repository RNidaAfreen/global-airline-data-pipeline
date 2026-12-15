
-- ============================================================
-- SKYPOINTS: DATA QUALITY VALIDATIONS
-- ============================================================

-- Use one consistent business date for reproducible validation.
DECLARE as_of_date DATE DEFAULT CURRENT_DATE();


-- 1. Mandatory member fields.
SELECT *
FROM `skypoints.stg_member`
WHERE member_id IS NULL OR TRIM(member_id) = ''
   OR member_name IS NULL OR TRIM(member_name) = ''
   OR enrollment_date IS NULL
   OR country IS NULL OR TRIM(country) = '';


-- 2. Duplicate member IDs within the same batch.
SELECT
    batch_id,
    member_id,
    COUNT(*) AS row_count
FROM `skypoints.stg_member`
GROUP BY batch_id, member_id
HAVING COUNT(*) > 1;


-- 3. Member IDs appearing under multiple countries in the same batch.
-- Resolve these conflicts with the source owner before publication.
SELECT
    batch_id,
    member_id,
    ARRAY_AGG(DISTINCT country) AS countries
FROM `skypoints.stg_member`
GROUP BY batch_id, member_id
HAVING COUNT(DISTINCT country) > 1;


-- 4. Invalid or unexpected tier codes.
SELECT *
FROM `skypoints.stg_member`
WHERE tier_code IS NOT NULL
  AND tier_code NOT IN ('GLD', 'SLV', 'PLT');


-- 5. Implausible DOB / age.
SELECT *
FROM `skypoints.stg_member`
WHERE dob > as_of_date
   OR (
       dob IS NOT NULL
       AND DATE_DIFF(as_of_date, dob, YEAR) > 120
   );


-- 6. Future flight/enrollment dates.
SELECT *
FROM `skypoints.stg_member`
WHERE flight_date > as_of_date
   OR enrollment_date > as_of_date;


-- 7. Invalid or unexpected country codes.
SELECT *
FROM `skypoints.stg_member`
WHERE country IS NULL
   OR country NOT IN ('IND', 'USA', 'AUS');


-- 8. Redemption transaction quality.
SELECT *
FROM `skypoints.fact_redemption`
WHERE txn_id IS NULL OR TRIM(txn_id) = ''
   OR member_id IS NULL OR TRIM(member_id) = ''
   OR txn_date IS NULL
   OR miles_redeemed IS NULL
   OR miles_redeemed < 0;


-- 9. Duplicate redemption transaction IDs within a batch.
SELECT
    batch_id,
    txn_id,
    COUNT(*) AS row_count
FROM `skypoints.fact_redemption`
GROUP BY batch_id, txn_id
HAVING COUNT(*) > 1;


-- 10. Referential integrity:
-- Redemption members missing from the staging member profile.
SELECT
    t.member_id,
    COUNT(*) AS transactions
FROM `skypoints.fact_redemption` t
LEFT JOIN `skypoints.stg_member` m
    ON t.member_id = m.member_id
WHERE m.member_id IS NULL
GROUP BY t.member_id;
