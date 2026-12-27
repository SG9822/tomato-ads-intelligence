--- inspecting columns

SELECT
    column_name,
    data_type
FROM information_schema.columns
WHERE table_schema = 'raw'
  AND table_name = 'campaigns'
ORDER BY ordinal_position;

SELECT *
FROM raw.campaigns
LIMIT 10;

SELECT COUNT(*) AS total_campaigns
FROM raw.campaigns;

-- Missing values:
SELECT
    COUNT(*) AS total_campaigns,

    COUNT(*) FILTER (
        WHERE campaign_id IS NULL OR TRIM(campaign_id) = ''
    ) AS missing_campaign_id,

    COUNT(*) FILTER (
        WHERE restaurant_id IS NULL OR TRIM(restaurant_id) = ''
    ) AS missing_restaurant_id,

    COUNT(*) FILTER (
        WHERE start_date IS NULL OR TRIM(start_date) = ''
    ) AS missing_start_date,

    COUNT(*) FILTER (
        WHERE end_date IS NULL OR TRIM(end_date) = ''
    ) AS missing_end_date,

    COUNT(*) FILTER (
        WHERE cpc_bid_inr IS NULL OR TRIM(cpc_bid_inr) = ''
    ) AS missing_cpc_bid,

    COUNT(*) FILTER (
        WHERE daily_budget_inr IS NULL OR TRIM(daily_budget_inr) = ''
    ) AS missing_daily_budget,

    COUNT(*) FILTER (
        WHERE objective IS NULL OR TRIM(objective) = ''
    ) AS missing_objective

FROM raw.campaigns;

-- Check duplicate campaign IDs
SELECT
    campaign_id,
    COUNT(*) AS occurrences
FROM raw.campaigns
GROUP BY campaign_id
HAVING COUNT(*) > 1
ORDER BY occurrences DESC;

-- Validate date and numeric formats
SELECT
    COUNT(*) FILTER (
        WHERE TRIM(start_date) !~
        '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
    ) AS invalid_start_dates,

    COUNT(*) FILTER (
        WHERE TRIM(end_date) !~
        '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
    ) AS invalid_end_dates,

    COUNT(*) FILTER (
        WHERE TRIM(cpc_bid_inr) !~
        '^[0-9]+(\.[0-9]+)?$'
    ) AS invalid_cpc_bids,

    COUNT(*) FILTER (
        WHERE TRIM(daily_budget_inr) !~
        '^[0-9]+(\.[0-9]+)?$'
    ) AS invalid_daily_budgets

FROM raw.campaigns;

-- Check business-rule violations
SELECT
    COUNT(*) FILTER (
        WHERE end_date::DATE < start_date::DATE
    ) AS end_before_start,

    COUNT(*) FILTER (
        WHERE cpc_bid_inr::NUMERIC <= 0
    ) AS nonpositive_bids,

    COUNT(*) FILTER (
        WHERE daily_budget_inr::NUMERIC <= 0
    ) AS nonpositive_budgets

FROM raw.campaigns;

-- Check campaign objectives
SELECT
    objective,
    COUNT(*) AS campaign_count
FROM raw.campaigns
GROUP BY objective
ORDER BY campaign_count DESC;


-- ==============================================
-- TOMATO ADS: STAGING CAMPAIGNS
-- ==============================================

DROP TABLE IF EXISTS staging.campaigns;

CREATE TABLE staging.campaigns AS

SELECT
    TRIM(campaign_id) AS campaign_id,

    TRIM(restaurant_id) AS restaurant_id,

    TRIM(start_date)::DATE AS start_date,

    TRIM(end_date)::DATE AS end_date,

    TRIM(cpc_bid_inr)::NUMERIC(12,2)
        AS cpc_bid_inr,

    TRIM(daily_budget_inr)::NUMERIC(12,2)
        AS daily_budget_inr,

    LOWER(TRIM(objective)) AS objective

FROM raw.campaigns;

-- Verify the staging table
SELECT
    COUNT(*) AS total_campaigns,
    COUNT(DISTINCT campaign_id) AS unique_campaigns,

    COUNT(*) FILTER (
        WHERE end_date < start_date
    ) AS invalid_date_ranges,

    COUNT(*) FILTER (
        WHERE cpc_bid_inr <= 0
    ) AS invalid_bids,

    COUNT(*) FILTER (
        WHERE daily_budget_inr <= 0
    ) AS invalid_budgets

FROM staging.campaigns;

-- Validate restaurant relationships
SELECT
    COUNT(*) AS unmatched_campaigns
FROM staging.campaigns c
LEFT JOIN staging.restaurants r
    ON c.restaurant_id = r.restaurant_id
WHERE r.restaurant_id IS NULL;