-- =====================================================
-- M3: INCREMENTALITY ANALYSIS
-- STEP 1: TREATMENT AND CONTROL GROUP DISTRIBUTION
-- =====================================================

SELECT
    r.city,

    COUNT(DISTINCT r.restaurant_id) AS total_restaurants,

    COUNT(DISTINCT c.restaurant_id) AS restaurants_with_boost,

    COUNT(DISTINCT r.restaurant_id)
        - COUNT(DISTINCT c.restaurant_id) AS restaurants_without_boost,

    ROUND(
        COUNT(DISTINCT c.restaurant_id)::NUMERIC
        / NULLIF(COUNT(DISTINCT r.restaurant_id), 0) * 100,
        2
    ) AS boost_adoption_percentage

FROM mart.dim_restaurant r

LEFT JOIN mart.dim_campaign c
    ON r.restaurant_id = c.restaurant_id

GROUP BY r.city
ORDER BY r.city;

-- =====================================================
-- STEP 1: BOOST ADOPTION BY CITY
-- =====================================================

-- QUERY:
-- [SQL query goes here]

-- RESULT:
-- Total restaurants: 1,080
-- Restaurants with Boost: 411
-- Overall adoption: 38.06%
-- Highest adoption: Jaipur (44.17%)
-- Lowest adoption: Pune (34.17%)

-- BUSINESS INTERPRETATION:
-- Boost adoption varies across cities.
-- Both Boost and non-Boost restaurants exist in every city.
-- Restaurant self-selection may introduce selection bias.


-- STEP 2: WEEKLY GMV TRENDS BY CITY ROLLOUT GROUP
-- Purpose: Check pre-launch parallel trends and observe post-launch movement.

SELECT
    CASE
        WHEN r.city IN ('Bengaluru', 'Hyderabad', 'Pune', 'Chennai')
            THEN 'Early Launch'
        ELSE 'Later Launch'
    END AS rollout_group,

    d.full_date - (EXTRACT(ISODOW FROM d.full_date)::INT - 1)
        AS week_start,

    COUNT(DISTINCT r.city) AS cities,
    SUM(o.items_value_inr) AS delivered_gmv,
    COUNT(DISTINCT o.order_id) AS delivered_orders,

    ROUND(
        SUM(o.items_value_inr)::NUMERIC
        / (COUNT(DISTINCT r.city) * 120),
        2
    ) AS weekly_gmv_per_restaurant,

    ROUND(
        SUM(o.items_value_inr)::NUMERIC
        / NULLIF(COUNT(DISTINCT o.order_id), 0),
        2
    ) AS aov

FROM mart.fact_orders o
JOIN mart.dim_restaurant r
    ON o.restaurant_key = r.restaurant_key
JOIN mart.dim_date d
    ON o.date_key = d.date_key

WHERE o.status = 'delivered'
  AND d.full_date BETWEEN DATE '2026-04-06'
                      AND DATE '2026-07-26'

GROUP BY
    rollout_group,
    week_start

ORDER BY
    week_start,
    rollout_group;

-- RESULT:
-- Pre-launch weekly GMV per restaurant:
-- Early Launch: ₹15,179.95 to ₹15,569.69
-- Later Launch: ₹14,944.17 to ₹15,321.79
--
-- Post-launch weekly GMV per restaurant:
-- Early Launch: ₹15,592.79 to ₹16,086.85
-- Later Launch: ₹15,366.13 to ₹15,686.27
--
-- INTERPRETATION:
-- Both groups show broadly similar pre-launch movement,
-- although their GMV levels differ.
-- Early-launch cities show higher weekly GMV after launch.
-- This is descriptive evidence only, not proof of incrementality.
-- A more formal pre-trend check is required before interpreting DiD.


-- STEP 3: PRE-LAUNCH PARALLEL-TRENDS CHECK

WITH weekly_gmv AS (
    SELECT
        CASE
            WHEN r.city IN ('Bengaluru', 'Hyderabad', 'Pune', 'Chennai')
                THEN 'Early Launch'
            ELSE 'Later Launch'
        END AS rollout_group,

        d.full_date - (EXTRACT(ISODOW FROM d.full_date)::INT - 1)
            AS week_start,

        SUM(o.items_value_inr)::NUMERIC
            / (COUNT(DISTINCT r.city) * 120)
            AS weekly_gmv_per_restaurant

    FROM mart.fact_orders o
    JOIN mart.dim_restaurant r
        ON o.restaurant_key = r.restaurant_key
    JOIN mart.dim_date d
        ON o.date_key = d.date_key

    WHERE o.status = 'delivered'
      AND d.full_date BETWEEN DATE '2026-04-06'
                          AND DATE '2026-05-31'

    GROUP BY rollout_group, week_start
),

