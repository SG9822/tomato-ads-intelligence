
import os
from pathlib import Path

import pandas as pd
from dotenv import load_dotenv
from sqlalchemy import create_engine, text
from sqlalchemy.engine import URL

# Locate the project's root .env file
PROJECT_ROOT = Path(__file__).resolve().parent.parent
load_dotenv(PROJECT_ROOT / ".env")

# Read database credentials
database_url = URL.create(
    drivername="postgresql+psycopg2",
    username=os.getenv("DB_USER"),
    password=os.getenv("DB_PASSWORD"),
    host=os.getenv("DB_HOST"),
    port=os.getenv("DB_PORT"),
    database=os.getenv("DB_NAME"),
)

# Create reusable database engine
engine = create_engine(
    database_url,
    pool_pre_ping=True
)


def get_data(query, params=None):
    """Execute a read-only analytical query and return a DataFrame."""
    with engine.connect() as connection:
        return pd.read_sql(
            text(query),
            connection,
            params=params
        )


def test_connection():
    """Check PostgreSQL connectivity."""
    with engine.connect() as connection:
        return connection.execute(
            text("SELECT current_database()")
        ).scalar()


def get_executive_kpis():

    query = """
        WITH restaurant_metrics AS (
            SELECT
                COUNT(*) AS total_restaurants
            FROM mart.dim_restaurant
        ),

        boost_metrics AS (
            SELECT
                COUNT(DISTINCT restaurant_id) AS boost_restaurants
            FROM mart.dim_campaign
        ),

        order_metrics AS (
            SELECT
                COALESCE(
                    SUM(items_value_inr)
                    FILTER (WHERE status = 'delivered'), 0
                ) AS delivered_gmv
            FROM mart.fact_orders
        ),

        ad_metrics AS (
            SELECT
                COALESCE(SUM(cost_inr), 0) AS ad_spend,
                COUNT(*) AS total_clicks
            FROM mart.fact_ad_clicks
        ),

        impression_metrics AS (
            SELECT
                COALESCE(SUM(impressions), 0) AS total_impressions
            FROM mart.fact_ad_impressions
        )

        SELECT
            r.total_restaurants,
            b.boost_restaurants,
            o.delivered_gmv,
            a.ad_spend,
            a.total_clicks,
            i.total_impressions,
            ROUND(
                100.0 * a.total_clicks
                / NULLIF(i.total_impressions, 0), 2
            ) AS ctr

        FROM restaurant_metrics r
        CROSS JOIN boost_metrics b
        CROSS JOIN order_metrics o
        CROSS JOIN ad_metrics a
        CROSS JOIN impression_metrics i
    """

    return get_data(query)


def get_monthly_gmv():

    query = """
        SELECT
            DATE_TRUNC('month', order_ts)::date AS month,
            SUM(items_value_inr) AS delivered_gmv,
            COUNT(*) AS delivered_orders

        FROM mart.fact_orders

        WHERE status = 'delivered'

        GROUP BY 1
        ORDER BY 1
    """

    return get_data(query)



def get_monthly_ad_performance():

    query = """
        SELECT
            DATE_TRUNC('month', d.full_date)::date AS month,
            COALESCE(SUM(c.cost_inr), 0) AS ad_spend,
            COUNT(c.click_key) AS total_clicks

        FROM mart.dim_date d

        LEFT JOIN mart.fact_ad_clicks c
            ON d.date_key = c.date_key

        GROUP BY 1
        ORDER BY 1
    """

    return get_data(query)


def get_city_ctr():

    query = """
        WITH city_clicks AS (
            SELECT
                r.city,
                COUNT(c.click_key) AS total_clicks
            FROM mart.fact_ad_clicks c
            JOIN mart.dim_restaurant r
                ON c.restaurant_key = r.restaurant_key
            GROUP BY r.city
        ),

        city_impressions AS (
            SELECT
                r.city,
                SUM(i.impressions) AS total_impressions
            FROM mart.fact_ad_impressions i
            JOIN mart.dim_campaign c
                ON i.campaign_key = c.campaign_key
            JOIN mart.dim_restaurant r
                ON c.restaurant_id = r.restaurant_id
            GROUP BY r.city
        )

        SELECT
            cl.city,
            cl.total_clicks,
            im.total_impressions,

            ROUND(
                100.0 * cl.total_clicks
                / NULLIF(im.total_impressions, 0),
                2
            ) AS ctr

        FROM city_clicks cl
        JOIN city_impressions im
            ON cl.city = im.city

        ORDER BY ctr DESC
    """

    return get_data(query)



