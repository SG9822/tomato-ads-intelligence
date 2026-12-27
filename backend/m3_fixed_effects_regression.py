
import os
import pandas as pd
import statsmodels.formula.api as smf
from sqlalchemy import create_engine, URL
from dotenv import load_dotenv

# --------------------------------------------------
# 1. Connect to PostgreSQL
# --------------------------------------------------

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

# --------------------------------------------------
# 2. Load restaurant-week panel
# --------------------------------------------------

query = """
SELECT *
FROM mart.m3_restaurant_week_panel
ORDER BY restaurant_id, week_start;
"""

df = pd.read_sql(query, engine)
engine.dispose()

# Ensure week_start is treated as a date category
df["week_start"] = pd.to_datetime(df["week_start"])

print("Panel loaded:", len(df), "observations")

# --------------------------------------------------
# 3. Run Two-Way Fixed Effects regression
# --------------------------------------------------

model = smf.ols(
    formula="""
        weekly_gmv
        ~ boost_post
        + C(restaurant_id)
        + C(week_start)
    """,
    data=df
)

# Cluster standard errors by restaurant because
# each restaurant contributes repeated weekly observations.
results = model.fit(
    cov_type="cluster",
    cov_kwds={"groups": df["restaurant_id"]}
)

# --------------------------------------------------
# 4. Display the main result
# --------------------------------------------------

coefficient = results.params["boost_post"]
standard_error = results.bse["boost_post"]
p_value = results.pvalues["boost_post"]
confidence_interval = results.conf_int().loc["boost_post"]

print("\n========== M3 FIXED EFFECTS RESULTS ==========")

print(f"Estimated Boost-associated GMV effect: ₹{coefficient:,.2f}")
print(f"Clustered standard error: ₹{standard_error:,.2f}")
print(f"P-value: {p_value:.4f}")
print(
    "95% confidence interval: "
    f"₹{confidence_interval.iloc[0]:,.2f} to "
    f"₹{confidence_interval.iloc[1]:,.2f}"
)

print("\nNumber of observations:", int(results.nobs))
print("Number of restaurants:", df["restaurant_id"].nunique())
print("Number of weeks:", df["week_start"].nunique())
