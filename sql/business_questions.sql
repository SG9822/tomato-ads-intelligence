
-- =====================================================
-- TOMATO ADS INTELLIGENCE
-- 15 BUSINESS QUESTIONS
-- =====================================================

-- Q01. What is the total GMV?
-- Metric: Delivered item value

SELECT
    COUNT(*) AS delivered_orders,
    SUM(items_value_inr) AS total_gmv_inr,
    ROUND(SUM(items_value_inr) / 10000000, 2) AS total_gmv_crore
FROM mart.fact_orders
WHERE status = 'delivered';

-- Result:
-- Delivered orders: 766,975
-- Total GMV: INR 440,228,493
-- Total GMV: INR 44.02 Crore

-- =====================================================
-- Q02. How many restaurants ran Boost campaigns?
-- =====================================================

SELECT
    COUNT(DISTINCT restaurant_key) AS restaurants_with_boost
FROM mart.fact_ad_clicks;

-- Result:
-- Number of restaurants: 411


-- =====================================================
-- Q03. What is the overall CTR?
-- =====================================================

-- =====================================================
-- Q03. What is the overall CTR?
-- Definition: Total clicks / Total impressions * 100
-- =====================================================

WITH impression_totals AS (
    SELECT SUM(impressions) AS total_impressions
    FROM mart.fact_ad_impressions
),
click_totals AS (
    SELECT COUNT(*) AS total_clicks
    FROM mart.fact_ad_clicks
)
SELECT
    i.total_impressions,
    c.total_clicks,
    ROUND(
        c.total_clicks::NUMERIC
        / NULLIF(i.total_impressions, 0) * 100,
        2
    ) AS ctr_percentage
FROM impression_totals i
CROSS JOIN click_totals c;

-- Q03 Result:
-- Total impressions: 35,090,638
-- Total clicks: 804,876
-- Overall CTR: 2.29%

-- =====================================================
-- Q04. What percentage of ad clicks resulted in an order?
-- Attribution: Same customer + same restaurant
-- Delivered order within 7 days after click
-- =====================================================

WITH attributed_clicks AS (
    SELECT DISTINCT
        c.click_id
    FROM mart.fact_ad_clicks c
    JOIN mart.fact_orders o
        ON c.customer_key = o.customer_key
       AND c.restaurant_key = o.restaurant_key
       AND o.status = 'delivered'
       AND o.order_ts >= c.click_ts
       AND o.order_ts < c.click_ts + INTERVAL '7 days'
)
SELECT
    COUNT(*) AS total_clicks,
    (SELECT COUNT(*) FROM attributed_clicks) AS converted_clicks,
    ROUND(
        (SELECT COUNT(*) FROM attributed_clicks)::NUMERIC
        / NULLIF(COUNT(*), 0) * 100,
        2
    ) AS click_to_order_percentage
FROM mart.fact_ad_clicks;

-- Q04 Result:
-- Total clicks: 804,876
-- Converted clicks: 51,836
-- Click-to-order conversion: 6.44%
-- Attribution: Same customer, same restaurant, within 7 days

-- =====================================================
-- Q05. What is the total advertising spend?
-- Definition: Sum of cost per click
-- =====================================================

SELECT
    COUNT(*) AS total_paid_clicks,
    SUM(cost_inr) AS total_ad_spend_inr,
    ROUND(SUM(cost_inr) / 10000000, 2) AS total_ad_spend_crore,
    ROUND(AVG(cost_inr), 2) AS average_cost_per_click
FROM mart.fact_ad_clicks;

-- Q05 Result:
-- Total paid clicks: 804,876
-- Total ad spend: INR 7,774,394.02
-- Total ad spend: INR 0.78 Crore
-- Average CPC: INR 9.66

-- =====================================================
-- Q06. What is the attributed Sales ROAS?
-- Attribution: Same customer + restaurant, within 7 days
-- ROAS = Attributed Delivered GMV / Ad Spend
-- =====================================================

