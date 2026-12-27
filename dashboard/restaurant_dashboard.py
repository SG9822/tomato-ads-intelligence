import streamlit as st
import pandas as pd
import plotly.express as px
import plotly.graph_objects as go


from database import (
    get_restaurant_list,
    get_restaurant_overview,
    get_restaurant_monthly_performance,
    get_restaurant_mom_comparison,
    get_restaurant_advertising_performance,
    get_restaurant_order_status,
    get_restaurant_spend_vs_gmv,
    get_restaurant_conversion_rate,
    get_restaurant_roas,
)

def month_labels(months):
    """Readable month names, with the partial months marked."""
    labels = pd.to_datetime(months).dt.strftime("%b %Y")
    return labels.replace({"Apr 2026": "Apr (6–30)", "Oct 2026": "Oct (1–4)"})


def show_chart(fig):
    fig.update_layout(hoverlabel=dict(font_size=15))
    st.plotly_chart(fig, use_container_width=True)


st.set_page_config(
    page_title="Restaurant Business Intelligence",
    page_icon="🍅",
    layout="wide"
)

st.title("🍅 Restaurant Business Intelligence")

st.caption(
    "Understand your restaurant's sales, customer orders "
    "and advertising performance."
)

st.divider()

# Restaurant selector
restaurant_list = get_restaurant_list()

restaurant_options = {
    f"{row['restaurant_name']} ({row['restaurant_id']})":
        row['restaurant_id']
    for _, row in restaurant_list.iterrows()
}

selected_restaurant = st.selectbox(
    "Select your restaurant",
    options=list(restaurant_options.keys())
)

restaurant_id = restaurant_options[selected_restaurant]

restaurant_data = get_restaurant_overview(restaurant_id)