trend AS (
    SELECT
        rollout_group,
        REGR_SLOPE(
            weekly_gmv_per_restaurant::DOUBLE PRECISION,
            ((week_start - DATE '2026-04-06') / 7)::DOUBLE PRECISION
        ) AS weekly_gmv_trend
    FROM weekly_gmv
    GROUP BY rollout_group
)

SELECT
    rollout_group,
    ROUND(weekly_gmv_trend::NUMERIC, 2)
        AS average_weekly_gmv_change
FROM trend
ORDER BY rollout_group;

-- RESULT:
-- Early Launch pre-period weekly GMV trend: ₹29.60
-- Later Launch pre-period weekly GMV trend: ₹4.24
-- Difference in weekly trends: ₹25.36
--
-- INTERPRETATION:
-- Early-launch cities were already growing faster before Boost.
-- The parallel-trends assumption is questionable.
-- A simple Difference-in-Differences estimate may be biased.
-- This limitation must be disclosed in the final report.



-- =====================================================
-- M3: INCREMENTALITY ANALYSIS
-- STEP 4: INITIAL DIFFERENCE-IN-DIFFERENCES ESTIMATE
-- =====================================================

WITH weekly_gmv AS (
    SELECT
        CASE
            WHEN r.city IN ('Bengaluru', 'Hyderabad', 'Pune', 'Chennai')
                THEN 'Early Launch'
            ELSE 'Later Launch'
        END AS rollout_group,

        CASE
            WHEN d.full_date < DATE '2026-06-01' THEN 'Pre'
            ELSE 'Post'
        END AS period,

        SUM(o.items_value_inr)::NUMERIC
            / (COUNT(DISTINCT r.city) * 120)
            AS gmv_per_restaurant

    FROM mart.fact_orders o
    JOIN mart.dim_restaurant r
        ON o.restaurant_key = r.restaurant_key
    JOIN mart.dim_date d
        ON o.date_key = d.date_key

    WHERE o.status = 'delivered'
      AND d.full_date BETWEEN DATE '2026-04-06'
                          AND DATE '2026-07-26'

    GROUP BY rollout_group, period
),

averages AS (
    SELECT
        rollout_group,
        period,
        AVG(gmv_per_restaurant) AS avg_weekly_gmv_per_restaurant
    FROM weekly_gmv
    GROUP BY rollout_group, period
),

pivoted AS (
    SELECT
        rollout_group,

        MAX(avg_weekly_gmv_per_restaurant)
            FILTER (WHERE period = 'Pre') AS pre_gmv,

        MAX(avg_weekly_gmv_per_restaurant)
            FILTER (WHERE period = 'Post') AS post_gmv

    FROM averages
    GROUP BY rollout_group
)

SELECT
    rollout_group,

    ROUND(pre_gmv, 2) AS pre_gmv,

    ROUND(post_gmv, 2) AS post_gmv,

    ROUND(post_gmv - pre_gmv, 2) AS change_in_gmv,

    ROUND(
        (post_gmv - pre_gmv)
        - MAX(post_gmv - pre_gmv)
            FILTER (WHERE rollout_group = 'Later Launch')
              OVER (),
        2
    ) AS did_estimate

FROM pivoted
ORDER BY rollout_group;


-- =====================================================
-- STEP 4: ACTUAL RESULTS
-- =====================================================

-- Early Launch:
-- Pre-period GMV per restaurant: ₹122,873.13
-- Post-period GMV per restaurant: ₹127,033.62
-- Change: +₹4,160.49

-- Later Launch:
-- Pre-period GMV per restaurant: ₹121,604.72
-- Post-period GMV per restaurant: ₹123,843.65
-- Change: +₹2,238.93

-- Initial DiD estimate: +₹1,921.56


-- =====================================================
-- STEP 4: INTERPRETATION AND CORRECTION
-- =====================================================

-- The DiD estimate represents the difference in the
-- cumulative GMV change per restaurant across the
-- respective pre-period and post-period.

-- It is NOT a weekly incremental GMV estimate.

