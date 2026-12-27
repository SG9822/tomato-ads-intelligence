import streamlit as st
import pandas as pd
import plotly.express as px

from ai_analyst import ask

# --------------------------------------------------
# PAGE CONFIGURATION
# --------------------------------------------------

st.set_page_config(
    page_title="Tomato Ads Intelligence | AI Analyst",
    page_icon="🍅",
    layout="wide"
)

# Preserve AI results across Streamlit reruns
if "analysis_result" not in st.session_state:
    st.session_state.analysis_result = None

# --------------------------------------------------
# PAGE HEADER
# --------------------------------------------------

st.title("🍅 Tomato Ads Intelligence")
st.subheader("AI Business Analyst")

st.markdown(
    """
    Ask business questions about restaurant sales,
    advertising performance, campaigns and customer behaviour.

    The AI Analyst will generate SQL, execute a safe read-only
    query and explain the results.
    """
)

st.divider()

# --------------------------------------------------
# QUESTION INPUT
# --------------------------------------------------

st.markdown("### Ask your business question")

with st.form("ai_question_form"):
    question = st.text_area(
        "Enter your question",
        placeholder="Example: Which city has the highest advertising CTR?",
        height=100
    )

    submitted = st.form_submit_button(
        "Analyse",
        type="primary",
        use_container_width=True
    )

# --------------------------------------------------
# AI ANALYSIS
# --------------------------------------------------

if submitted:
    st.session_state.analysis_result = None

    if not question.strip():
        st.warning("Please enter a business question.")

    else:
        with st.spinner("Analysing your question..."):
            st.session_state.analysis_result = ask(question.strip())

# --------------------------------------------------
# SHOW THE SAVED RESULT
# --------------------------------------------------

result = st.session_state.analysis_result

if result:
    st.divider()
    st.markdown("### Analysis Result")

    # AI-generated business explanation
    st.write(result["answer"])

    # Headline result
    data = result.get("data")

    if data is not None and not data.empty:
        numeric_columns = data.select_dtypes(
            include="number"
        ).columns.tolist()

        if len(data) == 1 and numeric_columns:
            metric_column = numeric_columns[0]

            st.metric(
                label=metric_column.replace("_", " ").title(),
                value=f"{data.iloc[0][metric_column]:,.2f}"
            )

        # Results table
        st.markdown("### Query Results")
        st.dataframe(
            data,
            use_container_width=True
        )



        # --------------------------------------------------
        # DYNAMIC CHART GENERATION
        # --------------------------------------------------

        st.markdown("### Visual Analysis")

        numeric_columns = data.select_dtypes(
            include="number"
        ).columns.tolist()

        categorical_columns = data.select_dtypes(
            exclude="number"
        ).columns.tolist()

        if len(data) >= 2 and numeric_columns and categorical_columns:

            x_column = categorical_columns[0]

            # Prioritise percentage and rate metrics
            percentage_columns = [
                col for col in numeric_columns
                if any(keyword in col.lower()
                       for keyword in ["ctr", "rate", "percent", "roas"])
            ]

            default_metric = (
                percentage_columns[0]
                if percentage_columns
                else numeric_columns[0]
            )

            col1, col2 = st.columns(2)

            with col1:
                chart_metrics = st.multiselect(
                    "Select metrics",
                    options=numeric_columns,
                    default=numeric_columns,
                    format_func=lambda x: x.replace("_", " ").title()
                )

            with col2:
                chart_type = st.selectbox(
                    "Select chart type",
                    options=["Bar Chart", "Line Chart"]
                )

            # One chart per metric, so small rates stay visible
            x_label = x_column.replace("_", " ").title()

            for metric in chart_metrics:
                metric_label = metric.replace("_", " ").title()
                title = f"{metric_label} by {x_label}"

                if chart_type == "Bar Chart":
                    fig = px.bar(
                        data, x=x_column, y=metric,
                        title=title, text_auto=".3s"
                    )
                else:
                    fig = px.line(
                        data, x=x_column, y=metric,
                        title=title, markers=True
                    )

                fig.update_yaxes(rangemode="tozero")
                fig.update_layout(
                    xaxis_title=x_label,
                    yaxis_title=metric_label
                )

                st.plotly_chart(fig, use_container_width=True)

        else:
            st.info(
                "A chart is not available for this result. "
                "Try a question that returns multiple rows and includes a category and numeric metric."
            )



    # Generated SQL
    if result.get("sql"):
        with st.expander("View Generated SQL"):
            st.code(
                result["sql"],
                language="sql"
            )