def get_cuisine_conversion():

    query = """
        SELECT
            r.cuisine,

            COUNT(DISTINCT c.click_key) AS total_clicks,

            COUNT(DISTINCT c.click_key)
                FILTER (
                    WHERE o.order_key IS NOT NULL
                ) AS converted_clicks,

            ROUND(
                100.0 *
                COUNT(DISTINCT c.click_key)
                    FILTER (
                        WHERE o.order_key IS NOT NULL
                    )
                / NULLIF(COUNT(DISTINCT c.click_key), 0),
                2
            ) AS conversion_rate

        FROM mart.fact_ad_clicks c

        JOIN mart.dim_restaurant r
            ON c.restaurant_key = r.restaurant_key

        LEFT JOIN mart.fact_orders o
            ON o.restaurant_key = c.restaurant_key
           AND o.customer_key = c.customer_key
           AND o.status = 'delivered'
           AND o.order_ts > c.click_ts
           AND o.order_ts <=
               c.click_ts + INTERVAL '7 days'

        GROUP BY r.cuisine

        ORDER BY conversion_rate DESC
    """

    return get_data(query)



def get_campaign_objective_performance():

    query = """
        WITH click_metrics AS (
            SELECT
                campaign_key,
                COUNT(*) AS total_clicks,
                SUM(cost_inr) AS ad_spend
            FROM mart.fact_ad_clicks
            GROUP BY campaign_key
        ),

        impression_metrics AS (
            SELECT
                campaign_key,
                SUM(impressions) AS impressions,
                SUM(viewable_impressions) AS viewable_impressions
            FROM mart.fact_ad_impressions
            GROUP BY campaign_key
        )

        SELECT
            c.objective,
            COUNT(*) AS total_campaigns,

            COALESCE(SUM(cm.total_clicks), 0)
                AS total_clicks,

            COALESCE(SUM(cm.ad_spend), 0)
                AS ad_spend,

            COALESCE(SUM(im.impressions), 0)
                AS impressions,

            ROUND(
                100.0 * COALESCE(SUM(cm.total_clicks), 0)
                / NULLIF(COALESCE(SUM(im.impressions), 0), 0),
                2
            ) AS ctr

        FROM mart.dim_campaign c

        LEFT JOIN click_metrics cm
            ON c.campaign_key = cm.campaign_key

        LEFT JOIN impression_metrics im
            ON c.campaign_key = im.campaign_key

        GROUP BY c.objective
        ORDER BY ad_spend DESC
    """

    return get_data(query)


def get_attributed_roas():

    query = """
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
                SUM(a.items_value_inr)
                / NULLIF(s.total_ad_spend, 0),
                2
            ) AS sales_roas

        FROM attributed_orders a
        CROSS JOIN ad_spend s
        GROUP BY s.total_ad_spend
    """

    return get_data(query)


############################################ RESTAURANTS INTELLIGENCE ############################################


def get_restaurant_list():

    query = """
        SELECT
            restaurant_id,
            restaurant_name
        FROM mart.dim_restaurant
        ORDER BY restaurant_name
    """

    return get_data(query)



def get_restaurant_overview(restaurant_id):

    query = """
        SELECT
            r.restaurant_id,
            r.restaurant_name,
            r.city,
            r.cuisine,
            r.rating,

            COUNT(o.order_key) FILTER (
                WHERE o.status = 'delivered'
            ) AS delivered_orders,

            COALESCE(
                SUM(o.items_value_inr) FILTER (
                    WHERE o.status = 'delivered'
                ), 0
            ) AS delivered_gmv,

            ROUND(
                AVG(o.items_value_inr) FILTER (
                    WHERE o.status = 'delivered'
                ), 2
            ) AS average_order_value

        FROM mart.dim_restaurant r

        LEFT JOIN mart.fact_orders o
            ON r.restaurant_key = o.restaurant_key

        WHERE r.restaurant_id = :restaurant_id

        GROUP BY
            r.restaurant_id,
            r.restaurant_name,
            r.city,
            r.cuisine,
            r.rating
    """

    return get_data(query, {"restaurant_id": restaurant_id})


