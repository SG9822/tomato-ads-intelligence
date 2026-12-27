
-- Populate date dimension: complete analysis period
INSERT INTO mart.dim_date
SELECT
    TO_CHAR(d::DATE, 'YYYYMMDD')::INTEGER,
    d::DATE,
    EXTRACT(YEAR FROM d)::INTEGER,
    EXTRACT(QUARTER FROM d)::INTEGER,
    EXTRACT(MONTH FROM d)::INTEGER,
    TO_CHAR(d, 'FMMonth'),
    EXTRACT(WEEK FROM d)::INTEGER,
    EXTRACT(ISODOW FROM d)::INTEGER,
    TO_CHAR(d, 'FMDay')
FROM generate_series(
    DATE '2026-04-06',
    DATE '2026-10-04',
    INTERVAL '1 day'
) AS d
ON CONFLICT (full_date) DO NOTHING;

-- Restaurants
INSERT INTO mart.dim_restaurant (
    restaurant_id, restaurant_name, city,
    cuisine, rating, avg_item_price, onboarded_at
)
SELECT
    restaurant_id, name, city, cuisine,
    rating, avg_item_price, onboarded_at
FROM staging.restaurants
ON CONFLICT (restaurant_id) DO NOTHING;

-- Campaigns
INSERT INTO mart.dim_campaign (
    campaign_id, restaurant_id, objective,
    cpc_bid_inr, daily_budget_inr, start_date, end_date
)
SELECT
    campaign_id, restaurant_id, objective,
    cpc_bid_inr, daily_budget_inr, start_date, end_date
FROM staging.campaigns
ON CONFLICT (campaign_id) DO NOTHING;

-- Customers from both orders and clicks
INSERT INTO mart.dim_customer (customer_id)
SELECT customer_id
FROM (
    SELECT customer_id FROM staging.orders
    UNION
    SELECT customer_id FROM staging.ad_clicks
) customers
WHERE customer_id IS NOT NULL
ON CONFLICT (customer_id) DO NOTHING;

-- Platforms from orders, clicks and sessions
INSERT INTO mart.dim_platform (platform_name)
SELECT DISTINCT platform
FROM (
    SELECT platform FROM staging.orders
    UNION
    SELECT platform FROM staging.ad_clicks
    UNION
    SELECT platform FROM staging.sessions
) platforms
WHERE platform IS NOT NULL
ON CONFLICT (platform_name) DO NOTHING;
