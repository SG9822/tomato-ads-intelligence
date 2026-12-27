-- Inspect columns
SELECT
    column_name,
    data_type,
    ordinal_position
FROM information_schema.columns
WHERE table_schema = 'raw'
  AND table_name = 'sessions'
ORDER BY ordinal_position;

-- Inspect sample records
SELECT *
FROM raw.sessions
LIMIT 10;

--Missing values
SELECT
    COUNT(*) AS total_rows,

    COUNT(*) FILTER (
        WHERE city IS NULL OR TRIM(city) = ''
    ) AS missing_city,

    COUNT(*) FILTER (
        WHERE date IS NULL OR TRIM(date) = ''
    ) AS missing_date,

    COUNT(*) FILTER (
        WHERE platform IS NULL OR TRIM(platform) = ''
    ) AS missing_platform,

    COUNT(*) FILTER (
        WHERE app_version IS NULL OR TRIM(app_version) = ''
    ) AS missing_app_version,

    COUNT(*) FILTER (
        WHERE sessions IS NULL OR TRIM(sessions) = ''
    ) AS missing_sessions

FROM raw.sessions;

-- Check duplicate records
SELECT
    city,
    date,
    platform,
    app_version,
    COUNT(*) AS duplicate_count
FROM raw.sessions
GROUP BY city, date, platform, app_version
HAVING COUNT(*) > 1;

-- Validate date and numeric formats
SELECT
    COUNT(*) FILTER (
        WHERE TRIM(date) !~ '^\d{4}-\d{2}-\d{2}$'
    ) AS invalid_date_format,

    COUNT(*) FILTER (
        WHERE TRIM(sessions) !~ '^\d+$'
    ) AS invalid_sessions_format

FROM raw.sessions;

-- Check business rules
SELECT
    COUNT(*) FILTER (
        WHERE sessions::BIGINT < 0
    ) AS negative_sessions,

    MIN(sessions::BIGINT) AS min_sessions,

    MAX(sessions::BIGINT) AS max_sessions,

    SUM(sessions::BIGINT) AS total_sessions,

    ROUND(AVG(sessions::BIGINT), 2) AS avg_sessions

FROM raw.sessions;

-- Check city consistency
SELECT DISTINCT s.city
FROM raw.sessions s
LEFT JOIN staging.restaurants r
    ON LOWER(TRIM(s.city)) = LOWER(TRIM(r.city))
WHERE r.city IS NULL;

-- Create staging.sessions
DROP TABLE IF EXISTS staging.sessions;

CREATE TABLE staging.sessions AS
SELECT
    TRIM(city) AS city,
    TRIM(date)::DATE AS session_date,
    LOWER(TRIM(platform)) AS platform,
    TRIM(app_version) AS app_version,
    TRIM(sessions)::BIGINT AS sessions
FROM raw.sessions;

-- Verify the staging table
SELECT
    COUNT(*) AS total_rows,
    MIN(session_date) AS first_date,
    MAX(session_date) AS last_date,
    SUM(sessions) AS total_sessions,
    MIN(sessions) AS min_sessions,
    MAX(sessions) AS max_sessions,
    COUNT(DISTINCT city) AS unique_cities,
    COUNT(DISTINCT platform) AS unique_platforms
FROM staging.sessions;