-- The early-launch group experienced a larger GMV increase
-- than the later-launch comparison group.

-- However, the pre-launch trends differed between groups.
-- Therefore, the parallel-trends assumption is questionable.

-- The ₹1,921.56 estimate must NOT be presented as
-- confirmed causal incremental GMV.

-- CONCLUSION:
-- This is an initial, unadjusted Difference-in-Differences
-- estimate associated with the early city rollout.



-- STEP 5: BOOST VS NON-BOOST RESTAURANT PERFORMANCE

WITH restaurant_gmv AS (
    SELECT
        r.restaurant_id,
        r.city,

        CASE
            WHEN EXISTS (
                SELECT 1
                FROM mart.dim_campaign c
                WHERE c.restaurant_id = r.restaurant_id
            )
            THEN 'Boost'
            ELSE 'Non-Boost'
        END AS boost_status,

        COALESCE(
            SUM(o.items_value_inr) FILTER (
                WHERE d.full_date BETWEEN DATE '2026-04-06'
                                      AND DATE '2026-05-31'
            ), 0
        ) AS pre_gmv,

        COALESCE(
            SUM(o.items_value_inr) FILTER (
                WHERE d.full_date BETWEEN DATE '2026-06-01'
                                      AND DATE '2026-07-26'
            ), 0
        ) AS post_gmv

    FROM mart.dim_restaurant r

    LEFT JOIN mart.fact_orders o
        ON r.restaurant_key = o.restaurant_key
       AND o.status = 'delivered'

    LEFT JOIN mart.dim_date d
        ON o.date_key = d.date_key

    GROUP BY r.restaurant_id, r.city
)

SELECT
    city,
    boost_status,
    COUNT(*) AS restaurants,

    ROUND(AVG(pre_gmv), 2) AS avg_pre_gmv,

    ROUND(AVG(post_gmv), 2) AS avg_post_gmv,

    ROUND(AVG(post_gmv - pre_gmv), 2) AS avg_gmv_change

FROM restaurant_gmv

GROUP BY city, boost_status

ORDER BY city, boost_status;

-- RESULT:
-- Boost restaurants showed positive GMV growth in 8 of 9 cities.
-- Non-Boost restaurants showed positive GMV growth in 5 of 9 cities.
-- Boost restaurants had higher pre-period GMV in all 9 cities.
--
-- Strong Boost-group GMV increases:
-- Kolkata:   +₹12,526.74
-- Bengaluru: +₹11,967.45
-- Pune:      +₹10,520.78
-- Chennai:   +₹10,001.50
--
-- INTERPRETATION:
-- Restaurants with Boost campaign records generally had stronger
-- GMV performance than restaurants without campaign records.
-- However, Boost restaurants were already generating higher GMV
-- before the post-period.
--
-- This indicates potential selection bias:
-- restaurants choosing Boost may already have stronger sales.
-- These descriptive results do not establish causal incrementality.
--
-- IMPORTANT:
-- Boost status is based on whether a restaurant has any campaign
-- record, not whether its campaign was active during each period.
-- Actual campaign start dates must be checked before interpreting
-- these comparisons as advertising effects.

-- =====================================================
-- STEP 6: ACTUAL CAMPAIGN START DATES BY CITY
-- =====================================================

SELECT
    r.city,

    COUNT(DISTINCT r.restaurant_id) AS restaurants_with_campaigns,

    COUNT(DISTINCT c.restaurant_id)
        FILTER (WHERE c.start_date < DATE '2026-06-01')
        AS campaigns_started_before_june,

    COUNT(DISTINCT c.restaurant_id)
        FILTER (
            WHERE c.start_date BETWEEN DATE '2026-06-01'
                                   AND DATE '2026-07-26'
        ) AS campaigns_started_during_comparison,

    COUNT(DISTINCT c.restaurant_id)
        FILTER (WHERE c.start_date >= DATE '2026-07-27')
        AS campaigns_started_after_july_26,

    MIN(c.start_date) AS first_campaign_start,
    MAX(c.start_date) AS last_campaign_start

FROM mart.dim_restaurant r
JOIN mart.dim_campaign c
    ON r.restaurant_id = c.restaurant_id

GROUP BY r.city
ORDER BY r.city;

