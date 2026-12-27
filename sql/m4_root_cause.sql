-- =====================================================
-- M4: WEEK 21 GMV ROOT CAUSE ANALYSIS
-- =====================================================
-- Objective:
-- Identify and quantify the cause of the GMV decline
-- in the affected city during Week 21.
--
-- Week 20: 17-23 August 2026
-- Week 21: 24-30 August 2026
-- GMV: Delivered orders' item_value_inr
-- =====================================================


-- STEP 0: IDENTIFY THE CITY WITH A GMV DECLINE

-- M4: Identify the city with a GMV dip in Week 21

WITH city_weekly_gmv AS (
    SELECT
        r.city,
        FLOOR(
            (o.order_ts::DATE - DATE '2026-04-06') / 7
        ) + 1 AS dataset_week,
        SUM(o.items_value_inr) AS gmv
    FROM mart.fact_orders o
    JOIN mart.dim_restaurant r
        ON o.restaurant_key = r.restaurant_key
    WHERE o.status = 'delivered'
      AND o.order_ts::DATE >= DATE '2026-04-06'
    GROUP BY
        r.city,
        dataset_week
),
comparison AS (
    SELECT
        city,
        MAX(gmv) FILTER (WHERE dataset_week = 20) AS week_20_gmv,
        MAX(gmv) FILTER (WHERE dataset_week = 21) AS week_21_gmv
    FROM city_weekly_gmv
    WHERE dataset_week IN (20, 21)
    GROUP BY city
)
SELECT
    city,
    week_20_gmv,
    week_21_gmv,
    ROUND(
        (week_21_gmv - week_20_gmv)
        / NULLIF(week_20_gmv, 0) * 100,
        2
    ) AS gmv_change_percentage
FROM comparison
ORDER BY gmv_change_percentage ASC;

/*
--STEP 0 - RESULTS AND BUSINESS INSIGHTS
--
--Result:
--
--City       | Week 20 GMV | Week 21 GMV | Change
-------------|-------------|-------------|--------
--Kolkata    | 1,895,020   | 1,498,844   | -20.91%
--Bengaluru  | 1,940,365   | 1,866,430   | -3.81%
--Hyderabad  | 1,747,256   | 1,718,726   | -1.63%
--Chennai    | 1,966,286   | 1,967,296   | +0.05%
--Delhi      | 1,968,016   | 2,041,622   | +3.74%
--Ahmedabad  | 1,964,706   | 2,043,020   | +3.99%
--Jaipur     | 2,172,684   | 2,268,173   | +4.39%
--Mumbai     | 1,663,036   | 1,825,199   | +9.75%
--Pune       | 1,932,017   | 2,134,812   | +10.50%
--
--Business Insights:
--
--1. Kolkata experienced the largest GMV decline among all
--   nine cities, falling by 20.91%.
--2. Kolkata GMV decreased by INR 396,176 between Week 20
--   and Week 21.
--3. Bengaluru and Hyderabad also experienced smaller
--   declines of 3.81% and 1.63%, respectively.
--4. The remaining five cities recorded GMV growth.
--5. Therefore, Kolkata is the primary city for the Week 21
--   root-cause investigation.
--
--Conclusion:
--
--Kolkata is the main contributor to investigate for the
--Week 21 GMV dip. The underlying reason has not yet been
--established and requires further analysis.
*/

-- =====================================================
-- STEP 1: KOLKATA GMV DECOMPOSITION
-- Compare delivered orders and AOV between Week 20 and 21
-- =====================================================

SELECT
    CASE
        WHEN o.order_ts::DATE BETWEEN DATE '2026-08-17'
                                  AND DATE '2026-08-23'
            THEN 'Week 20'
        WHEN o.order_ts::DATE BETWEEN DATE '2026-08-24'
                                  AND DATE '2026-08-30'
            THEN 'Week 21'
    END AS week_period,

    COUNT(*) FILTER (
        WHERE o.status = 'delivered'
    ) AS delivered_orders,

    SUM(o.items_value_inr) FILTER (
        WHERE o.status = 'delivered'
    ) AS delivered_gmv,

    ROUND(
        AVG(o.items_value_inr) FILTER (
            WHERE o.status = 'delivered'
        ), 2
    ) AS average_order_value

FROM mart.fact_orders o
JOIN mart.dim_restaurant r
    ON o.restaurant_key = r.restaurant_key

WHERE r.city = 'Kolkata'
  AND o.order_ts::DATE BETWEEN DATE '2026-08-17'
                           AND DATE '2026-08-30'

GROUP BY 1
ORDER BY 1;