WITH attributed_orders AS (
    SELECT DISTINCT
        o.order_id,
        o.items_value_inr
    FROM mart.fact_ad_clicks c
    JOIN mart.fact_orders o
        ON c.customer_key = o.customer_key
       AND c.restaurant_key = o.restaurant_key
       AND o.status = 'delivered'
       AND o.order_ts >= c.click_ts
       AND o.order_ts < c.click_ts + INTERVAL '7 days'
),
ad_spend AS (
    SELECT SUM(cost_inr) AS total_ad_spend
    FROM mart.fact_ad_clicks
)
SELECT
    COUNT(*) AS attributed_orders,
    SUM(a.items_value_inr) AS attributed_gmv_inr,
    s.total_ad_spend,
    ROUND(
        SUM(a.items_value_inr) / NULLIF(s.total_ad_spend, 0),
        2
    ) AS sales_roas
FROM attributed_orders a
CROSS JOIN ad_spend s
GROUP BY s.total_ad_spend;

-- Q06 Result:
-- Attributed orders: 51,077
-- Attributed GMV: INR 29,439,562
-- Ad spend: INR 7,774,394.02
-- Sales ROAS: 3.79x

-- =====================================================
-- Q07. Which city has the highest CTR?
-- Definition: City-level clicks / impressions * 100
-- =====================================================

WITH city_impressions AS (
    SELECT
        r.city,
        SUM(i.impressions) AS total_impressions
    FROM mart.fact_ad_impressions i
    JOIN mart.dim_campaign c
        ON i.campaign_key = c.campaign_key
    JOIN mart.dim_restaurant r
        ON c.restaurant_id = r.restaurant_id
    GROUP BY r.city
),
city_clicks AS (
    SELECT
        r.city,
        COUNT(*) AS total_clicks
    FROM mart.fact_ad_clicks a
    JOIN mart.dim_restaurant r
        ON a.restaurant_key = r.restaurant_key
    GROUP BY r.city
)
SELECT
    i.city,
    i.total_impressions,
    COALESCE(c.total_clicks, 0) AS total_clicks,
    ROUND(
        COALESCE(c.total_clicks, 0)::NUMERIC
        / NULLIF(i.total_impressions, 0) * 100,
        2
    ) AS ctr_percentage
FROM city_impressions i
LEFT JOIN city_clicks c
    ON i.city = c.city
ORDER BY ctr_percentage DESC;

-- Q07 Result:
-- Highest CTR city: Ahmedabad
-- CTR: 3.33%
-- Lowest CTR city: Delhi
-- CTR: 1.82%

-- =====================================================
-- Q08. Which cuisine has the highest conversion rate?
-- Attribution: Same customer + restaurant, within 7 days
-- =====================================================

WITH cuisine_clicks AS (
    SELECT
        r.cuisine,
        COUNT(DISTINCT c.click_id) AS total_clicks
    FROM mart.fact_ad_clicks c
    JOIN mart.dim_restaurant r
        ON c.restaurant_key = r.restaurant_key
    GROUP BY r.cuisine
),
cuisine_conversions AS (
    SELECT
        r.cuisine,
        COUNT(DISTINCT c.click_id) AS converted_clicks
    FROM mart.fact_ad_clicks c
    JOIN mart.fact_orders o
        ON c.customer_key = o.customer_key
       AND c.restaurant_key = o.restaurant_key
       AND o.status = 'delivered'
       AND o.order_ts >= c.click_ts
       AND o.order_ts < c.click_ts + INTERVAL '7 days'
    JOIN mart.dim_restaurant r
        ON c.restaurant_key = r.restaurant_key
    GROUP BY r.cuisine
)
SELECT
    cc.cuisine,
    cc.total_clicks,
    COALESCE(cv.converted_clicks, 0) AS converted_clicks,
    ROUND(
        COALESCE(cv.converted_clicks, 0)::NUMERIC
        / NULLIF(cc.total_clicks, 0) * 100,
        2
    ) AS conversion_rate
FROM cuisine_clicks cc
LEFT JOIN cuisine_conversions cv
    ON cc.cuisine = cv.cuisine