-- RESULT:
-- Total restaurants with campaign records: 411
-- Early-launch campaign restaurants: 173
-- Later-launch campaign restaurants: 238
--
-- Early-launch cities:
-- Bengaluru, Chennai, Hyderabad and Pune.
-- Campaign start dates: 1 June 2026.
--
-- Later-launch cities:
-- Ahmedabad, Delhi, Jaipur and Kolkata.
-- Campaign start dates: 27 July 2026.
-- Mumbai campaign start dates: 28 July 2026.
--
-- INTERPRETATION:
-- Actual campaign start dates are consistent with the
-- documented city rollout schedule, with Mumbai starting
-- one day later.
-- This supports our rollout-group classification.

-- =====================================================
-- STEP 7: CAMPAIGN DURATION VALIDATION
-- =====================================================

SELECT
    r.city,
    COUNT(*) AS campaign_count,
    MIN(c.start_date) AS earliest_start_date,
    MAX(c.start_date) AS latest_start_date,
    MIN(c.end_date) AS earliest_end_date,
    MAX(c.end_date) AS latest_end_date,

    ROUND(
        AVG(c.end_date - c.start_date + 1),
        2
    ) AS average_campaign_duration_days

FROM mart.dim_campaign c
JOIN mart.dim_restaurant r
    ON c.restaurant_id = r.restaurant_id

GROUP BY r.city
ORDER BY r.city;

-- RESULT:
-- Early-launch average campaign durations:
-- Bengaluru: 102.10 days
-- Chennai:    98.24 days
-- Hyderabad:  94.59 days
-- Pune:       96.22 days
--
-- Later-launch average campaign durations:
-- Ahmedabad: 56.98 days
-- Delhi:     57.25 days
-- Jaipur:    58.13 days
-- Kolkata:   56.19 days
-- Mumbai:    57.71 days
--
-- INTERPRETATION:
-- Campaign duration varies across cities and restaurants.
-- Some early-launch campaigns ended before 26 July.
-- Therefore, the Step 4 estimate represents the effect
-- associated with early city rollout, not continuous
-- individual restaurant campaign exposure.

-- =====================================================
-- STEP 8: WEEKLY ACTIVE CAMPAIGN COVERAGE
-- =====================================================

WITH weeks AS (
    SELECT
        full_date - (EXTRACT(ISODOW FROM full_date)::INT - 1)
            AS week_start,
        MAX(full_date) AS week_end
    FROM mart.dim_date
    WHERE full_date BETWEEN DATE '2026-06-01'
                        AND DATE '2026-07-26'
    GROUP BY
        full_date - (EXTRACT(ISODOW FROM full_date)::INT - 1)
),

campaign_coverage AS (
    SELECT
        r.city,
        w.week_start,
        w.week_end,

        COUNT(DISTINCT c.restaurant_id)
            AS active_campaign_restaurants

    FROM weeks w
    CROSS JOIN mart.dim_restaurant r

    LEFT JOIN mart.dim_campaign c
        ON c.restaurant_id = r.restaurant_id
       AND c.start_date <= w.week_end
       AND c.end_date >= w.week_start

    GROUP BY
        r.city,
        w.week_start,
        w.week_end
)

SELECT
    city,
    week_start,
    week_end,
    active_campaign_restaurants,
    120 AS total_restaurants,

    ROUND(
        active_campaign_restaurants::NUMERIC / 120 * 100,
        2
    ) AS active_campaign_coverage_percentage

FROM campaign_coverage
ORDER BY week_start, city;

-- RESULT:
-- Later-launch cities had zero active campaigns during
-- 1 June to 26 July 2026.
--
-- Early-launch cities:
-- Campaign coverage increased during the first three weeks.
-- Coverage peaked during 15-21 June.
--
-- Maximum observed weekly coverage:
-- Bengaluru: 35.00%
-- Chennai:  38.33%
-- Hyderabad: 36.67%
-- Pune:     34.17%
--
-- Coverage declined slightly towards the end of July.
--
-- INTERPRETATION:
-- Campaign adoption was gradual rather than immediate.
-- Not all restaurants in early-launch cities participated.
-- Campaign exposure varied across restaurants and weeks.
-- Later-launch cities remained untreated during this period.
--
-- LIMITATION:
-- A restaurant is counted as active if its campaign overlaps
-- at least one day of the week. This does not measure the
-- exact number of active campaign days.

-- =====================================================
-- STEP 9: RESTAURANT-DAY CAMPAIGN EXPOSURE
-- =====================================================

