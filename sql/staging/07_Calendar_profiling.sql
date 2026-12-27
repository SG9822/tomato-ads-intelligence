-- Inspect columns
SELECT
    column_name,
    data_type,
    ordinal_position
FROM information_schema.columns
WHERE table_schema = 'raw'
  AND table_name = 'calendar'
ORDER BY ordinal_position;

-- Inspect sample records
SELECT *
FROM raw.calendar
LIMIT 10;

-- Check missing values
SELECT
    COUNT(*) AS total_rows,

    COUNT(*) FILTER (
        WHERE date IS NULL OR TRIM(date) = ''
    ) AS missing_date,

    COUNT(*) FILTER (
        WHERE city IS NULL OR TRIM(city) = ''
    ) AS missing_city,

    COUNT(*) FILTER (
        WHERE rain_mm IS NULL OR TRIM(rain_mm) = ''
    ) AS missing_rainfall,

    COUNT(*) FILTER (
        WHERE is_festival IS NULL OR TRIM(is_festival) = ''
    ) AS missing_festival_flag,

    COUNT(*) FILTER (
        WHERE festival_name IS NULL OR TRIM(festival_name) = ''
    ) AS missing_festival_name

FROM raw.calendar;

-- Check duplicate records
SELECT
    city,
    date,
    COUNT(*) AS duplicate_count
FROM raw.calendar
GROUP BY city, date
HAVING COUNT(*) > 1;

-- Validate date, rainfall and Boolean formats
SELECT
    COUNT(*) FILTER (
        WHERE TRIM(date) !~ '^\d{4}-\d{2}-\d{2}$'
    ) AS invalid_date_format,

    COUNT(*) FILTER (
        WHERE TRIM(rain_mm) !~ '^\d+(\.\d+)?$'
    ) AS invalid_rainfall_format,

    COUNT(*) FILTER (
        WHERE LOWER(TRIM(is_festival)) NOT IN ('true', 'false')
    ) AS invalid_festival_flag

FROM raw.calendar;

-- Check business rules
SELECT
    COUNT(*) FILTER (
        WHERE rain_mm::NUMERIC < 0
    ) AS negative_rainfall,

    COUNT(*) FILTER (
        WHERE LOWER(TRIM(is_festival)) = 'false'
          AND NULLIF(TRIM(festival_name), '') IS NOT NULL
    ) AS festival_name_on_non_festival_day,

    COUNT(*) FILTER (
        WHERE LOWER(TRIM(is_festival)) = 'true'
          AND NULLIF(TRIM(festival_name), '') IS NULL
    ) AS missing_name_on_festival_day,

    MIN(rain_mm::NUMERIC) AS min_rainfall,
    MAX(rain_mm::NUMERIC) AS max_rainfall,
    AVG(rain_mm::NUMERIC) AS avg_rainfall

FROM raw.calendar;

SELECT DISTINCT c.city
FROM raw.calendar c
LEFT JOIN staging.restaurants r
    ON LOWER(TRIM(c.city)) = LOWER(TRIM(r.city))
WHERE r.city IS NULL;

-- create staging.calendar
DROP TABLE IF EXISTS staging.calendar;

CREATE TABLE staging.calendar AS
SELECT
    TRIM(date)::DATE AS calendar_date,
    TRIM(city) AS city,
    TRIM(rain_mm)::NUMERIC(8,2) AS rain_mm,
    LOWER(TRIM(is_festival))::BOOLEAN AS is_festival,
    NULLIF(TRIM(festival_name), '') AS festival_name
FROM raw.calendar;

-- Final staging verification
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT (city, calendar_date)) AS unique_city_dates,
    MIN(calendar_date) AS first_date,
    MAX(calendar_date) AS last_date,
    MIN(rain_mm) AS min_rainfall,
    MAX(rain_mm) AS max_rainfall,
    ROUND(AVG(rain_mm), 2) AS avg_rainfall,
    COUNT(*) FILTER (WHERE is_festival = TRUE) AS festival_days,
    COUNT(*) FILTER (WHERE festival_name IS NULL) AS missing_festival_names
FROM staging.calendar;