def get_restaurant_monthly_performance(restaurant_id):

    query = """
        SELECT
            DATE_TRUNC('month', o.order_ts)::date AS month,

            COUNT(*) FILTER (
                WHERE o.status = 'delivered'
            ) AS delivered_orders,

            COALESCE(
                SUM(o.items_value_inr) FILTER (
                    WHERE o.status = 'delivered'
                ), 0
            ) AS delivered_gmv,

            ROUND(
                AVG(o.items_value_inr) FILTER (
                    WHERE o.status = 'delivered'
                ), 2
            ) AS average_order_value

        FROM mart.fact_orders o

        JOIN mart.dim_restaurant r
            ON o.restaurant_key = r.restaurant_key

        WHERE r.restaurant_id = :restaurant_id

        GROUP BY DATE_TRUNC('month', o.order_ts)::date
        ORDER BY month
    """

    return get_data(query, {"restaurant_id": restaurant_id})


def get_restaurant_mom_comparison(restaurant_id):

    query = """
        WITH restaurant_orders AS (
            SELECT
                o.order_ts::date AS order_date,
                o.status,
                o.items_value_inr
            FROM mart.fact_orders o
            JOIN mart.dim_restaurant r
                ON o.restaurant_key = r.restaurant_key
            WHERE r.restaurant_id = :restaurant_id
        ),

        latest_date AS (
            SELECT MAX(order_date) AS max_date
            FROM restaurant_orders
        ),

        period_bounds AS (
            SELECT
                DATE_TRUNC('month', max_date)::date
                    AS current_start,

                (max_date + 1)::date
                    AS current_end,

                (
                    DATE_TRUNC('month', max_date)
                    - INTERVAL '1 month'
                )::date AS previous_start,

                LEAST(
                    (
                        DATE_TRUNC('month', max_date)
                        - INTERVAL '1 month'
                        + (max_date - DATE_TRUNC('month', max_date))
                        + INTERVAL '1 day'
                    )::date,
                    DATE_TRUNC('month', max_date)::date
                ) AS previous_end

            FROM latest_date
        ),

        metrics AS (
            SELECT
                COALESCE(
                    SUM(items_value_inr) FILTER (
                        WHERE status = 'delivered'
                          AND order_date >= current_start
                          AND order_date < current_end
                    ), 0
                ) AS current_gmv,

                COUNT(*) FILTER (
                    WHERE status = 'delivered'
                      AND order_date >= current_start
                      AND order_date < current_end
                ) AS current_orders,

                COALESCE(
                    SUM(items_value_inr) FILTER (
                        WHERE status = 'delivered'
                          AND order_date >= previous_start
                          AND order_date < previous_end
                    ), 0
                ) AS previous_gmv,

                COUNT(*) FILTER (
                    WHERE status = 'delivered'
                      AND order_date >= previous_start
                      AND order_date < previous_end
                ) AS previous_orders,

                current_start,
                current_end,
                previous_start,
                previous_end

            FROM restaurant_orders
            CROSS JOIN period_bounds

            GROUP BY
                current_start,
                current_end,
                previous_start,
                previous_end
        )

        SELECT
            current_start,
            current_end - 1 AS current_period_end,
            previous_start,
            previous_end - 1 AS previous_period_end,

            current_gmv,
            current_orders,

            ROUND(
                current_gmv / NULLIF(current_orders, 0), 2
            ) AS current_aov,

            previous_gmv,
            previous_orders,

            ROUND(
                previous_gmv / NULLIF(previous_orders, 0), 2
            ) AS previous_aov

        FROM metrics
    """

    return get_data(query, {"restaurant_id": restaurant_id})



# ---------------- RESTAURANT MARKETPLACE DASHBOARD FILTERS ----------------

def get_dashboard_cities():
    query = """
        SELECT DISTINCT city
        FROM mart.dim_restaurant
        WHERE city IS NOT NULL AND BTRIM(city) <> ''
        ORDER BY city
    """
    return get_data(query)


def get_dashboard_months():
    query = """
        SELECT DISTINCT DATE_TRUNC('month', full_date)::date AS month
        FROM mart.dim_date
        ORDER BY month
    """
    return get_data(query)