WITH daily_exposure AS (
    SELECT
        r.city,
        r.restaurant_id,
        d.full_date,

        CASE
            WHEN c.restaurant_id IS NOT NULL THEN 1
            ELSE 0
        END AS campaign_active

    FROM mart.dim_restaurant r

    CROSS JOIN mart.dim_date d

    LEFT JOIN mart.dim_campaign c
        ON c.restaurant_id = r.restaurant_id
       AND c.start_date <= d.full_date
       AND c.end_date >= d.full_date

    WHERE d.full_date BETWEEN DATE '2026-06-01'
                          AND DATE '2026-07-26'
)

SELECT
    city,

    COUNT(DISTINCT restaurant_id) AS total_restaurants,

    SUM(campaign_active) AS active_restaurant_days,

    COUNT(*) AS possible_restaurant_days,

    ROUND(
        SUM(campaign_active)::NUMERIC
        / NULLIF(COUNT(*), 0) * 100,
        2
    ) AS restaurant_day_exposure_percentage,

    ROUND(
        SUM(campaign_active)::NUMERIC
        / NULLIF(COUNT(DISTINCT restaurant_id), 0),
        2
    ) AS avg_active_days_per_restaurant

FROM daily_exposure

GROUP BY city
ORDER BY city;

-- RESULT:
-- Analysis period: 1 June to 26 July 2026 (56 days).
-- Possible restaurant-days per city: 120 * 56 = 6,720.
--
-- Active restaurant-days:
-- Bengaluru: 1,825 (27.16%)
-- Chennai:   2,029 (30.19%)
-- Hyderabad: 1,913 (28.47%)
-- Pune:      1,805 (26.86%)
--
-- Later-launch cities: zero active restaurant-days.
--
-- INTERPRETATION:
-- Chennai had the highest campaign exposure.
-- Pune had the lowest exposure among early-launch cities.
-- Average exposure across all restaurants ranged from
-- 15.04 to 16.91 days in early-launch cities.
-- Later-launch cities remained untreated during this period.
--
-- LIMITATION:
-- Exposure is measured using campaign-active calendar days.
-- It does not measure clicks, impressions or actual ad engagement.


-- CHECK OVERLAPPING CAMPAIGNS PER RESTAURANT

SELECT
    c1.restaurant_id,
    COUNT(*) AS overlapping_campaign_pairs

FROM mart.dim_campaign c1

JOIN mart.dim_campaign c2
    ON c1.restaurant_id = c2.restaurant_id
   AND c1.campaign_id < c2.campaign_id
   AND c1.start_date <= c2.end_date
   AND c2.start_date <= c1.end_date

GROUP BY c1.restaurant_id
ORDER BY overlapping_campaign_pairs DESC;

-- VALIDATION RESULT:
-- The overlapping campaign query returned zero rows.
--
-- INTERPRETATION:
-- No overlapping campaign date ranges were found
-- for the same restaurant.
-- Therefore, restaurant-day exposure is not
-- double-counted due to overlapping campaigns.
-- Step 9 exposure figures pass this validation.

-- =====================================================
-- IMPROVEMENT 1: BOOST VS NON-BOOST PRE-TREND CHECK
-- =====================================================
-- Check pre-launch GMV trends for Boost vs non-Boost restaurants
-- Early-launch cities only; pre-period: 6 Apr to 31 May 2026.
-- Boost status is based on whether the restaurant has a campaign record.
-- Includes all restaurants, including those with zero delivered GMV.

WITH weeks AS (
    SELECT generate_series(
        DATE '2026-04-06',
        DATE '2026-05-25',
        INTERVAL '7 days'
    )::date AS week_start
),

early_city_restaurants AS (
    SELECT
        r.restaurant_key,
        r.restaurant_id,
        r.city,
        CASE
            WHEN c.restaurant_id IS NOT NULL THEN 'Boost'
            ELSE 'Non-Boost'
        END AS boost_group
    FROM mart.dim_restaurant r
    LEFT JOIN (
        SELECT DISTINCT restaurant_id
        FROM mart.dim_campaign
    ) c
        ON r.restaurant_id = c.restaurant_id
    WHERE r.city IN (
        'Bengaluru',
        'Chennai',
        'Hyderabad',
        'Pune'
    )
),