ORDER BY conversion_rate DESC;

-- Q08 Result:
-- Highest converting cuisine: Pizza
-- Conversion rate: 7.30%
-- Lowest converting cuisine: Biryani
-- Conversion rate: 5.67%

-- =====================================================
-- Q09. What is AOV before and after Boost?
-- Population: Restaurants with Boost campaigns
-- =====================================================

WITH first_boost AS (
    SELECT
        restaurant_id,
        MIN(start_date) AS first_boost_date
    FROM mart.dim_campaign
    GROUP BY restaurant_id
),
aov_comparison AS (
    SELECT
        CASE
            WHEN o.order_ts::DATE < b.first_boost_date
                THEN 'Before Boost'
            ELSE 'After Boost'
        END AS period,
        COUNT(*) AS delivered_orders,
        SUM(o.items_value_inr) AS total_gmv
    FROM mart.fact_orders o
    JOIN mart.dim_restaurant r
        ON o.restaurant_key = r.restaurant_key
    JOIN first_boost b
        ON r.restaurant_id = b.restaurant_id
    WHERE o.status = 'delivered'
    GROUP BY 1
)
SELECT
    period,
    delivered_orders,
    total_gmv,
    ROUND(total_gmv / NULLIF(delivered_orders, 0), 2) AS aov
FROM aov_comparison
ORDER BY period;

-- Q09 Result:
-- Before Boost AOV: INR 583.56
-- After Boost AOV: INR 573.48
-- Absolute change: -INR 10.08
-- Percentage change: -1.73%

-- =====================================================
-- Q10. Which week had the lowest GMV in Kolkata?
-- Definition: Weekly delivered item-value GMV
-- =====================================================

SELECT
    DATE_TRUNC('week', d.full_date)::DATE AS week_start,
    (DATE_TRUNC('week', d.full_date) + INTERVAL '6 days')::DATE AS week_end,
    COUNT(*) AS delivered_orders,
    SUM(o.items_value_inr) AS weekly_gmv_inr
FROM mart.fact_orders o
JOIN mart.dim_restaurant r
    ON o.restaurant_key = r.restaurant_key
JOIN mart.dim_date d
    ON o.date_key = d.date_key
WHERE r.city = 'Kolkata'
  AND o.status = 'delivered'
GROUP BY DATE_TRUNC('week', d.full_date)
ORDER BY weekly_gmv_inr ASC
LIMIT 1;

-- Q10 Result:
-- Lowest GMV week in Kolkata: 24-Aug-2026 to 30-Aug-2026
-- Delivered orders: 2,704
-- Weekly GMV: INR 1,498,844

-- =====================================================
-- Q11. What are the cancellation and payment failure rates?
-- Cancellation rate = Cancelled orders / Total orders × 100
-- Payment failure rate = Payment-failed orders / Total orders × 100
-- Denominator: All order attempts
-- =====================================================

SELECT
    COUNT(*) AS total_orders,

    COUNT(*) FILTER (
        WHERE status = 'cancelled'
    ) AS cancelled_orders,

    ROUND(
        COUNT(*) FILTER (WHERE status = 'cancelled')::NUMERIC
        / COUNT(*) * 100,
        2
    ) AS cancellation_rate,

    COUNT(*) FILTER (
        WHERE status = 'payment_failed'
    ) AS payment_failed_orders,

    ROUND(
        COUNT(*) FILTER (WHERE status = 'payment_failed')::NUMERIC
        / COUNT(*) * 100,
        2
    ) AS payment_failure_rate

FROM mart.fact_orders;

-- Q11 Result:
-- Total order attempts: 811,935
-- Cancelled orders: 32,060 (3.95%)
-- Payment failed orders: 12,900 (1.59%)

-- =====================================================
-- Q12. Which restaurant has the highest ad spend?
-- Definition: Sum of advertising click costs
-- =====================================================

SELECT
    r.restaurant_id,
    r.restaurant_name,
    r.city,
    r.cuisine,
    COUNT(a.click_key) AS total_clicks,
    SUM(a.cost_inr) AS total_ad_spend_inr