/*
--STEP 1 - RESULTS AND BUSINESS INSIGHTS
--
--Week 20:
--- Delivered orders: 3,344
--- Delivered GMV: INR 1,895,020
--- Average order value: INR 566.69
--
--Week 21:
--- Delivered orders: 2,704
--- Delivered GMV: INR 1,498,844
--- Average order value: INR 554.31
--
--Percentage changes in Week 21:
--- Delivered orders: -19.14%
--- Average order value: -2.18%
--- Delivered GMV: -20.91%
--
--Business Insights:
--
--1. Kolkata experienced a reduction of 640 delivered
--   orders between Week 20 and Week 21.
--2. Delivered order volume decreased by 19.14%.
--3. Average order value also decreased by 2.18%.
--4. The much larger reduction in delivered orders indicates
--   that order volume is the primary area to investigate.
--5. Lower AOV may have contributed additionally to the
--   overall GMV decline.
--
--Conclusion:
--
--The Week 21 GMV decline in Kolkata is primarily associated
--with a reduction in delivered order volume. However, the
--underlying reason for the order-volume decline is not yet
--established and requires further investigation.
*/

-- =====================================================
-- STEP 2: KOLKATA TRAFFIC AND ORDER FUNNEL ANALYSIS
-- Compare Week 20 and Week 21
-- =====================================================

WITH session_metrics AS (
    SELECT
        CASE
            WHEN d.full_date BETWEEN DATE '2026-08-17'
                                 AND DATE '2026-08-23'
                THEN 'Week 20'
            WHEN d.full_date BETWEEN DATE '2026-08-24'
                                 AND DATE '2026-08-30'
                THEN 'Week 21'
        END AS week_period,

        SUM(s.sessions) AS total_sessions

    FROM mart.fact_sessions s
    JOIN mart.dim_date d
        ON s.date_key = d.date_key

    WHERE s.city = 'Kolkata'
      AND d.full_date BETWEEN DATE '2026-08-17'
                          AND DATE '2026-08-30'

    GROUP BY 1
),

order_metrics AS (
    SELECT
        CASE
            WHEN o.order_ts::DATE BETWEEN DATE '2026-08-17'
                                      AND DATE '2026-08-23'
                THEN 'Week 20'
            WHEN o.order_ts::DATE BETWEEN DATE '2026-08-24'
                                      AND DATE '2026-08-30'
                THEN 'Week 21'
        END AS week_period,

        COUNT(*) AS total_order_attempts,

        COUNT(*) FILTER (
            WHERE o.status = 'delivered'
        ) AS delivered_orders,

        COUNT(*) FILTER (
            WHERE o.status = 'cancelled'
        ) AS cancelled_orders,

        COUNT(*) FILTER (
            WHERE o.status = 'payment_failed'
        ) AS payment_failed_orders

    FROM mart.fact_orders o
    JOIN mart.dim_restaurant r
        ON o.restaurant_key = r.restaurant_key

    WHERE r.city = 'Kolkata'
      AND o.order_ts::DATE BETWEEN DATE '2026-08-17'
                               AND DATE '2026-08-30'

    GROUP BY 1
)

SELECT
    o.week_period,
    s.total_sessions,
    o.total_order_attempts,
    o.delivered_orders,
    o.cancelled_orders,
    o.payment_failed_orders,

    ROUND(
        o.total_order_attempts::NUMERIC
        / NULLIF(s.total_sessions, 0) * 100,
        2
    ) AS order_attempts_per_100_sessions,

    ROUND(
        o.delivered_orders::NUMERIC
        / NULLIF(o.total_order_attempts, 0) * 100,
        2
    ) AS delivered_share_percentage

FROM order_metrics o
JOIN session_metrics s
    ON o.week_period = s.week_period

ORDER BY o.week_period;

/*
--STEP 2 - RESULTS AND BUSINESS INSIGHTS
--
--Week 20:
--- Total order attempts: 3,523
--- Delivered orders: 3,344
--- Cancelled orders: 126
--- Payment failures: 53
--- Total sessions: 19,664
--- Delivered share: 94.92%
--
--Week 21:
--- Total order attempts: 3,485
--- Delivered orders: 2,704
--- Cancelled orders: 133
--- Payment failures: 648
--- Total sessions: 19,382
--- Delivered share: 77.59%
--
--Business Insights:
--
--1. Total sessions decreased only slightly.
--2. Total order attempts decreased by approximately 1.08%.
--3. Payment failures increased from 53 to 648.
--4. Payment failures increased approximately 12.2 times.
--5. The delivered share of order attempts declined from
--   94.92% to 77.59%.
--6. Cancellation counts increased only slightly.
--
--Initial Hypothesis:
--
--A possible payment-related issue in Kolkata during
--Week 21 may have contributed significantly to the
--reduction in delivered orders and GMV.
--
--Further investigation is required to identify the
--affected dates and platforms and validate this hypothesis.
*/

