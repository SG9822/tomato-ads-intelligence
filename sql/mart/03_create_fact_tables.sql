
-- 1. Orders: one row per order
CREATE TABLE IF NOT EXISTS mart.fact_orders (
    order_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id TEXT UNIQUE NOT NULL,
    restaurant_key BIGINT REFERENCES mart.dim_restaurant(restaurant_key),
    customer_key BIGINT REFERENCES mart.dim_customer(customer_key),
    date_key INTEGER REFERENCES mart.dim_date(date_key),
    platform_key BIGINT REFERENCES mart.dim_platform(platform_key),
    order_ts TIMESTAMP,
    payment_method TEXT,
    items_value_inr NUMERIC(12,2),
    delivery_fee_inr NUMERIC(12,2),
    discount_inr NUMERIC(12,2),
    status TEXT
);

-- 2. Ad clicks: one row per click
CREATE TABLE IF NOT EXISTS mart.fact_ad_clicks (
    click_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    click_id TEXT UNIQUE NOT NULL,
    restaurant_key BIGINT REFERENCES mart.dim_restaurant(restaurant_key),
    customer_key BIGINT REFERENCES mart.dim_customer(customer_key),
    campaign_key BIGINT REFERENCES mart.dim_campaign(campaign_key),
    date_key INTEGER REFERENCES mart.dim_date(date_key),
    platform_key BIGINT REFERENCES mart.dim_platform(platform_key),
    click_ts TIMESTAMP,
    cost_inr NUMERIC(12,2)
);

-- 3. Ad impressions: one row per campaign per day
CREATE TABLE IF NOT EXISTS mart.fact_ad_impressions (
    impression_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    campaign_key BIGINT REFERENCES mart.dim_campaign(campaign_key),
    date_key INTEGER REFERENCES mart.dim_date(date_key),
    impressions BIGINT,
    viewable_impressions BIGINT,
    UNIQUE (campaign_key, date_key)
);

-- 4. Sessions: one row per city-date-platform-app-version
CREATE TABLE IF NOT EXISTS mart.fact_sessions (
    session_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    date_key INTEGER REFERENCES mart.dim_date(date_key),
    platform_key BIGINT REFERENCES mart.dim_platform(platform_key),
    city TEXT,
    app_version TEXT,
    sessions BIGINT
);

-- 5. Calendar: one row per city per day
CREATE TABLE IF NOT EXISTS mart.fact_calendar (
    calendar_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    date_key INTEGER REFERENCES mart.dim_date(date_key),
    city TEXT,
    rain_mm NUMERIC(8,2),
    is_festival BOOLEAN,
    festival_name TEXT,
    UNIQUE (date_key, city)
);