FROM mart.fact_ad_clicks a
JOIN mart.dim_restaurant r
    ON a.restaurant_key = r.restaurant_key
GROUP BY
    r.restaurant_id,
    r.restaurant_name,
    r.city,
    r.cuisine
ORDER BY total_ad_spend_inr DESC
LIMIT 1;

-- Q12 Result:
-- Restaurant: Che Street Food Kitchen 93
-- Restaurant ID: RCHE093
-- City: Chennai
-- Cuisine: Street Food
-- Total clicks: 3,345
-- Total ad spend: ₹40,783.67

-- =====================================================================================
-- Q13. What percentage of total ad spend is contributed by the top 10% of restaurants?
-- =====================================================================================

WITH restaurant_spend AS (
    SELECT
        restaurant_key,
        SUM(cost_inr) AS ad_spend
    FROM mart.fact_ad_clicks
    GROUP BY restaurant_key
),
ranked_restaurants AS (
    SELECT
        restaurant_key,
        ad_spend,
        ROW_NUMBER() OVER (ORDER BY ad_spend DESC) AS spend_rank,
        COUNT(*) OVER () AS total_restaurants
    FROM restaurant_spend
),
top_10_percent AS (
    SELECT SUM(ad_spend) AS top_10_spend
    FROM ranked_restaurants
    WHERE spend_rank <= CEIL(total_restaurants * 0.10)
),
overall_spend AS (
    SELECT SUM(ad_spend) AS total_spend
    FROM restaurant_spend
)
SELECT
    t.top_10_spend,
    o.total_spend,
    ROUND(
        t.top_10_spend / NULLIF(o.total_spend, 0) * 100,
        2
    ) AS top_10_percent_spend_share
FROM top_10_percent t
CROSS JOIN overall_spend o;


-- Top 10% restaurants' ad spend: ₹14,97,052.76
-- Total ad spend: ₹77,74,394.02
-- Share of total ad spend: 19.26%

-- ====================================================
-- Q14. Percentage change in GMV: Week 21 vs Week 20
-- Week 1 starts on 6 April 2026 (dataset start date).
-- GMV = delivered orders' item value.
-- ====================================================

WITH weekly_gmv AS (
    SELECT
        FLOOR(
            (f.order_ts::DATE - DATE '2026-04-06') / 7
        ) + 1 AS dataset_week,
        SUM(f.items_value_inr) AS gmv
    FROM mart.fact_orders f
    WHERE f.status = 'delivered'
      AND f.order_ts::DATE >= DATE '2026-04-06'
    GROUP BY 1
),
week_comparison AS (
    SELECT
        MAX(gmv) FILTER (WHERE dataset_week = 20) AS week_20_gmv,
        MAX(gmv) FILTER (WHERE dataset_week = 21) AS week_21_gmv
    FROM weekly_gmv
)
SELECT
    week_20_gmv,
    week_21_gmv,
    ROUND(
        (week_21_gmv - week_20_gmv)
        / NULLIF(week_20_gmv, 0) * 100,
        2
    ) AS gmv_percentage_change
FROM week_comparison;

-- Q14 Result:
-- Week 20 GMV: ₹1,72,49,386
-- Week 21 GMV: ₹1,73,64,122
-- GMV change: +0.67%

-- ======================================================
-- Q15. Distinct customers who clicked and then ordered
-- Attribution: same customer + same restaurant,
-- delivered order within 7 days after the click.
-- ======================================================

SELECT
    COUNT(DISTINCT c.customer_key) AS distinct_converted_customers
FROM mart.fact_ad_clicks c
JOIN mart.fact_orders o
    ON c.customer_key = o.customer_key
   AND c.restaurant_key = o.restaurant_key
WHERE c.customer_key IS NOT NULL
  AND o.status = 'delivered'
  AND o.order_ts >= c.click_ts
  AND o.order_ts < c.click_ts + INTERVAL '7 days';

  -- Q15 Result:
  -- 39,926 distinct customers