restaurant_week_grid AS (
    SELECT
        r.restaurant_key,
        r.restaurant_id,
        r.boost_group,
        w.week_start
    FROM early_city_restaurants r
    CROSS JOIN weeks w
),

weekly_gmv AS (
    SELECT
        restaurant_key,
        DATE_TRUNC('week', d.full_date)::date AS week_start,
        SUM(o.items_value_inr) AS weekly_gmv
    FROM mart.fact_orders o
    JOIN mart.dim_date d
        ON o.date_key = d.date_key
    WHERE
        o.status = 'delivered'
        AND d.full_date BETWEEN DATE '2026-04-06'
                            AND DATE '2026-05-31'
    GROUP BY
        restaurant_key,
        DATE_TRUNC('week', d.full_date)::date
)

SELECT
    g.week_start,
    g.boost_group,
    COUNT(*) AS restaurant_count,
    ROUND(
        AVG(COALESCE(w.weekly_gmv, 0))::numeric,
        2
    ) AS avg_weekly_gmv_per_restaurant
FROM restaurant_week_grid g
LEFT JOIN weekly_gmv w
    ON g.restaurant_key = w.restaurant_key
    AND g.week_start = w.week_start
GROUP BY
    g.week_start,
    g.boost_group
ORDER BY
    g.week_start,
    g.boost_group;

-- IMPROVEMENT 1 - PRE-TREND CHECK CONCLUSION
--
-- Early-launch cities contain 173 Boost and 307 Non-Boost restaurants.
-- Both groups had consistently positive delivered GMV throughout
-- the eight pre-launch weeks.
--
-- Approximate weekly trend slope:
-- Boost:     +₹78.94 per restaurant per week
-- Non-Boost: +₹1.80 per restaurant per week
--
-- Boost restaurants had higher GMV and a stronger upward pre-launch
-- trend. This raises concerns about the parallel-trends assumption.
--
-- Therefore, the basic DiD estimate should be treated as an
-- association, not definitive causal evidence of Boost impact.


-- M3 IMPROVEMENT 2:
-- Prepare balanced restaurant-week panel for Two-Way Fixed Effects.
-- Early-launch cities only.
-- Pre-period: 6 Apr to 31 May 2026.
-- Post-period: 1 Jun to 26 Jul 2026.

WITH weeks AS (
    SELECT
        generate_series(
            DATE '2026-04-06',
            DATE '2026-07-20',
            INTERVAL '7 days'
        )::date AS week_start
),

early_city_restaurants AS (
    SELECT
        r.restaurant_key,
        r.restaurant_id,
        r.city,
        CASE
            WHEN c.restaurant_id IS NOT NULL THEN 1
            ELSE 0
        END AS boost_group
    FROM mart.dim_restaurant r
    LEFT JOIN (
        SELECT DISTINCT restaurant_id
        FROM mart.dim_campaign
    ) c
        ON r.restaurant_id = c.restaurant_id
    WHERE r.city IN (
        'Bengaluru',
        'Chennai',
        'Hyderabad',
        'Pune'
    )
),

restaurant_week_grid AS (
    SELECT
        r.restaurant_key,
        r.restaurant_id,
        r.city,
        r.boost_group,
        w.week_start,
        CASE
            WHEN w.week_start >= DATE '2026-06-01' THEN 1
            ELSE 0
        END AS post_period
    FROM early_city_restaurants r
    CROSS JOIN weeks w
),

weekly_gmv AS (
    SELECT
        o.restaurant_key,
        DATE_TRUNC('week', d.full_date)::date AS week_start,
        SUM(o.items_value_inr) AS weekly_gmv
    FROM mart.fact_orders o
    JOIN mart.dim_date d
        ON o.date_key = d.date_key
    WHERE
        o.status = 'delivered'
        AND d.full_date BETWEEN DATE '2026-04-06'
                            AND DATE '2026-07-26'
    GROUP BY
        o.restaurant_key,
        DATE_TRUNC('week', d.full_date)::date
)

SELECT
    g.restaurant_key,
    g.restaurant_id,
    g.city,
    g.week_start,
    g.boost_group,
    g.post_period,
    g.boost_group * g.post_period AS boost_post,
    COALESCE(w.weekly_gmv, 0) AS weekly_gmv
FROM restaurant_week_grid g
LEFT JOIN weekly_gmv w
    ON g.restaurant_key = w.restaurant_key
    AND g.week_start = w.week_start
ORDER BY
    g.restaurant_id,
    g.week_start;


