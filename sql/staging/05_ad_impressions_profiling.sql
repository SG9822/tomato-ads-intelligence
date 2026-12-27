 -- Inspect columns
 SELECT
    column_name,
    data_type
FROM information_schema.columns
WHERE table_schema = 'raw'
  AND table_name = 'ad_impressions'
ORDER BY ordinal_position;

-- Inspect sample records
SELECT *
FROM raw.ad_impressions
LIMIT 10;

-- Check missing values
SELECT
    COUNT(*) AS total_rows,

    COUNT(*) FILTER (
        WHERE campaign_id IS NULL OR TRIM(campaign_id) = ''
    ) AS missing_campaign_id,

    COUNT(*) FILTER (
        WHERE date IS NULL OR TRIM(date) = ''
    ) AS missing_date,

    COUNT(*) FILTER (
        WHERE impressions IS NULL OR TRIM(impressions) = ''
    ) AS missing_impressions,

    COUNT(*) FILTER (
        WHERE viewable_impressions IS NULL
        OR TRIM(viewable_impressions) = ''
    ) AS missing_viewable_impressions

FROM raw.ad_impressions;

--Check duplicate campaign-date combinations
SELECT
    campaign_id,
    date,
    COUNT(*) AS duplicate_count
FROM raw.ad_impressions
GROUP BY campaign_id, date
HAVING COUNT(*) > 1;

-- Validate date and numeric formats
SELECT
    COUNT(*) FILTER (
        WHERE TRIM(date) !~ '^\d{4}-\d{2}-\d{2}$'
    ) AS invalid_date_format,

    COUNT(*) FILTER (
        WHERE TRIM(impressions) !~ '^\d+$'
    ) AS invalid_impressions,

    COUNT(*) FILTER (
        WHERE TRIM(viewable_impressions) !~ '^\d+$'
    ) AS invalid_viewable_impressions

FROM raw.ad_impressions;

--Check business rules
SELECT
    COUNT(*) FILTER (
        WHERE impressions::BIGINT < 0
    ) AS negative_impressions,

    COUNT(*) FILTER (
        WHERE viewable_impressions::BIGINT < 0
    ) AS negative_viewable_impressions,

    COUNT(*) FILTER (
        WHERE viewable_impressions::BIGINT > impressions::BIGINT
    ) AS viewable_exceeds_total,

    MIN(impressions::BIGINT) AS min_impressions,
    MAX(impressions::BIGINT) AS max_impressions,

    SUM(impressions::BIGINT) AS total_impressions,
    SUM(viewable_impressions::BIGINT) AS total_viewable_impressions

FROM raw.ad_impressions;

--Check campaign relationships
SELECT
    COUNT(*) FILTER (
        WHERE c.campaign_id IS NULL
    ) AS unmatched_campaigns
FROM raw.ad_impressions i
LEFT JOIN staging.campaigns c
    ON TRIM(i.campaign_id) = c.campaign_id;

DROP TABLE IF EXISTS staging.ad_impressions;

CREATE TABLE staging.ad_impressions AS
SELECT
    TRIM(campaign_id) AS campaign_id,
    TRIM(date)::DATE AS impression_date,
    TRIM(impressions)::BIGINT AS impressions,
    TRIM(viewable_impressions)::BIGINT AS viewable_impressions
FROM raw.ad_impressions;

--Verify staging
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT (campaign_id, impression_date)) AS unique_campaign_dates,
    MIN(impression_date) AS first_date,
    MAX(impression_date) AS last_date,
    SUM(impressions) AS total_impressions,
    SUM(viewable_impressions) AS total_viewable_impressions,
    ROUND(
        SUM(viewable_impressions)::NUMERIC
        / NULLIF(SUM(impressions), 0) * 100,
        2
    ) AS viewability_rate
FROM staging.ad_impressions;