-- =====================================================
-- STEP 3: DAILY PAYMENT FAILURE ANALYSIS
-- Kolkata - Week 20 vs Week 21
-- =====================================================

SELECT
    d.full_date,
    o.platform_key,

    COUNT(*) AS total_order_attempts,

    COUNT(*) FILTER (
        WHERE o.status = 'delivered'
    ) AS delivered_orders,

    COUNT(*) FILTER (
        WHERE o.status = 'cancelled'
    ) AS cancelled_orders,

    COUNT(*) FILTER (
        WHERE o.status = 'payment_failed'
    ) AS payment_failed_orders,

    ROUND(
        COUNT(*) FILTER (
            WHERE o.status = 'payment_failed'
        )::NUMERIC
        / NULLIF(COUNT(*), 0) * 100,
        2
    ) AS payment_failure_percentage

FROM mart.fact_orders o
JOIN mart.dim_restaurant r
    ON o.restaurant_key = r.restaurant_key
JOIN mart.dim_date d
    ON o.date_key = d.date_key

WHERE r.city = 'Kolkata'
  AND d.full_date BETWEEN DATE '2026-08-17'
                      AND DATE '2026-08-30'

GROUP BY
    d.full_date,
    o.platform_key

ORDER BY
    d.full_date,
    o.platform_key;

 -- STEP 3A: Decode platform keys

SELECT *
FROM mart.dim_platform
ORDER BY platform_key;

/*
--STEP 3 - RESULTS AND BUSINESS INSIGHTS
--
--Platform mapping:
--- Platform 1: Web
--- Platform 2: iOS
--- Platform 3: Android
--
--Key findings:
--
--1. Week 20 payment failures were low across all platforms.
--2. In Week 21, Android experienced a sharp increase in
--   payment failures in Kolkata.
--3. The issue appeared from 24 August and continued
--   through 29 August.
--4. Android payment failure rates reached:
--   - 24 Aug: 14.19%
--   - 25 Aug: 34.56%
--   - 26 Aug: 35.53%
--   - 27 Aug: 38.99%
--   - 28 Aug: 38.61%
--   - 29 Aug: 38.46%
--5. On 30 August, Android payment failures dropped
--   to 6, with a failure rate of 1.61%.
--6. Web and iOS did not show a comparable increase.
--
--Business hypothesis:
--
--A temporary Android-specific payment issue in Kolkata
--may have contributed significantly to the Week 21
--GMV decline.
--
--This is a strong association, not yet proof of the
--underlying technical cause.
*/

-- =====================================================
-- STEP 4: ANDROID APP VERSION ANALYSIS
-- Kolkata - Week 20 vs Week 21
-- =====================================================

SELECT
    CASE
        WHEN d.full_date BETWEEN DATE '2026-08-17'
                             AND DATE '2026-08-23'
            THEN 'Week 20'
        WHEN d.full_date BETWEEN DATE '2026-08-24'
                             AND DATE '2026-08-30'
            THEN 'Week 21'
    END AS week_period,

    s.app_version,

    SUM(s.sessions) AS total_sessions,

    COUNT(DISTINCT d.full_date) AS active_days

FROM mart.fact_sessions s
JOIN mart.dim_date d
    ON s.date_key = d.date_key

WHERE s.city = 'Kolkata'
  AND s.platform_key = 3
  AND d.full_date BETWEEN DATE '2026-08-17'
                      AND DATE '2026-08-30'

GROUP BY 1, 2
ORDER BY 1, 2;

-- =====================================================
-- STEP 5: PAYMENT FAILURES BY ANDROID APP VERSION
-- Kolkata - Week 20 vs Week 21
-- =====================================================

SELECT
    CASE
        WHEN order_ts::DATE BETWEEN DATE '2026-08-17'
                                AND DATE '2026-08-23'
            THEN 'Week 20'
        WHEN order_ts::DATE BETWEEN DATE '2026-08-24'
                                AND DATE '2026-08-30'
            THEN 'Week 21'
    END AS week_period,

    app_version,

    COUNT(*) AS total_order_attempts,

    COUNT(*) FILTER (
        WHERE status = 'delivered'
    ) AS delivered_orders,

    COUNT(*) FILTER (
        WHERE status = 'cancelled'
    ) AS cancelled_orders,

    COUNT(*) FILTER (
        WHERE status = 'payment_failed'
    ) AS payment_failed_orders,

    ROUND(
        COUNT(*) FILTER (
            WHERE status = 'payment_failed'
        )::NUMERIC
        / NULLIF(COUNT(*), 0) * 100,
        2
    ) AS payment_failure_percentage