-- =====================================================
-- FINAL ANALYSIS
-- WITHIN-CITY RESTAURANT-LEVEL COMPARISON
-- =====================================================

WITH restaurant_gmv AS (
    SELECT
        r.city,
        r.restaurant_id,

        CASE
            WHEN EXISTS (
                SELECT 1
                FROM mart.dim_campaign c
                WHERE c.restaurant_id = r.restaurant_id
            )
            THEN 'Boost'
            ELSE 'Non-Boost'
        END AS boost_status,

        COALESCE(
            SUM(o.items_value_inr) FILTER (
                WHERE d.full_date BETWEEN DATE '2026-04-06'
                                      AND DATE '2026-05-31'
            ), 0
        ) AS pre_gmv,

        COALESCE(
            SUM(o.items_value_inr) FILTER (
                WHERE d.full_date BETWEEN DATE '2026-06-01'
                                      AND DATE '2026-07-26'
            ), 0
        ) AS post_gmv

    FROM mart.dim_restaurant r

    LEFT JOIN mart.fact_orders o
        ON r.restaurant_key = o.restaurant_key
       AND o.status = 'delivered'

    LEFT JOIN mart.dim_date d
        ON o.date_key = d.date_key

    WHERE r.city IN (
        'Bengaluru',
        'Chennai',
        'Hyderabad',
        'Pune'
    )

    GROUP BY r.city, r.restaurant_id
),

city_comparison AS (
    SELECT
        city,

        AVG(post_gmv - pre_gmv) FILTER (
            WHERE boost_status = 'Boost'
        ) AS boost_change,

        AVG(post_gmv - pre_gmv) FILTER (
            WHERE boost_status = 'Non-Boost'
        ) AS non_boost_change

    FROM restaurant_gmv
    GROUP BY city
)

SELECT
    city,

    ROUND(boost_change, 2) AS boost_avg_gmv_change,

    ROUND(non_boost_change, 2) AS non_boost_avg_gmv_change,

    ROUND(
        boost_change - non_boost_change,
        2
    ) AS within_city_did_estimate

FROM city_comparison
ORDER BY city;

-- FINAL WITHIN-CITY COMPARISON: INTERPRETATION CORRECTION
--
-- Average of four city-level differences: ₹9,462.87.
-- This is an unweighted average of city-level GMV changes
-- per restaurant over the 56-day comparison period.
--
-- It is NOT a pooled estimate and NOT proven incremental GMV.
-- Restaurant self-selection may introduce bias.

DROP TABLE IF EXISTS mart.m3_restaurant_week_panel;

CREATE TABLE mart.m3_restaurant_week_panel AS

WITH weeks AS (
    SELECT generate_series(
        DATE '2026-04-06',
        DATE '2026-07-20',
        INTERVAL '7 days'
    )::date AS week_start
),

early_city_restaurants AS (
    SELECT
        r.restaurant_key,
        r.restaurant_id,
        r.city,
        CASE
            WHEN c.restaurant_id IS NOT NULL THEN 1
            ELSE 0
        END AS boost_group
    FROM mart.dim_restaurant r
    LEFT JOIN (
        SELECT DISTINCT restaurant_id
        FROM mart.dim_campaign
    ) c
        ON r.restaurant_id = c.restaurant_id
    WHERE r.city IN (
        'Bengaluru', 'Chennai', 'Hyderabad', 'Pune'
    )
),

restaurant_week_grid AS (
    SELECT
        r.restaurant_key,
        r.restaurant_id,
        r.city,
        r.boost_group,
        w.week_start,
        CASE
            WHEN w.week_start >= DATE '2026-06-01' THEN 1
            ELSE 0
        END AS post_period
    FROM early_city_restaurants r
    CROSS JOIN weeks w
),

weekly_gmv AS (
    SELECT
        o.restaurant_key,
        DATE_TRUNC('week', d.full_date)::date AS week_start,
        SUM(o.items_value_inr) AS weekly_gmv
    FROM mart.fact_orders o
    JOIN mart.dim_date d
        ON o.date_key = d.date_key
    WHERE o.status = 'delivered'
      AND d.full_date BETWEEN DATE '2026-04-06'
                          AND DATE '2026-07-26'
    GROUP BY
        o.restaurant_key,
        DATE_TRUNC('week', d.full_date)::date
)

