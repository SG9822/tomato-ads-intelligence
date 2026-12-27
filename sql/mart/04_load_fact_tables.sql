
-- 1. Orders
INSERT INTO mart.fact_orders (
    order_id, restaurant_key, customer_key, date_key,
    platform_key, order_ts, payment_method,
    items_value_inr, delivery_fee_inr, discount_inr, status
)
SELECT
    o.order_id,
    r.restaurant_key,
    cu.customer_key,
    TO_CHAR(o.order_ts::DATE, 'YYYYMMDD')::INTEGER,
    p.platform_key,
    o.order_ts,
    o.payment_method,
    o.items_value_inr,
    o.delivery_fee_inr,
    o.discount_inr,
    o.status
FROM staging.orders o
LEFT JOIN mart.dim_restaurant r ON o.restaurant_id = r.restaurant_id
LEFT JOIN mart.dim_customer cu ON o.customer_id = cu.customer_id
LEFT JOIN mart.dim_platform p ON LOWER(o.platform) = p.platform_name
ON CONFLICT (order_id) DO NOTHING;


-- 2. Ad clicks
INSERT INTO mart.fact_ad_clicks (
    click_id, restaurant_key, customer_key, campaign_key,
    date_key, platform_key, click_ts, cost_inr
)
SELECT
    a.click_id,
    r.restaurant_key,
    cu.customer_key,
    ca.campaign_key,
    TO_CHAR(a.click_ts::DATE, 'YYYYMMDD')::INTEGER,
    p.platform_key,
    a.click_ts,
    a.cost_inr
FROM staging.ad_clicks a
LEFT JOIN mart.dim_restaurant r ON a.restaurant_id = r.restaurant_id
LEFT JOIN mart.dim_customer cu ON a.customer_id = cu.customer_id
LEFT JOIN mart.dim_campaign ca ON a.campaign_id = ca.campaign_id
LEFT JOIN mart.dim_platform p ON LOWER(a.platform) = p.platform_name
ON CONFLICT (click_id) DO NOTHING;


-- 3. Ad impressions
INSERT INTO mart.fact_ad_impressions (
    campaign_key, date_key, impressions, viewable_impressions
)
SELECT
    ca.campaign_key,
    TO_CHAR(i.impression_date, 'YYYYMMDD')::INTEGER,
    i.impressions,
    i.viewable_impressions
FROM staging.ad_impressions i
JOIN mart.dim_campaign ca ON i.campaign_id = ca.campaign_id
ON CONFLICT (campaign_key, date_key) DO NOTHING;


-- 4. Sessions
INSERT INTO mart.fact_sessions (
    date_key, platform_key, city, app_version, sessions
)
SELECT
    TO_CHAR(s.session_date, 'YYYYMMDD')::INTEGER,
    p.platform_key,
    s.city,
    s.app_version,
    s.sessions
FROM staging.sessions s
JOIN mart.dim_platform p ON LOWER(s.platform) = p.platform_name;


-- 5. Calendar
INSERT INTO mart.fact_calendar (
    date_key, city, rain_mm, is_festival, festival_name
)
SELECT
    TO_CHAR(c.calendar_date, 'YYYYMMDD')::INTEGER,
    c.city,
    c.rain_mm,
    c.is_festival,
    c.festival_name
FROM staging.calendar c
ON CONFLICT (date_key, city) DO NOTHING;