FROM staging.orders

WHERE city = 'Kolkata'
  AND platform = 'android'
  AND order_ts::DATE BETWEEN DATE '2026-08-17'
                         AND DATE '2026-08-30'

GROUP BY 1, 2
ORDER BY 1, 2;


--STEP 5 - RESULTS AND BUSINESS INSIGHTS
--
--Payment failures by Android app version:
--
--Week 20:
--- Version 7.3.5:
--  - Attempts: 2,147
--  - Payment failures: 32
--  - Failure rate: 1.49%
--
--Week 21:
--- Version 7.3.5:
--  - Attempts: 471
--  - Payment failures: 5
--  - Failure rate: 1.06%
--
--- Version 7.4.0:
--  - Attempts: 1,371
--  - Payment failures: 617
--  - Failure rate: 45.00%
--
--- Version 7.4.1:
--  - Attempts: 372
--  - Payment failures: 6
--  - Failure rate: 1.61%
--
--Business Insights:
--
--1. Android version 7.4.0 recorded an exceptionally high
--   payment failure rate of 45%.
--2. The older version 7.3.5 maintained a low failure rate.
--3. Version 7.4.1 also recorded a relatively low failure rate.
--4. The payment failure spike is strongly associated with
--   version 7.4.0.
--
--Leading Root Cause Hypothesis:
--
--A payment-related defect associated with Android
--version 7.4.0 is the leading explanation for Kolkata's
--Week 21 GMV decline.
--
--The appearance of version 7.4.1 and its lower failure
--rate suggests a possible subsequent correction, but
--the dataset does not confirm the release purpose.
--
--Further validation is required.


-- =====================================================
-- STEP 6: DAILY ANDROID VERSION PAYMENT FAILURE TREND
-- Kolkata - Week 20 and Week 21
-- =====================================================

SELECT
    order_ts::DATE AS order_date,
    app_version,

    COUNT(*) AS total_attempts,

    COUNT(*) FILTER (
        WHERE status = 'payment_failed'
    ) AS payment_failures,

    ROUND(
        COUNT(*) FILTER (
            WHERE status = 'payment_failed'
        )::NUMERIC
        / NULLIF(COUNT(*), 0) * 100,
        2
    ) AS failure_rate_percentage

FROM staging.orders

WHERE city = 'Kolkata'
  AND platform = 'android'
  AND order_ts::DATE BETWEEN DATE '2026-08-17'
                         AND DATE '2026-08-30'

GROUP BY
    order_ts::DATE,
    app_version

ORDER BY
    order_date,
    app_version;


--STEP 6 - RESULTS AND BUSINESS INSIGHTS
--
--Objective:
--Identify the daily payment failure pattern by app version
--on the Android platform in Kolkata.
--
--Week 20 - App version 7.3.5:
--- 17 Aug: 277 attempts, 3 failures (1.08%)
--- 18 Aug: 244 attempts, 4 failures (1.64%)
--- 19 Aug: 303 attempts, 5 failures (1.65%)
--- 20 Aug: 255 attempts, 6 failures (2.35%)
--- 21 Aug: 305 attempts, 5 failures (1.64%)
--- 22 Aug: 381 attempts, 5 failures (1.31%)
--- 23 Aug: 382 attempts, 4 failures (1.05%)
--
--Week 21:
--- 24 Aug, version 7.4.0:
--  86 attempts, 38 failures (44.19%)
--
--- 25 Aug, version 7.4.0:
--  186 attempts, 94 failures (50.54%)
--
--- 26 Aug, version 7.4.0:
--  238 attempts, 97 failures (40.76%)
--
--- 27 Aug, version 7.4.0:
--  268 attempts, 122 failures (45.52%)
--
--- 28 Aug, version 7.4.0:
--  266 attempts, 121 failures (45.49%)
--
--- 29 Aug, version 7.4.0:
--  327 attempts, 145 failures (44.34%)
--
--- 30 Aug, version 7.4.1:
--  372 attempts, 6 failures (1.61%)
--
--Business Insights:
--
--1. App version 7.3.5 maintained relatively low payment
--   failure rates throughout Week 20.
--2. App version 7.4.0 appeared on 24 August and recorded
--   unusually high payment failure rates.
--3. The failure rate for version 7.4.0 remained above
--   40% throughout 24-29 August.
--4. On 30 August, app version 7.4.1 appeared with a
--   payment failure rate of only 1.61%.
--5. The older app version 7.3.5 also maintained low
--   failure rates during Week 21.
--
--Root Cause Hypothesis:
--
--A payment-related defect associated with app version
--7.4.0 on the Android platform is the leading explanation
--for the payment failure spike in Kolkata.
--
--The subsequent appearance of version 7.4.1 with a
--substantially lower failure rate is consistent with a
--possible correction.
--
--However, the dataset does not contain release notes,
--incident records or technical logs to confirm that
--7.4.1 was released specifically to fix this problem.
--
--Conclusion:
--
--The daily app-version analysis provides strong evidence
--of an association between app version 7.4.0 and the
--payment failure spike. Further validation is required
--before confirming the technical cause.


