--- checking the first 10 values ---
SELECT *
FROM raw.orders
LIMIT 10;

--- checking the null values ---
SELECT
    COUNT(*) AS total_rows,

    COUNT(*) FILTER (
        WHERE order_id IS NULL OR TRIM(order_id) = ''
    ) AS missing_order_id,

    COUNT(*) FILTER (
        WHERE restaurant_id IS NULL OR TRIM(restaurant_id) = ''
    ) AS missing_restaurant_id,

    COUNT(*) FILTER (
        WHERE customer_id IS NULL OR TRIM(customer_id) = ''
    ) AS missing_customer_id,

    COUNT(*) FILTER (
        WHERE city IS NULL OR TRIM(city) = ''
    ) AS missing_city,

    COUNT(*) FILTER (
        WHERE order_ts IS NULL OR TRIM(order_ts) = ''
    ) AS missing_order_timestamp,

    COUNT(*) FILTER (
        WHERE items_value_inr IS NULL
           OR TRIM(items_value_inr) = ''
    ) AS missing_item_value

FROM raw.orders;

--- calculating the % of order status ---
SELECT
    LOWER(TRIM(status)) AS order_status,
    COUNT(*) AS total_orders,
    ROUND(
        COUNT(*) * 100.0 /
        SUM(COUNT(*)) OVER (),
        2
    ) AS percentage
FROM raw.orders
GROUP BY LOWER(TRIM(status))
ORDER BY total_orders DESC;

--- Investigate duplicate order IDs ---
SELECT
    COUNT(*) AS duplicated_order_ids,
    SUM(occurrences) AS rows_in_duplicate_groups,
    SUM(occurrences - 1) AS extra_duplicate_rows
FROM (
    SELECT
        order_id,
        COUNT(*) AS occurrences
    FROM raw.orders
    GROUP BY order_id
    HAVING COUNT(*) > 1
) duplicates;

SELECT
    order_id,
    COUNT(*) AS occurrences,
    COUNT(DISTINCT restaurant_id) AS restaurants,
    COUNT(DISTINCT order_ts) AS timestamps,
    COUNT(DISTINCT status) AS statuses
FROM raw.orders
GROUP BY order_id
HAVING COUNT(*) > 1
ORDER BY occurrences DESC
LIMIT 20;

---   ---
SELECT
    COUNT(*) AS duplicate_groups,
    SUM(row_count) AS rows_in_duplicate_groups,
    SUM(row_count - 1) AS extra_rows
FROM (
    SELECT
        order_id,
        restaurant_id,
        customer_id,
        city,
        order_ts,
        platform,
        app_version,
        payment_method,
        items_value_inr,
        delivery_fee_inr,
        discount_inr,
        status,
        COUNT(*) AS row_count
    FROM raw.orders
    GROUP BY
        order_id,
        restaurant_id,
        customer_id,
        city,
        order_ts,
        platform,
        app_version,
        payment_method,
        items_value_inr,
        delivery_fee_inr,
        discount_inr,
        status
    HAVING COUNT(*) > 1
) duplicates;


SELECT
    COUNT(*) FILTER (
        WHERE TRIM(order_ts) !~
        '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$'
    ) AS invalid_timestamp_format,

    COUNT(*) FILTER (
        WHERE TRIM(items_value_inr) !~
        '^-?[0-9]+(\.[0-9]+)?$'
    ) AS invalid_item_values,

    COUNT(*) FILTER (
        WHERE TRIM(delivery_fee_inr) !~
        '^-?[0-9]+(\.[0-9]+)?$'
    ) AS invalid_delivery_fees,

    COUNT(*) FILTER (
        WHERE TRIM(discount_inr) !~
        '^-?[0-9]+(\.[0-9]+)?$'
    ) AS invalid_discounts

FROM raw.orders;

===== STAGING.ORDERS =====

-- =====================================================
-- TOMATO ADS: STAGING ORDERS TRANSFORMATION
-- =====================================================

DROP TABLE IF EXISTS staging.orders;

CREATE TABLE staging.orders AS

WITH ranked_orders AS (

    SELECT
        order_id,
        restaurant_id,
        customer_id,
        city,
        order_ts,
        platform,
        app_version,
        payment_method,
        items_value_inr,
        delivery_fee_inr,
        discount_inr,
        status,

        COUNT(*) OVER (
            PARTITION BY order_id
        ) AS source_duplicate_count,

        ROW_NUMBER() OVER (
            PARTITION BY order_id
            ORDER BY
                CASE
                    WHEN NULLIF(TRIM(customer_id), '') IS NOT NULL
                    THEN 1 ELSE 0
                END DESC,

                CASE
                    WHEN LOWER(TRIM(city)) IN ('bengaluru', 'bangalore')
                    THEN 1 ELSE 0
                END DESC
        ) AS row_rank

    FROM raw.orders
),

cleaned_orders AS (

    SELECT
        order_id,
        restaurant_id,

        NULLIF(TRIM(customer_id), '') AS customer_id,

        CASE
            WHEN LOWER(TRIM(city)) IN ('bangalore', 'bengaluru')
                THEN 'Bengaluru'
            ELSE TRIM(city)
        END AS city,

        TRIM(order_ts)::TIMESTAMP AS order_ts,

        LOWER(TRIM(platform)) AS platform,
        TRIM(app_version) AS app_version,
        UPPER(TRIM(payment_method)) AS payment_method,

        TRIM(items_value_inr)::NUMERIC(12,2)
            AS items_value_inr,

        TRIM(delivery_fee_inr)::NUMERIC(12,2)
            AS delivery_fee_inr,

        TRIM(discount_inr)::NUMERIC(12,2)
            AS discount_inr,

        LOWER(TRIM(status)) AS status,

        source_duplicate_count,

        source_duplicate_count > 1 AS was_duplicated,

        NULLIF(TRIM(customer_id), '') IS NULL
            AS is_customer_id_missing

    FROM ranked_orders
    WHERE row_rank = 1
)

SELECT *
FROM cleaned_orders;

-- ==========================================
-- FINAL STAGING ORDERS VALIDATION
-- ==========================================

-- A. Date range

SELECT
    MIN(order_ts) AS first_order,
    MAX(order_ts) AS last_order
FROM staging.orders;


-- B. Status distribution

SELECT
    status,
    COUNT(*) AS total_orders,
    ROUND(
        COUNT(*) * 100.0 /
        SUM(COUNT(*)) OVER (),
        2
    ) AS percentage
FROM staging.orders
GROUP BY status
ORDER BY total_orders DESC;


-- C. Financial metrics by order status

SELECT
    status,
    COUNT(*) AS order_count,
    ROUND(SUM(items_value_inr), 2) AS item_value_total,
    ROUND(SUM(delivery_fee_inr), 2) AS delivery_fee_total,
    ROUND(SUM(discount_inr), 2) AS discount_total
FROM staging.orders
GROUP BY status
ORDER BY status;