SELECT
    g.restaurant_key,
    g.restaurant_id,
    g.city,
    g.week_start,
    g.boost_group,
    g.post_period,
    g.boost_group * g.post_period AS boost_post,
    COALESCE(w.weekly_gmv, 0) AS weekly_gmv
FROM restaurant_week_grid g
LEFT JOIN weekly_gmv w
    ON g.restaurant_key = w.restaurant_key
   AND g.week_start = w.week_start;

-- =====================================================
-- M3: FINAL EXECUTIVE CONCLUSION
-- =====================================================

-- BUSINESS QUESTION:
-- Did Tomato Ads Boost generate additional GMV
-- for participating restaurants?

-- KEY FINDINGS:
-- 1. 411 out of 1,080 restaurants adopted Boost (38.06%).
-- 2. Early-launch cities showed a higher initial GMV increase.
-- 3. Initial city-level DiD estimate:
--    ₹1,921.56 per restaurant over the 56-day comparison period.
-- 4. Pre-launch trends differed between treatment and control.
-- 5. Boost restaurants had higher pre-period GMV in all nine cities.
-- 6. All four early-launch cities showed positive
--    within-city differences in GMV growth.
-- 7. Campaign exposure varied across restaurants and cities.

-- CONCLUSION:
-- Boost participation is associated with stronger GMV growth.
-- However, the available analysis does not establish
-- a definitive causal incremental GMV impact.

-- LIMITATIONS:
-- Restaurant self-selection may introduce selection bias.
-- Parallel-trends assumption is questionable.
-- Not all restaurant-level and time-varying factors
-- have been controlled.
-- The regression estimate is statistically significant
-- under the specified model and restaurant-clustered
-- standard error assumptions. However, causal uncertainty
-- remains due to self-selection, different pre-trends
-- and the limited number of rollout cities.

-- BUSINESS RECOMMENDATIONS:
-- 1. Track incremental GMV separately from attributed GMV.
-- 2. Investigate differences between Boost adopters
--    and non-adopters.
-- 3. Monitor campaign exposure and restaurant performance.
-- 4. Run a randomized holdout experiment to measure
--    causal incremental impact more reliably.


-- =====================================================
-- M3: FINAL IMPROVEMENT 2 - FIXED EFFECTS REGRESSION
-- =====================================================

-- METHOD:
-- Two-Way Fixed Effects (TWFE) regression.
-- Outcome: Weekly delivered GMV per restaurant.
-- Restaurant fixed effects control for time-invariant
-- differences between restaurants.
-- Week fixed effects control for common weekly changes.
-- Standard errors are clustered by restaurant.

-- PANEL:
-- 480 restaurants across four early-launch cities.
-- 16 weeks: 8 pre-launch and 8 post-launch.
-- Total observations: 7,680.

-- REGRESSION RESULTS:
-- Boost-associated GMV estimate: +₹1,181.38 per
-- restaurant per week.
-- Clustered standard error: ₹191.71.
-- Reported p-value: 0.0000 (rounded; not literally zero).
-- 95% confidence interval: ₹805.62 to ₹1,557.13.

-- INTERPRETATION:
-- The model estimates a positive association between
-- Boost participation and weekly restaurant GMV,
-- after accounting for restaurant and week fixed effects.
--
-- The confidence interval excludes zero under this model.
-- However, statistical significance does not establish
-- that Boost caused the additional GMV.

-- LIMITATIONS:
-- Restaurants self-selected into Boost.
-- Boost restaurants already had stronger pre-launch GMV
-- trends than non-Boost restaurants.
-- Only four early-launch cities are included.
-- Standard errors are clustered by restaurant, not city.
-- Actual campaign exposure varied across restaurants.
-- The model does not eliminate selection bias or
-- all time-varying confounding factors.

-- FINAL M3 CONCLUSION:
-- The fixed-effects regression estimates an adjusted
-- positive GMV association of ₹1,181.38 per restaurant
-- per week.
--
-- This finding is consistent with the positive
-- within-city comparisons.
-- Nevertheless, the different pre-launch trends and
-- restaurant self-selection prevent us from claiming
-- definitive causal incremental GMV.
--
-- RECOMMENDATION:
-- Tomato Ads should run a randomized restaurant holdout
-- experiment to measure causal incremental GMV more
-- reliably.
--
-- M3 STATUS: ANALYSIS AND DOCUMENTATION COMPLETED.
-- =====================================================
