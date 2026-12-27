import pandas as pd

import streamlit as st

import plotly.express as px
import plotly.graph_objects as go

import os

# Load Streamlit Cloud secrets into environment variables
try:
    for key, value in st.secrets.items():
        os.environ[key] = str(value)
except Exception:
    pass

from database import (
    get_executive_kpis,
    get_monthly_gmv,
    get_monthly_ad_performance,
    get_city_ctr,
    get_cuisine_conversion,
    get_campaign_objective_performance,
    get_attributed_roas
)

def month_labels(months):
    """Readable month names, with the partial months marked."""
    labels = pd.to_datetime(months).dt.strftime("%b %Y")
    return labels.replace({"Apr 2026": "Apr (6–30)", "Oct 2026": "Oct (1–4)"})


def show_chart(fig):
    fig.update_layout(hoverlabel=dict(font_size=15))
    st.plotly_chart(fig, use_container_width=True)


st.set_page_config(
    page_title="Tomato Ads Intelligence",
    page_icon="🍅",
    layout="wide"
)

# -----------------------------
# Dashboard Header
# -----------------------------

st.title("🍅 Tomato Ads Intelligence")

st.subheader("Executive Overview")

st.caption(
    "Advertising performance, restaurant growth "
    "and business health at a glance."
)

st.divider()

tab_overview, tab_ads, tab_incrementality, tab_week21 = st.tabs(
    ["Overview", "Ads", "Incrementality", "Week 21"]
)

# -----------------------------
# Load KPI Data
# -----------------------------

