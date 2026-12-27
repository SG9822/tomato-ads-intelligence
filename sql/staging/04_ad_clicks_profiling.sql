 -- Inspect columns
 SELECT
    column_name,
    data_type
FROM information_schema.columns
WHERE table_schema = 'raw'
  AND table_name = 'ad_clicks'
ORDER BY ordinal_position;

-- Inspect sample records
SELECT *
FROM raw.ad_clicks
LIMIT 10;

-- Verify total rows
SELECT COUNT(*) AS total_clicks
FROM raw.ad_clicks;

-- =========================================
-- AD CLICKS: MISSING VALUE ANALYSIS
-- =========================================

SELECT
    COUNT(*) AS total_clicks,

    COUNT(*) FILTER (
        WHERE click_id IS NULL OR TRIM(click_id) = ''
    ) AS missing_click_id,

    COUNT(*) FILTER (
        WHERE restaurant_id IS NULL
        OR TRIM(restaurant_id) = ''
    ) AS missing_restaurant_id,

    COUNT(*) FILTER (
        WHERE customer_id IS NULL
        OR TRIM(customer_id) = ''
    ) AS missing_customer_id,

    COUNT(*) FILTER (
        WHERE click_ts IS NULL OR TRIM(click_ts) = ''
    ) AS missing_click_timestamp,

    COUNT(*) FILTER (
        WHERE campaign_id IS NULL OR TRIM(campaign_id) = ''
    ) AS missing_campaign_id,

    COUNT(*) FILTER (
        WHERE cost_inr IS NULL OR TRIM(cost_inr) = ''
    ) AS missing_cost,

    COUNT(*) FILTER (
        WHERE platform IS NULL OR TRIM(platform) = ''
    ) AS missing_platform

FROM raw.ad_clicks;

-- Check duplicate click IDs
SELECT
    click_id,
    COUNT(*) AS occurrences
FROM raw.ad_clicks
GROUP BY click_id
HAVING COUNT(*) > 1
ORDER BY occurrences DESC
LIMIT 20;

-- Validate timestamp and cost formats
SELECT
    COUNT(*) FILTER (
        WHERE TRIM(click_ts) !~
        '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$'
    ) AS invalid_timestamps,

    COUNT(*) FILTER (
        WHERE TRIM(cost_inr) !~
        '^[0-9]+(\.[0-9]+)?$'
    ) AS invalid_cost_formats

FROM raw.ad_clicks;

-- Check business rules
SELECT
    COUNT(*) FILTER (
        WHERE cost_inr::NUMERIC <= 0
    ) AS nonpositive_costs,

    MIN(cost_inr::NUMERIC) AS minimum_click_cost,

    MAX(cost_inr::NUMERIC) AS maximum_click_cost,

    AVG(cost_inr::NUMERIC)::NUMERIC(12,2)
        AS average_click_cost

FROM raw.ad_clicks
WHERE TRIM(cost_inr) ~ '^[0-9]+(\.[0-9]+)?$';

-- Validate campaign and restaurant relationships
SELECT
    COUNT(*) FILTER (
        WHERE c.campaign_id IS NULL
    ) AS unmatched_campaigns,

    COUNT(*) FILTER (
        WHERE r.restaurant_id IS NULL
    ) AS unmatched_restaurants,

    COUNT(*) FILTER (
        WHERE c.campaign_id IS NOT NULL
          AND c.restaurant_id <> a.restaurant_id
    ) AS campaign_restaurant_mismatches

FROM raw.ad_clicks a

LEFT JOIN staging.campaigns c
    ON a.campaign_id = c.campaign_id

LEFT JOIN staging.restaurants r
    ON a.restaurant_id = r.restaurant_id;


DROP TABLE IF EXISTS staging.ad_clicks;

CREATE TABLE staging.ad_clicks AS
SELECT
    TRIM(click_id) AS click_id,
    TRIM(restaurant_id) AS restaurant_id,
    NULLIF(TRIM(customer_id), '') AS customer_id,
    TRIM(click_ts)::TIMESTAMP AS click_ts,
    TRIM(campaign_id) AS campaign_id,
    TRIM(cost_inr)::NUMERIC(12,2) AS cost_inr,
    LOWER(TRIM(platform)) AS platform
FROM raw.ad_clicks;

SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT click_id) AS unique_click_ids,
    COUNT(*) FILTER (WHERE click_ts IS NULL) AS missing_timestamps,
    COUNT(*) FILTER (WHERE cost_inr IS NULL) AS missing_costs,
    MIN(cost_inr) AS min_cost,
    MAX(cost_inr) AS max_cost,
    ROUND(AVG(cost_inr), 2) AS avg_cost
FROM staging.ad_clicks;