def get_marketplace_month_comparison(selected_month, city=None):
    """Compare selected month with previous month over matched available days."""
    query = """
        WITH bounds AS (
            SELECT
                CAST(:selected_month AS date) AS selected_start,
                (CAST(:selected_month AS date) - INTERVAL '1 month')::date AS previous_start,
                (SELECT MAX(full_date) FROM mart.dim_date)::date AS data_end
        ),
        periods AS (
            SELECT
                selected_start,
                previous_start,
                LEAST(
                    (selected_start + INTERVAL '1 month - 1 day')::date,
                    data_end
                ) AS selected_available_end,
                LEAST(
                    (previous_start + INTERVAL '1 month - 1 day')::date,
                    data_end
                ) AS previous_available_end
            FROM bounds
        ),
        matched AS (
            SELECT
                selected_start,
                previous_start,
                selected_start + (
                    LEAST(
                        selected_available_end - selected_start,
                        previous_available_end - previous_start
                    )
                ) AS selected_end,
                previous_start + (
                    LEAST(
                        selected_available_end - selected_start,
                        previous_available_end - previous_start
                    )
                ) AS previous_end
            FROM periods
            WHERE selected_available_end >= selected_start
              AND previous_available_end >= previous_start
        ),
        order_metrics AS (
            SELECT
                COALESCE(SUM(o.items_value_inr) FILTER (
                    WHERE o.status = 'delivered'
                      AND o.order_ts::date >= m.selected_start
                      AND o.order_ts::date <= m.selected_end
                ), 0) AS selected_gmv,
                COUNT(*) FILTER (
                    WHERE o.status = 'delivered'
                      AND o.order_ts::date >= m.selected_start
                      AND o.order_ts::date <= m.selected_end
                ) AS selected_orders,
                COALESCE(SUM(o.items_value_inr) FILTER (
                    WHERE o.status = 'delivered'
                      AND o.order_ts::date >= m.previous_start
                      AND o.order_ts::date <= m.previous_end
                ), 0) AS previous_gmv,
                COUNT(*) FILTER (
                    WHERE o.status = 'delivered'
                      AND o.order_ts::date >= m.previous_start
                      AND o.order_ts::date <= m.previous_end
                ) AS previous_orders
            FROM matched m
            LEFT JOIN mart.fact_orders o
              ON o.order_ts::date BETWEEN m.previous_start AND m.selected_end
            LEFT JOIN mart.dim_restaurant r
              ON r.restaurant_key = o.restaurant_key
            WHERE (:city IS NULL OR r.city = :city OR o.order_key IS NULL)
        ),
        ad_clicks AS (
            SELECT
                COUNT(*) FILTER (
                    WHERE d.full_date BETWEEN m.selected_start AND m.selected_end
                ) AS selected_clicks,
                COALESCE(SUM(c.cost_inr) FILTER (
                    WHERE d.full_date BETWEEN m.selected_start AND m.selected_end
                ), 0) AS selected_spend,
                COUNT(*) FILTER (
                    WHERE d.full_date BETWEEN m.previous_start AND m.previous_end
                ) AS previous_clicks,
                COALESCE(SUM(c.cost_inr) FILTER (
                    WHERE d.full_date BETWEEN m.previous_start AND m.previous_end
                ), 0) AS previous_spend
            FROM matched m
            LEFT JOIN mart.fact_ad_clicks c ON TRUE
            LEFT JOIN mart.dim_date d ON d.date_key = c.date_key
            LEFT JOIN mart.dim_restaurant r ON r.restaurant_key = c.restaurant_key
            WHERE (:city IS NULL OR r.city = :city OR c.click_key IS NULL)
        ),
        ad_impressions AS (
            SELECT
                COALESCE(SUM(i.impressions) FILTER (
                    WHERE d.full_date BETWEEN m.selected_start AND m.selected_end
                ), 0) AS selected_impressions,
                COALESCE(SUM(i.impressions) FILTER (
                    WHERE d.full_date BETWEEN m.previous_start AND m.previous_end
                ), 0) AS previous_impressions
            FROM matched m
            LEFT JOIN mart.fact_ad_impressions i ON TRUE
            LEFT JOIN mart.dim_date d ON d.date_key = i.date_key
            LEFT JOIN mart.dim_campaign c ON c.campaign_key = i.campaign_key
            LEFT JOIN mart.dim_restaurant r ON r.restaurant_id = c.restaurant_id
            WHERE (:city IS NULL OR r.city = :city OR i.campaign_key IS NULL)
        )
        SELECT
            m.selected_start,
            m.selected_end,
            m.previous_start,
            m.previous_end,
            om.selected_gmv,
            om.selected_orders,
            ROUND(om.selected_gmv / NULLIF(om.selected_orders, 0), 2) AS selected_aov,
            om.previous_gmv,
            om.previous_orders,
            ROUND(om.previous_gmv / NULLIF(om.previous_orders, 0), 2) AS previous_aov,
            ac.selected_spend,
            ac.selected_clicks,
            ai.selected_impressions,
            ROUND(100.0 * ac.selected_clicks / NULLIF(ai.selected_impressions, 0), 2) AS selected_ctr,
            ac.previous_spend,
            ac.previous_clicks,
            ai.previous_impressions,
            ROUND(100.0 * ac.previous_clicks / NULLIF(ai.previous_impressions, 0), 2) AS previous_ctr
        FROM matched m
        CROSS JOIN order_metrics om
        CROSS JOIN ad_clicks ac
        CROSS JOIN ad_impressions ai
    """
    return get_data(query, {"selected_month": selected_month, "city": city})