try:
    kpis = get_executive_kpis()

    if kpis.empty:
        st.warning("No KPI data available.")
        st.stop()

    data = kpis.iloc[0]

    with tab_overview:

        # -----------------------------
        # KPI Formatting
        # -----------------------------

        gmv_crore = data["delivered_gmv"] / 10000000
        spend_lakh = data["ad_spend"] / 100000

        # -----------------------------
        # KPI Cards - Row 1
        # -----------------------------

        col1, col2, col3 = st.columns(3)

        col1.metric(
            "Total Restaurants",
            f'{int(data["total_restaurants"]):,}'
        )

        col2.metric(
            "Boost Restaurants",
            f'{int(data["boost_restaurants"]):,}'
        )

        col3.metric(
            "Delivered GMV",
            f"₹{gmv_crore:.2f} Cr"
        )

        # -----------------------------
        # KPI Cards - Row 2
        # -----------------------------

        col4, col5, col6 = st.columns(3)

        col4.metric(
            "Total Ad Spend",
            f"₹{spend_lakh:.2f} L"
        )

        col5.metric(
            "Total Ad Clicks",
            f'{int(data["total_clicks"]):,}'
        )

        col6.metric(
            "Click-Through Rate",
            f'{data["ctr"]:.2f}%'
        )


        # -----------------------------
        # Monthly Business Trends
        # -----------------------------

        st.divider()
        st.subheader("Business Performance Trends")

        gmv_data = get_monthly_gmv()
        ad_data = get_monthly_ad_performance()

        gmv_data["month"] = month_labels(gmv_data["month"])
        ad_data["month"] = month_labels(ad_data["month"])

        col1, col2 = st.columns(2)

        with col1:

            st.markdown("#### Monthly Delivered GMV")

            gmv_data["gmv_crore"] = (
                gmv_data["delivered_gmv"] / 10000000
            )

            fig_gmv = px.line(
                gmv_data,
                x="month",
                y="gmv_crore",
                markers=True,
                labels={
                    "month": "Month",
                    "gmv_crore": "GMV (₹ Crore)"
                }
            )

            fig_gmv.update_layout(
                height=380,
                margin=dict(l=10, r=10, t=30, b=10)
            )

            st.plotly_chart(
                fig_gmv,
                use_container_width=True
            )

            st.caption(
                "Note: April and October are partial months. "
                "Dataset coverage: 6 Apr – 4 Oct 2026."
            )

        with col2:

            st.markdown("#### Monthly Advertising Spend")

            ad_data["spend_lakh"] = (
                ad_data["ad_spend"] / 100000
            )

            fig_ad = px.bar(
                ad_data,
                x="month",
                y="spend_lakh",
                labels={
                    "month": "Month",
                    "spend_lakh": "Ad Spend (₹ Lakh)"
                }
            )

            fig_ad.update_layout(
                height=380,
                margin=dict(l=10, r=10, t=30, b=10)
            )

            st.plotly_chart(
                fig_ad,
                use_container_width=True
            )

    with tab_ads:

        # --------------------------------
        # Advertising Performance Intelligence
        # --------------------------------

        st.divider()

        st.header("Advertising Performance Intelligence")

        st.subheader("City-wise Advertising CTR")

        city_data = get_city_ctr()

        col1, col2 = st.columns([1.5, 1])

        with col1:

            fig_city_ctr = px.bar(
                city_data,
                x="ctr",
                y="city",
                orientation="h",
                text="ctr",
                custom_data=[
                    "total_clicks",
                    "total_impressions"
                ],
                labels={
                    "ctr": "CTR (%)",
                    "city": "City"
                },
                title="Click-Through Rate by City"
            )

            fig_city_ctr.update_traces(
                texttemplate="%{x:.2f}%",
                textposition="outside",
                hovertemplate=(
                    "<b>%{y}</b><br>"
                    "CTR: %{x:.2f}%<br>"
                    "Total Clicks: %{customdata[0]:,}<br>"
                    "Total Impressions: %{customdata[1]:,}"
                    "<extra></extra>"
                )
            )

            fig_city_ctr.update_layout(
                height=420,
                yaxis={"categoryorder": "total ascending"},
                xaxis_title="Click-Through Rate (%)",
                yaxis_title="",
                margin=dict(l=10, r=40, t=50, b=10)
            )

            st.plotly_chart(
                fig_city_ctr,
                use_container_width=True
            )

        with col2:

            st.markdown("#### City Performance Highlights")

            overall_ctr = (
                                  city_data["total_clicks"].sum()
                                  / city_data["total_impressions"].sum()
                          ) * 100

            total_clicks = city_data["total_clicks"].sum()
            total_impressions = city_data["total_impressions"].sum()

            best_city = city_data.iloc[0]
            worst_city = city_data.iloc[-1]

            ctr_gap = best_city["ctr"] - worst_city["ctr"]

            # KPI highlights
            metric1, metric2 = st.columns(2)

            metric1.metric(
                "Overall CTR",
                f"{overall_ctr:.2f}%"
            )

            metric2.metric(
                "Total Clicks",
                f"{total_clicks:,.0f}"
            )

            metric3, metric4 = st.columns(2)

            metric3.metric(
                "Impressions",
                f"{total_impressions / 1_000_000:.2f}M"
            )

            metric4.metric(
                "CTR Gap",
                f"{ctr_gap:.2f} pp"
            )

            st.divider()

            st.success(
                f"🏆 Best performing city: "
                f"{best_city['city']} ({best_city['ctr']:.2f}%)"
            )

            st.warning(
                f"⚠️ Lowest performing city: "
                f"{worst_city['city']} ({worst_city['ctr']:.2f}%)"
            )

            # Centered detailed city data section


        left_space, center_section, right_space = st.columns([1, 2, 1])

        with center_section:
            with st.expander("📊 View detailed city-wise data", expanded=False):
                st.dataframe(
                    city_data,
                    use_container_width=True,
                    hide_index=True,
                    column_config={
                        "city": "City",
                        "total_clicks": st.column_config.NumberColumn(
                            "Total Clicks",
                            format="%d"
                        ),
                        "total_impressions": st.column_config.NumberColumn(
                            "Total Impressions",
                            format="%d"
                        ),
                        "ctr": st.column_config.NumberColumn(
                            "CTR",
                            format="%.2f%%"
                        )
                    }
                )

        # st.subheader("Cuisine-wise Click-to-Order Conversion")
        #
        # cuisine_data = get_cuisine_conversion()
        #
        # st.dataframe(
        #     cuisine_data,
        #     use_container_width=True,
        #     hide_index=True
        # )

        # --------------------------------
        # Campaign Objective Intelligence
        # --------------------------------

        st.divider()

        st.header("Campaign Objective Intelligence")

        objective_data = get_campaign_objective_performance()

        col1, col2 = st.columns([1.4, 1])

        with col1:

            st.subheader("Advertising Spend by Objective")

            fig_objective = px.bar(
                objective_data,
                x="objective",
                y="ad_spend",
                color="objective",
                text="ad_spend",
                custom_data=[
                    "total_campaigns",
                    "total_clicks",
                    "impressions",
                    "ctr"
                ],
                labels={
                    "objective": "Campaign Objective",
                    "ad_spend": "Ad Spend (₹)"
                }
            )

            fig_objective.update_traces(
                texttemplate="₹%{y:.2s}",
                textposition="outside",
                hovertemplate=(
                    "<b>%{x}</b><br>"
                    "Ad Spend: ₹%{y:,.2f}<br>"
                    "Campaigns: %{customdata[0]:,}<br>"
                    "Clicks: %{customdata[1]:,}<br>"
                    "Impressions: %{customdata[2]:,}<br>"
                    "CTR: %{customdata[3]:.2f}%"
                    "<extra></extra>"
                )
            )

            fig_objective.update_layout(
                height=380,
                showlegend=False,
                yaxis_title="Ad Spend (₹)",
                xaxis_title="",
                margin=dict(l=10, r=30, t=30, b=10)
            )

            st.plotly_chart(
                fig_objective,
                use_container_width=True
            )


        with col2:

            st.subheader("Objective Performance Highlights")

            total_campaigns = objective_data["total_campaigns"].sum()
            total_spend = objective_data["ad_spend"].sum()

            orders_row = objective_data[
                objective_data["objective"].str.lower() == "orders"
                ].iloc[0]

            visibility_row = objective_data[
                objective_data["objective"].str.lower() == "visibility"
                ].iloc[0]

            spend_share = (
                                  orders_row["ad_spend"] / total_spend
                          ) * 100

            metric1, metric2 = st.columns(2)

            metric1.metric("Total Campaigns", f"{total_campaigns:,}")
            metric2.metric(
                "Total Ad Spend",
                f"₹{total_spend / 100000:.2f} L"
            )

            st.divider()

            obj1, obj2 = st.columns(2)

            with obj1:
                st.markdown("**Orders Campaigns**")
                st.metric("Campaigns", f"{int(orders_row['total_campaigns']):,}")
                st.metric("Spend Share", f"{spend_share:.1f}%")
                st.metric("CTR", f"{orders_row['ctr']:.2f}%")

            with obj2:
                st.markdown("**Visibility Campaigns**")
                st.metric("Campaigns", f"{int(visibility_row['total_campaigns']):,}")
                st.metric(
                    "Spend Share",
                    f"{100 - spend_share:.1f}%"
                )
                st.metric("CTR", f"{visibility_row['ctr']:.2f}%")

            st.info(
                "Orders campaigns account for most advertising spend, "
                "while both objectives have similar CTR."
            )


        left_space, center_section, right_space = st.columns([1, 2, 1])

        with center_section:

            with st.expander("📊 View detailed campaign objective data"):
                st.dataframe(
                    objective_data,
                    use_container_width=True,
                    hide_index=True
                )

        st.caption(
            "Source: PostgreSQL analytical mart | "
            "GMV includes delivered orders only."
        )



        # --------------------------------
        # Attributed Advertising Returns
        # --------------------------------

        st.divider()

        st.header("Advertising Return Intelligence")

        roas_data = get_attributed_roas()
        roas = roas_data.iloc[0]

        # KPI cards
        metric1, metric2, metric3, metric4 = st.columns(4)

        metric1.metric(
            "Attributed ROAS",
            f"{roas['sales_roas']:.2f}x"
        )

        metric2.metric(
            "Attributed GMV",
            f"₹{roas['attributed_gmv_inr'] / 10000000:.2f} Cr"
        )

        metric3.metric(
            "Advertising Spend",
            f"₹{roas['total_ad_spend'] / 100000:.2f} L"
        )

        metric4.metric(
            "Attributed Orders",
            f"{int(roas['attributed_orders']):,}"
        )

        # GMV versus Ad Spend
        st.subheader("Attributed GMV vs Advertising Investment")

        roas_chart_data = pd.DataFrame({
            "Metric": ["Attributed GMV", "Advertising Spend"],
            "Amount (₹ Lakh)": [
                roas["attributed_gmv_inr"] / 100000,
                roas["total_ad_spend"] / 100000
            ]
        })

        fig_roas = px.bar(
            roas_chart_data,
            x="Metric",
            y="Amount (₹ Lakh)",
            color="Metric",
            text="Amount (₹ Lakh)",
            title="Attributed Sales Compared with Advertising Spend"
        )

        fig_roas.update_traces(
            texttemplate="₹%{y:.2f} L",
            textposition="outside"
        )

        fig_roas.update_layout(
            height=380,
            showlegend=False,
            yaxis_title="Amount (₹ Lakh)",
            xaxis_title=""
        )

        st.plotly_chart(
            fig_roas,
            use_container_width=True
        )

        st.info(
            "Attribution assumption: a delivered order is attributed "
            "to a click from the same customer and restaurant within "
            "7 days after the click. Attributed ROAS is not incremental ROAS."
        )

    with tab_incrementality:

        # --------------------------------
        # Incrementality Intelligence (M3)
        # --------------------------------

        st.divider()

        st.header("Incrementality Intelligence")

        st.caption(
            "Fixed-effects regression analysis of Boost-associated "
            "restaurant GMV performance."
        )

        col1, col2, col3 = st.columns(3)

        col1.metric(
            "Estimated Weekly GMV Association",
            "₹1,181.38"
        )

        col2.metric(
            "95% Confidence Interval",
            "₹805.62 – ₹1,557.13"
        )

        col3.metric(
            "Restaurants Analysed",
            "480"
        )

        # Regression interpretation
        st.subheader("Regression Findings")

        fig_m3 = go.Figure(go.Scatter(
            x=[1181.38], y=["Boost"], mode="markers", marker=dict(size=16),
            error_x=dict(
                type="data", symmetric=False,
                array=[1557.13 - 1181.38], arrayminus=[1181.38 - 805.62],
                thickness=3, width=10
            ),
            hovertemplate=(
                "₹1,181 per week<br>95% CI: ₹806 to ₹1,557<extra></extra>"
            )
        ))

        fig_m3.update_layout(
            title="Estimate with 95% confidence interval",
            xaxis=dict(title="Weekly GMV association (₹)", rangemode="tozero"),
            height=260
        )

        show_chart(fig_m3)

        st.warning(
            "Interpretation: The regression estimates a positive "
            "association between Boost and weekly restaurant GMV. "
            "Restaurant self-selection, different pre-launch trends "
            "and the limited number of rollout cities prevent us "
            "from claiming definitive causal incrementality."
        )

        with st.expander("View methodology and limitations"):

            st.markdown("""
            - Method: Two-way fixed-effects regression.
            - Outcome: Weekly restaurant GMV.
            - Fixed effects: Restaurant and calendar week.
            - Standard errors: Clustered by restaurant.
            - Sample: 480 restaurants across four early-launch cities.
            - Observations: 7,680 restaurant-week records.
            - Pre-launch trend differences and self-selection remain
              important limitations.
            - The confidence interval is conditional on the specified
              model and standard-error assumptions.
            """)

    with tab_week21:

        # --------------------------------
        # Week 21 Business Health (M4)
        # --------------------------------

        st.divider()

        st.header("Business Health & Root Cause Intelligence")

        st.caption(
            "Week 21 investigation: 24–30 August 2026, "
            "compared with Week 20: 17–23 August 2026."
        )

        # Key findings
        col1, col2, col3, col4 = st.columns(4)

        col1.metric(
            "Kolkata GMV Change",
            "-20.91%"
        )

        col2.metric(
            "Delivered Orders Change",
            "-19.14%"
        )

        col3.metric(
            "App 7.4.0 Payment Failure",
            "45.00%"
        )

        col4.metric(
            "Potential GMV at Risk",
            "₹3.42 L"
        )

        # Funnel decomposition: what can be read from GMV and orders
        aov_week20 = 1895020 / 3344
        aov_week21 = 1498844 / 2704
        st.metric(
            "Average Order Value Change",
            f"{(aov_week21 / aov_week20 - 1) * 100:.2f}%"
        )
        st.caption(
            "Most of the GMV drop comes from fewer delivered orders, "
            "not smaller orders."
        )

        # GMV comparison
        st.subheader("Kolkata: Week 20 vs Week 21")

        kolkata_data = pd.DataFrame({
            "Week": ["Week 20", "Week 21"],
            "GMV (₹ Lakh)": [
                18.95020,
                14.98844
            ],
            "Delivered Orders": [
                3344,
                2704
            ]
        })

        fig_kolkata = px.bar(
            kolkata_data,
            x="Week",
            y="GMV (₹ Lakh)",
            text="GMV (₹ Lakh)",
            title="Kolkata Delivered GMV Comparison",
            custom_data=["Delivered Orders"]
        )

        fig_kolkata.update_traces(
            texttemplate="₹%{y:.2f} L",
            textposition="outside",
            hovertemplate=(
                "<b>%{x}</b><br>"
                "GMV: ₹%{y:.2f} Lakh<br>"
                "Delivered Orders: %{customdata[0]:,}"
                "<extra></extra>"
            )
        )

        fig_kolkata.update_layout(
            height=350,
            showlegend=False
        )

        st.plotly_chart(
            fig_kolkata,
            use_container_width=True
        )

        st.warning(
            "Major finding: Payment failures increased sharply in "
            "Kolkata during Week 21. Tomato Android app version "
            "7.4.0 recorded a 45% payment-failure rate in the "
            "investigated segment. This is a strong association, "
            "not proof of a confirmed software defect."
        )

        with st.expander("View root cause findings and recommendations"):

            st.markdown("""
            **Investigation findings**

            - Kolkata GMV declined by ₹396,176.
            - Delivered orders declined from 3,344 to 2,704.
            - Payment failures increased substantially.
            - App version 7.4.0 recorded 617 payment failures
              among 1,371 attempts in the investigated segment.
            - Potential GMV at risk: ₹342,148.77, an upper-bound
              scenario rather than proven lost GMV.

            **Recommended actions**

            1. Investigate payment gateway and API errors.
            2. Monitor payment failures by app version and city.
            3. Add payment failure alerts.
            4. Introduce staged app rollouts and payment regression tests.
            5. Investigate rollback or pause criteria if failure rates rise.
            """)

    with tab_ads:

        # --------------------------------
        # Cuisine Conversion Intelligence
        # --------------------------------

        st.divider()

        st.header("Cuisine-wise Conversion Intelligence")

        cuisine_data = get_cuisine_conversion()

        col1, col2 = st.columns([1.5, 1])

        with col1:

            st.subheader("Click-to-Order Conversion by Cuisine")

            fig_cuisine = px.bar(
                cuisine_data.sort_values("conversion_rate"),
                x="conversion_rate",
                y="cuisine",
                orientation="h",
                text="conversion_rate",
                custom_data=["total_clicks", "converted_clicks"],
                labels={
                    "conversion_rate": "Conversion Rate (%)",
                    "cuisine": "Cuisine"
                }
            )

            fig_cuisine.update_traces(
                texttemplate="%{x:.2f}%",
                textposition="outside",
                hovertemplate=(
                    "<b>%{y}</b><br>"
                    "Conversion Rate: %{x:.2f}%<br>"
                    "Total Clicks: %{customdata[0]:,}<br>"
                    "Converted Clicks: %{customdata[1]:,}"
                    "<extra></extra>"
                )
            )

            fig_cuisine.update_layout(
                height=430,
                xaxis_title="Conversion Rate (%)",
                yaxis_title="",
                margin=dict(l=10, r=50, t=30, b=10)
            )

            st.plotly_chart(
                fig_cuisine,
                use_container_width=True
            )

        with col2:

            st.subheader("Cuisine Performance Highlights")

            highest = cuisine_data.loc[
                cuisine_data["conversion_rate"].idxmax()
            ]

            lowest = cuisine_data.loc[
                cuisine_data["conversion_rate"].idxmin()
            ]

            st.metric(
                "Highest Conversion",
                f"{highest['conversion_rate']:.2f}%",
                highest["cuisine"]
            )

            st.metric(
                "Lowest Conversion",
                f"{lowest['conversion_rate']:.2f}%",
                lowest["cuisine"]
            )

            st.metric(
                "Conversion Gap",
                f"{highest['conversion_rate'] - lowest['conversion_rate']:.2f} pp"
            )

            st.info(
                f"{highest['cuisine']} has the strongest click-to-order "
                f"conversion, while {lowest['cuisine']} has the lowest."
            )

        st.divider()

        left_space, center_section, right_space = st.columns([1, 2, 1])

        with center_section:

            with st.expander("View detailed cuisine conversion data"):
                st.dataframe(
                    cuisine_data,
                    use_container_width=True,
                    hide_index=True
                )

except Exception as error:
    st.error(f"Unable to load the dashboard: {error}")