if not restaurant_data.empty:

    restaurant = restaurant_data.iloc[0]

    st.subheader(restaurant["restaurant_name"])

    st.caption(
        f"{restaurant['city']} | "
        f"{restaurant['cuisine']} | "
        f"Rating: {restaurant['rating']}"
    )


    st.subheader("Overall Business Performance")

    col1, col2, col3 = st.columns(3)

    col1.metric(
        "Total Delivered GMV",
        f"₹{restaurant['delivered_gmv'] / 100000:.2f} L"
    )

    col2.metric(
        "Total Delivered Orders",
        f"{int(restaurant['delivered_orders']):,}"
    )

    col3.metric(
        "Overall Average Order Value",
        f"₹{restaurant['average_order_value']:,.2f}"
    )

    st.divider()

    st.info(
        "This overview presents the restaurant's overall "
        "business performance across the available dataset."
    )


    st.divider()


    tab_sales, tab_ads, tab_orders = st.tabs(
        ["Sales", "Advertising", "Orders"]
    )

    with tab_sales:

        # SALES
        st.header("Performance Comparison")

        # --------------------------------
        # Monthly Performance Comparison
        # --------------------------------

        st.subheader("Month-on-Month Business Performance")

        mom_data = get_restaurant_mom_comparison(restaurant_id)

        if not mom_data.empty:

            mom = mom_data.iloc[0]

            current_label = (
                f"{pd.to_datetime(mom['current_start']):%b %Y}"
            )

            previous_label = (
                f"{pd.to_datetime(mom['previous_start']):%b %Y}"
            )

            st.caption(
                f"Comparing {current_label} "
                f"({pd.to_datetime(mom['current_start']):%d %b}–"
                f"{pd.to_datetime(mom['current_period_end']):%d %b}) "
                f"with {previous_label} "
                f"({pd.to_datetime(mom['previous_start']):%d %b}–"
                f"{pd.to_datetime(mom['previous_period_end']):%d %b}). "
                "Matched-date comparison."
            )

            def calculate_change(current, previous):

                if previous == 0:
                    return None

                return ((current - previous) / previous) * 100

            gmv_change = calculate_change(
                mom["current_gmv"], mom["previous_gmv"]
            )

            orders_change = calculate_change(
                mom["current_orders"], mom["previous_orders"]
            )

            aov_change = calculate_change(
                mom["current_aov"], mom["previous_aov"]
            )

            col1, col2, col3 = st.columns(3)

            col1.metric(
                f"Delivered GMV — {current_label}",
                f"₹{mom['current_gmv']:,.0f}",
                delta=(
                    f"{gmv_change:+.2f}%"
                    if gmv_change is not None
                    else "No previous baseline"
                )
            )

            col2.metric(
                f"Delivered Orders — {current_label}",
                f"{int(mom['current_orders']):,}",
                delta=(
                    f"{orders_change:+.2f}%"
                    if orders_change is not None
                    else "No previous baseline"
                )
            )

            col3.metric(
                f"Average Order Value — {current_label}",
                f"₹{mom['current_aov']:,.2f}",
                delta=(
                    f"{aov_change:+.2f}%"
                    if aov_change is not None
                    else "No previous baseline"
                )
            )

        else:
            st.info(
                "No monthly comparison data is available "
                "for this restaurant."
            )

        st.divider()

        # --------------------------------
        # Historical Monthly Trends
        # --------------------------------

        st.subheader("Historical Sales Performance")

        monthly_data = get_restaurant_monthly_performance(
            restaurant_id
        )

        if not monthly_data.empty:

            monthly_data["month"] = month_labels(monthly_data["month"])

            col1, col2 = st.columns(2)

            with col1:

                fig_gmv = px.line(
                    monthly_data,
                    x="month",
                    y="delivered_gmv",
                    markers=True,
                    title="Monthly Delivered GMV",
                    labels={
                        "month": "Month",
                        "delivered_gmv": "GMV (₹)"
                    }
                )

                st.plotly_chart(
                    fig_gmv,
                    use_container_width=True
                )

            with col2:

                fig_orders = px.bar(
                    monthly_data,
                    x="month",
                    y="delivered_orders",
                    title="Monthly Delivered Orders",
                    labels={
                        "month": "Month",
                        "delivered_orders": "Orders"
                    }
                )

                st.plotly_chart(
                    fig_orders,
                    use_container_width=True
                )

            st.subheader("Average Order Value Trend")

            fig_aov = px.line(
                monthly_data,
                x="month",
                y="average_order_value",
                markers=True,
                title="Monthly Average Order Value",
                labels={
                    "month": "Month",
                    "average_order_value": "AOV (₹)"
                }
            )

            st.plotly_chart(
                fig_aov,
                use_container_width=True
            )

        else:
            st.info(
                "No historical sales performance data is available."
            )

        st.divider()

    with tab_ads:

        # ==========================================
        # ADVERTISING PERFORMANCE
        # ==========================================

        st.subheader("Click-through and conversion rate")

        selected_restaurant_id = restaurant_id

        ad_data = get_restaurant_advertising_performance(selected_restaurant_id)
        conversion_data = get_restaurant_conversion_rate(selected_restaurant_id)
        roas_data = get_restaurant_roas(selected_restaurant_id)

        if not ad_data.empty:

            ad_data["month"] = month_labels(ad_data["month"])
            rates = ad_data.copy()

            if not conversion_data.empty:
                conversion_data["month"] = month_labels(conversion_data["month"])
                rates = rates.merge(
                    conversion_data[["month", "conversion_rate"]],
                    on="month", how="left"
                )

            fig = go.Figure()

            for column, name in [
                ("ctr", "Click-through rate"),
                ("conversion_rate", "Conversion rate"),
            ]:
                if column in rates:
                    fig.add_trace(go.Scatter(
                        x=rates["month"], y=rates[column], name=name,
                        mode="lines+markers", line=dict(width=3),
                        marker=dict(size=10), hovertemplate="%{y:.2f}%"
                    ))

            fig.update_layout(
                hovermode="x unified",
                yaxis=dict(title="%", rangemode="tozero"),
                legend=dict(orientation="h", y=1.15)
            )
            show_chart(fig)

            st.caption(
                "Click-through: ad views that became clicks. "
                "Conversion: clicks that became delivered orders."
            )

            st.subheader("Impressions and clicks")

            fig = go.Figure()
            fig.add_trace(go.Bar(
                x=ad_data["month"], y=ad_data["impressions"], name="Impressions"
            ))
            fig.add_trace(go.Scatter(
                x=ad_data["month"], y=ad_data["total_clicks"], name="Clicks",
                yaxis="y2", mode="lines+markers", line=dict(width=3)
            ))
            fig.update_layout(
                yaxis=dict(title="Impressions"),
                yaxis2=dict(
                    title="Clicks", overlaying="y", side="right",
                    rangemode="tozero", showgrid=False
                ),
                hovermode="x unified",
                legend=dict(orientation="h", y=1.15)
            )
            show_chart(fig)

        else:
            st.info("No advertising performance data available.")

        st.divider()

    with tab_orders:

        # ==========================================
        # ORDER STATUS DISTRIBUTION
        # ==========================================

        st.subheader("Order Status Distribution")

        status_data = get_restaurant_order_status(selected_restaurant_id)

        if not status_data.empty:
            status_data["percentage"] = (
                                                status_data["total_orders"] /
                                                status_data["total_orders"].sum()
                                        ) * 100

            status_data["category"] = "Orders"

            fig = px.bar(
                status_data,
                x="percentage",
                y="category",
                color="status",
                orientation="h",
                title="Order Status Distribution",
                text=status_data["percentage"].round(2).astype(str) + "%",
                barmode="stack"
            )

            fig.update_layout(
                xaxis_title="Percentage of Orders",
                yaxis_title="",
                xaxis=dict(range=[0, 100])
            )

            st.plotly_chart(fig, use_container_width=True)

        else:
            st.info("No order status data available.")

        st.divider()

    with tab_ads:

        # ==========================================
        # ADVERTISING SPEND VS DELIVERED GMV
        # ==========================================

        st.subheader("Advertising Spend vs Delivered GMV")

        spend_gmv_data = get_restaurant_spend_vs_gmv(selected_restaurant_id)

        if not spend_gmv_data.empty:

            spend_gmv_data["month"] = month_labels(spend_gmv_data["month"])

            fig = go.Figure()

            fig.add_trace(
                go.Bar(
                    x=spend_gmv_data["month"],
                    y=spend_gmv_data["ad_spend"],
                    name="Advertising Spend"
                )
            )

            fig.add_trace(
                go.Scatter(
                    x=spend_gmv_data["month"],
                    y=spend_gmv_data["delivered_gmv"],
                    name="Delivered GMV",
                    mode="lines+markers",
                    yaxis="y2"
                )
            )

            fig.update_layout(
                title="Monthly Advertising Spend vs Delivered GMV",
                xaxis_title="Month",
                yaxis=dict(title="Advertising Spend (₹)"),
                yaxis2=dict(
                    title="Delivered GMV (₹)",
                    overlaying="y",
                    side="right"
                ),
                hovermode="x unified"
            )

            st.plotly_chart(fig, use_container_width=True)

        else:
            st.info("No advertising spend or GMV data available.")

        st.divider()

        # ==========================================
        # ATTRIBUTED ROAS
        # ==========================================

        st.subheader("Advertising Return on Investment (ROAS)")

        if not roas_data.empty:

            roas_data["month"] = month_labels(roas_data["month"])

            full = roas_data[
                ~roas_data["month"].str.contains("(", regex=False)
            ].dropna(subset=["roas"])

            if not full.empty:
                last = full.iloc[-1]
                st.info(
                    f"In {last['month']}, every ₹1 spent on ads was linked to "
                    f"₹{last['roas']:.2f} in orders that followed a click. "
                    "Some of these orders may have happened without the ad."
                )

            fig = px.line(
                roas_data,
                x="month",
                y="roas",
                markers=True,
                title="Monthly Attributed ROAS"
            )

            fig.update_layout(
                xaxis_title="Month",
                yaxis_title="ROAS (x)",
                hovermode="x unified"
            )

            st.plotly_chart(fig, use_container_width=True)

        else:
            st.info("No attributed ROAS data available.")

else:
    st.warning("No restaurant data found.")