def get_marketplace_monthly_trend(city=None):
    query = """
        SELECT
            DATE_TRUNC('month', o.order_ts)::date AS month,
            COALESCE(SUM(o.items_value_inr) FILTER (WHERE o.status = 'delivered'), 0) AS delivered_gmv,
            COUNT(*) FILTER (WHERE o.status = 'delivered') AS delivered_orders,
            ROUND(AVG(o.items_value_inr) FILTER (WHERE o.status = 'delivered'), 2) AS average_order_value
        FROM mart.fact_orders o
        JOIN mart.dim_restaurant r ON r.restaurant_key = o.restaurant_key
        WHERE (:city IS NULL OR r.city = :city)
        GROUP BY 1
        ORDER BY 1
    """
    return get_data(query, {"city": city})

def get_restaurant_advertising_performance(restaurant_id):

    query = """
        WITH click_metrics AS (
            SELECT
                DATE_TRUNC('month', c.click_ts)::date AS month,
                COUNT(c.click_key) AS total_clicks,
                SUM(c.cost_inr) AS ad_spend
            FROM mart.fact_ad_clicks c
            JOIN mart.dim_restaurant r
                ON c.restaurant_key = r.restaurant_key
            WHERE r.restaurant_id = :restaurant_id
            GROUP BY 1
        ),

        impression_metrics AS (
            SELECT
                DATE_TRUNC('month', d.full_date)::date AS month,
                SUM(i.impressions) AS impressions
            FROM mart.fact_ad_impressions i
            JOIN mart.dim_campaign c
                ON i.campaign_key = c.campaign_key
            JOIN mart.dim_restaurant r
                ON c.restaurant_id = r.restaurant_id
            JOIN mart.dim_date d
                ON i.date_key = d.date_key
            WHERE r.restaurant_id = :restaurant_id
            GROUP BY 1
        )

        SELECT
            COALESCE(cl.month, im.month) AS month,
            COALESCE(cl.total_clicks, 0) AS total_clicks,
            COALESCE(im.impressions, 0) AS impressions,
            COALESCE(cl.ad_spend, 0) AS ad_spend,

            ROUND(
                100.0 * COALESCE(cl.total_clicks, 0)
                / NULLIF(COALESCE(im.impressions, 0), 0),
                2
            ) AS ctr

        FROM click_metrics cl

        FULL OUTER JOIN impression_metrics im
            ON cl.month = im.month

        ORDER BY month
    """

    return get_data(query, {"restaurant_id": restaurant_id})

def get_restaurant_order_status(restaurant_id):
    query = """
        SELECT
            o.status,
            COUNT(*) AS total_orders
        FROM mart.fact_orders o
        JOIN mart.dim_restaurant r
            ON o.restaurant_key = r.restaurant_key
        WHERE r.restaurant_id = :restaurant_id
        GROUP BY o.status
        ORDER BY total_orders DESC
    """
    return get_data(query, {"restaurant_id": restaurant_id})

