import os
import pandas as pd
import statsmodels.formula.api as smf
from sqlalchemy import create_engine, URL
from dotenv import load_dotenv

# 1. Connect to PostgreSQL
load_dotenv()

database_url = URL.create(
    drivername="postgresql+psycopg2",
    username=os.getenv("DB_USER"),
    password=os.getenv("DB_PASSWORD"),
    host=os.getenv("DB_HOST"),
    port=os.getenv("DB_PORT"),
    database=os.getenv("DB_NAME")
)

engine = create_engine(database_url)

# 2. Load weekly orders panel
query = """
SELECT *
FROM mart.m3_restaurant_week_orders
ORDER BY restaurant_id, week_start;
"""

df = pd.read_sql(query, engine)
engine.dispose()

df["week_start"] = pd.to_datetime(df["week_start"])

print("Panel loaded:", len(df), "observations")

# 3. Two-Way Fixed Effects regression
model = smf.ols(
    formula="""
        weekly_orders
        ~ boost_post
        + C(restaurant_id)
        + C(week_start)
    """,
    data=df
)

results = model.fit(
    cov_type="cluster",
    cov_kwds={"groups": df["restaurant_id"]}
)

# 4. Display results
coefficient = results.params["boost_post"]
standard_error = results.bse["boost_post"]
p_value = results.pvalues["boost_post"]
confidence_interval = results.conf_int().loc["boost_post"]

print("\n========== M3 INCREMENTAL ORDERS RESULTS ==========")

print(f"Estimated Boost-associated orders effect: {coefficient:,.4f}")
print(f"Clustered standard error: {standard_error:,.4f}")
print(f"P-value: {p_value:.6f}")

print(
    "95% confidence interval: "
    f"{confidence_interval.iloc[0]:,.4f} to "
    f"{confidence_interval.iloc[1]:,.4f}"
)

print("\nObservations:", int(results.nobs))
print("Restaurants:", df["restaurant_id"].nunique())
print("Weeks:", df["week_start"].nunique())