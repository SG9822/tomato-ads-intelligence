-- RESTAURANTS: SOURCE STRUCTURE

SELECT
    column_name,
    data_type
FROM information_schema.columns
WHERE table_schema = 'raw'
  AND table_name = 'restaurants'
ORDER BY ordinal_position;

SELECT *
FROM raw.restaurants
LIMIT 10;

-- RESTAURANTS: MISSING VALUE ANALYSIS

SELECT
    COUNT(*) AS total_rows,

    COUNT(*) FILTER (
        WHERE restaurant_id IS NULL
        OR TRIM(restaurant_id) = ''
    ) AS missing_restaurant_id,

    COUNT(*) FILTER (
        WHERE name IS NULL OR TRIM(name) = ''
    ) AS missing_name,

    COUNT(*) FILTER (
        WHERE city IS NULL OR TRIM(city) = ''
    ) AS missing_city,

    COUNT(*) FILTER (
        WHERE cuisine IS NULL OR TRIM(cuisine) = ''
    ) AS missing_cuisine,

    COUNT(*) FILTER (
        WHERE rating IS NULL OR TRIM(rating) = ''
    ) AS missing_rating,

    COUNT(*) FILTER (
        WHERE avg_item_price IS NULL
        OR TRIM(avg_item_price) = ''
    ) AS missing_avg_item_price,

    COUNT(*) FILTER (
        WHERE onboarded_at IS NULL
        OR TRIM(onboarded_at) = ''
    ) AS missing_onboarded_at

FROM raw.restaurants;

SELECT
    restaurant_id,
    COUNT(*) AS occurrences
FROM raw.restaurants
GROUP BY restaurant_id
HAVING COUNT(*) > 1
ORDER BY occurrences DESC;

SELECT
    COUNT(*) FILTER (
        WHERE TRIM(rating) !~
        '^[0-9]+(\.[0-9]+)?$'
    ) AS invalid_rating,

    COUNT(*) FILTER (
        WHERE TRIM(avg_item_price) !~
        '^[0-9]+(\.[0-9]+)?$'
    ) AS invalid_avg_item_price,

    COUNT(*) FILTER (
        WHERE TRIM(onboarded_at) !~
        '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
    ) AS invalid_onboarded_date

FROM raw.restaurants;

SELECT
    MIN(rating::NUMERIC) AS minimum_rating,
    MAX(rating::NUMERIC) AS maximum_rating,

    MIN(avg_item_price::NUMERIC) AS minimum_price,
    MAX(avg_item_price::NUMERIC) AS maximum_price

FROM raw.restaurants
WHERE TRIM(rating) ~ '^[0-9]+(\.[0-9]+)?$'
  AND TRIM(avg_item_price) ~ '^[0-9]+(\.[0-9]+)?$';

 SELECT
    city,
    COUNT(*) AS restaurant_count
FROM raw.restaurants
GROUP BY city
ORDER BY restaurant_count DESC;

SELECT
    cuisine,
    COUNT(*) AS restaurant_count
FROM raw.restaurants
GROUP BY cuisine
ORDER BY restaurant_count DESC;


-- ==============================================
-- TOMATO ADS: STAGING RESTAURANTS
-- ==============================================

DROP TABLE IF EXISTS staging.restaurants;

CREATE TABLE staging.restaurants AS

SELECT
    TRIM(restaurant_id) AS restaurant_id,

    TRIM(name) AS name,

    CASE
        WHEN LOWER(TRIM(city)) IN ('bangalore', 'bengaluru')
            THEN 'Bengaluru'
        ELSE TRIM(city)
    END AS city,

    TRIM(cuisine) AS cuisine,

    TRIM(rating)::NUMERIC(2,1) AS rating,

    TRIM(avg_item_price)::NUMERIC(12,2)
        AS avg_item_price,

    TRIM(onboarded_at)::DATE AS onboarded_at

FROM raw.restaurants;

SELECT
    COUNT(*) AS total_restaurants,

    COUNT(DISTINCT restaurant_id) AS unique_restaurants,

    COUNT(*) FILTER (
        WHERE rating < 1 OR rating > 5
    ) AS invalid_ratings,

    COUNT(*) FILTER (
        WHERE avg_item_price <= 0
    ) AS invalid_prices,

    COUNT(*) FILTER (
        WHERE onboarded_at IS NULL
    ) AS missing_onboarding_dates

FROM staging.restaurants;

SELECT
    city,
    COUNT(*) AS restaurant_count
FROM raw.restaurants
GROUP BY city
ORDER BY restaurant_count DESC;