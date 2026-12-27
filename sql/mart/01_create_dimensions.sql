
-- 1. Date dimension
CREATE TABLE IF NOT EXISTS mart.dim_date (
    date_key INTEGER PRIMARY KEY,
    full_date DATE UNIQUE NOT NULL,
    year INTEGER,
    quarter INTEGER,
    month INTEGER,
    month_name TEXT,
    week_number INTEGER,
    day_of_week INTEGER,
    day_name TEXT
);

-- 2. Restaurant dimension
CREATE TABLE IF NOT EXISTS mart.dim_restaurant (
    restaurant_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    restaurant_id TEXT UNIQUE NOT NULL,
    restaurant_name TEXT,
    city TEXT,
    cuisine TEXT,
    rating NUMERIC(2,1),
    avg_item_price NUMERIC(12,2),
    onboarded_at DATE
);

-- 3. Campaign dimension
CREATE TABLE IF NOT EXISTS mart.dim_campaign (
    campaign_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    campaign_id TEXT UNIQUE NOT NULL,
    restaurant_id TEXT NOT NULL,
    objective TEXT,
    cpc_bid_inr NUMERIC(12,2),
    daily_budget_inr NUMERIC(12,2),
    start_date DATE,
    end_date DATE
);

-- 4. Customer dimension
CREATE TABLE IF NOT EXISTS mart.dim_customer (
    customer_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id TEXT UNIQUE NOT NULL
);

-- 5. Platform dimension
CREATE TABLE IF NOT EXISTS mart.dim_platform (
    platform_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    platform_name TEXT UNIQUE NOT NULL
);