def get_restaurant_spend_vs_gmv(restaurant_id):
    query = """
        WITH monthly_spend AS (
            SELECT
                DATE_TRUNC('month', c.click_ts)::date AS month,
                SUM(c.cost_inr) AS ad_spend
            FROM mart.fact_ad_clicks c
            JOIN mart.dim_restaurant r
                ON c.restaurant_key = r.restaurant_key
            WHERE r.restaurant_id = :restaurant_id
            GROUP BY 1
        ),
        monthly_gmv AS (
            SELECT
                DATE_TRUNC('month', o.order_ts)::date AS month,
                SUM(o.items_value_inr) AS delivered_gmv
            FROM mart.fact_orders o
            JOIN mart.dim_restaurant r
                ON o.restaurant_key = r.restaurant_key
            WHERE r.restaurant_id = :restaurant_id
              AND o.status = 'delivered'
            GROUP BY 1
        )
        SELECT
            COALESCE(s.month, g.month) AS month,
            COALESCE(s.ad_spend, 0) AS ad_spend,
            COALESCE(g.delivered_gmv, 0) AS delivered_gmv
        FROM monthly_spend s
        FULL OUTER JOIN monthly_gmv g
            ON s.month = g.month
        ORDER BY month
    """
    return get_data(query, {"restaurant_id": restaurant_id})

def get_restaurant_conversion_rate(restaurant_id):
    query = """
        WITH click_metrics AS (
            SELECT
                DATE_TRUNC('month', c.click_ts)::date AS month,
                COUNT(DISTINCT c.click_key) AS total_clicks,
                COUNT(DISTINCT CASE
                    WHEN EXISTS (
                        SELECT 1
                        FROM mart.fact_orders o
                        WHERE o.customer_key = c.customer_key
                          AND o.restaurant_key = c.restaurant_key
                          AND o.status = 'delivered'
                          AND o.order_ts > c.click_ts
                          AND o.order_ts <= c.click_ts + INTERVAL '7 days'
                    )
                    THEN c.click_key
                END) AS converted_clicks
            FROM mart.fact_ad_clicks c
            JOIN mart.dim_restaurant r
                ON c.restaurant_key = r.restaurant_key
            WHERE r.restaurant_id = :restaurant_id
            GROUP BY 1
        )
        SELECT
            month,
            total_clicks,
            converted_clicks,
            ROUND(
                100.0 * converted_clicks /
                NULLIF(total_clicks, 0),
                2
            ) AS conversion_rate
        FROM click_metrics
        ORDER BY month
    """
    return get_data(query, {"restaurant_id": restaurant_id})


def get_restaurant_roas(restaurant_id):
    query = """
        WITH monthly_spend AS (
            SELECT
                DATE_TRUNC('month', c.click_ts)::date AS month,
                SUM(c.cost_inr) AS ad_spend
            FROM mart.fact_ad_clicks c
            JOIN mart.dim_restaurant r
                ON c.restaurant_key = r.restaurant_key
            WHERE r.restaurant_id = :restaurant_id
            GROUP BY 1
        ),

        attributed_orders AS (
            SELECT DISTINCT ON (o.order_key)
                o.order_key,
                o.items_value_inr,
                DATE_TRUNC('month', c.click_ts)::date AS month
            FROM mart.fact_ad_clicks c
            JOIN mart.dim_restaurant r
                ON c.restaurant_key = r.restaurant_key
            JOIN mart.fact_orders o
                ON o.customer_key = c.customer_key
               AND o.restaurant_key = c.restaurant_key
            WHERE r.restaurant_id = :restaurant_id
              AND o.status = 'delivered'
              AND o.order_ts > c.click_ts
              AND o.order_ts <= c.click_ts + INTERVAL '7 days'
            ORDER BY o.order_key, c.click_ts DESC, c.click_key DESC
        ),

        monthly_attributed_gmv AS (
            SELECT
                month,
                SUM(items_value_inr) AS attributed_gmv
            FROM attributed_orders
            GROUP BY month
        )

        SELECT
            s.month,
            COALESCE(s.ad_spend, 0) AS ad_spend,
            COALESCE(g.attributed_gmv, 0) AS attributed_gmv,
            ROUND(
                COALESCE(g.attributed_gmv, 0)
                / NULLIF(s.ad_spend, 0),
                2
            ) AS roas
        FROM monthly_spend s
        LEFT JOIN monthly_attributed_gmv g
            ON s.month = g.month
        ORDER BY s.month
    """

    return get_data(query, {"restaurant_id": restaurant_id})

def get_schema_text():
    """List every mart table with its columns, for the AI prompt."""
    df = get_data("""
        SELECT table_name, column_name, data_type
        FROM information_schema.columns
        WHERE table_schema = 'mart'
        ORDER BY table_name, ordinal_position
    """)

    lines = []
    for table, group in df.groupby("table_name"):
        columns = ", ".join(
            f"{c} {t}" for c, t in zip(group["column_name"], group["data_type"])
        )
        lines.append(f"mart.{table}({columns})")

    return "\n".join(lines)