-- =====================================================
-- STEP 7: ESTIMATE POTENTIAL GMV IMPACT
-- Android app version 7.4.0 payment failures
-- =====================================================

WITH baseline AS (
    SELECT
        AVG(items_value_inr) AS week_21_aov
    FROM staging.orders
    WHERE city = 'Kolkata'
      AND order_ts::DATE BETWEEN DATE '2026-08-24'
                             AND DATE '2026-08-30'
      AND status = 'delivered'
),

version_failures AS (
    SELECT
        COUNT(*) AS failed_attempts
    FROM staging.orders
    WHERE city = 'Kolkata'
      AND platform = 'android'
      AND app_version = '7.4.0'
      AND order_ts::DATE BETWEEN DATE '2026-08-24'
                             AND DATE '2026-08-30'
      AND status = 'payment_failed'
)

SELECT
    f.failed_attempts,
    ROUND(b.week_21_aov, 2) AS average_order_value,
    ROUND(
        f.failed_attempts * b.week_21_aov,
        2
    ) AS potential_gmv_at_risk
FROM version_failures f
CROSS JOIN baseline b;

--STEP 7 - RESULTS AND BUSINESS INSIGHTS
--
--Android app version 7.4.0 payment failures: 617
--Kolkata Week 21 average order value: INR 554.54
--Estimated potential GMV at risk: INR 342,148.77
--
--Business Insights:
--
--1. Version 7.4.0 recorded 617 payment failures.
--2. Using the average delivered order value of INR 554.54,
--   the estimated potential GMV opportunity is INR 342,148.77.
--3. This represents approximately 86.4% of Kolkata's
--   observed GMV decline of INR 396,176.
--
--Interpretation:
--
--The payment failures associated with app version 7.4.0
--represent a substantial potential GMV impact.
--
--Limitation:
--
--This is an upper-bound opportunity estimate. It assumes
--all failed payment attempts would otherwise have resulted
--in delivered orders at the average order value.
--
--It does not establish the actual incremental GMV lost.


--=========================================================
--M4 FINAL CONCLUSION - WEEK 21 GMV ROOT CAUSE ANALYSIS
--=========================================================
--
--Affected city:
--Kolkata
--
--Observed GMV decline:
--Week 20: INR 1,895,020
--Week 21: INR 1,498,844
--Decline: 20.91% (INR 396,176)
--
--Primary finding:
--
--Kolkata experienced a sharp increase in payment failures
--among Android users during Week 21.
--
--App version 7.4.0 showed a 45% payment failure rate
--across 1,371 order attempts, compared with:
--- Version 7.3.5: 1.06%
--- Version 7.4.1: 1.61%
--
--The daily analysis showed that version 7.4.0 payment
--failure rates remained above 40% from 24-29 August.
--
--On 30 August, version 7.4.1 appeared with a substantially
--lower failure rate.
--
--Estimated potential GMV at risk:
--INR 342,148.77
--
--Conclusion:
--
--The evidence strongly indicates that a payment-related
--issue associated with Android app version 7.4.0 was a
--major contributor to Kolkata's Week 21 GMV decline.
--
--The exact technical defect and the purpose of version
--7.4.1 cannot be confirmed from the available dataset.
--
--Business recommendations:
--
--1. Investigate payment integration changes introduced
--   in app version 7.4.0.
--2. Review payment gateway and transaction error logs.
--3. Monitor payment success rates by app version and city.
--4. Introduce automated alerts for abnormal payment
--   failure rates.
--5. Perform regression testing before future app releases.
--6. Maintain a rollback or hotfix strategy for critical
--   payment-related defects.
--
--=========================================================
--END OF M4 ANALYSIS
--=========================================================
