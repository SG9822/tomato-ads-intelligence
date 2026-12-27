
import json
import os
import sys
from pathlib import Path

from dotenv import load_dotenv
from google import genai
from google.genai import types

from database import get_schema_text
from sql_safety import run_safe_query


# Load environment variables from project root
PROJECT_ROOT = Path(__file__).resolve().parent.parent
load_dotenv(PROJECT_ROOT / ".env")

MODEL = "gemini-3.1-flash-lite"

METRICS = (Path(__file__).parent / "metrics.yaml").read_text(
    encoding="utf-8"
)


def ask_gemini(prompt, as_json=False):
    """Send a prompt to Gemini and return its response."""

    api_key = os.getenv("GEMINI_API_KEY")

    if not api_key:
        raise ValueError("GEMINI_API_KEY is missing from .env")

    client = genai.Client(api_key=api_key)

    config = types.GenerateContentConfig(
        temperature=0,
        response_mime_type="application/json" if as_json else "text/plain",
    )

    response = client.models.generate_content(
        model=MODEL,
        contents=prompt,
        config=config,
    )

    if not response.text:
        raise ValueError("Gemini returned an empty response.")

    return response.text


def plan_query(question):
    """Ask Gemini to query, clarify, or refuse."""

    prompt = f"""
You are an expert PostgreSQL analytics analyst.

Use only the database schema and metric definitions provided below.

DATABASE SCHEMA:
{get_schema_text()}

BUSINESS METRIC DEFINITIONS:
{METRICS}

Your task:
Understand the user's business question and decide whether it can
be answered using the available data.

Return valid JSON with exactly these keys:
"action", "sql", "message"

Rules:
1. If answerable, action must be "query".
   Make the first column of the first row the headline label or number.
   Generate one PostgreSQL SELECT statement.
   Use only tables in the mart schema.
   Set message to an empty string.

2. If the question is ambiguous, action must be "clarify".
   Ask one concise clarification question in message.
   Set sql to null.

3. If the question requests data modification or cannot be answered
   from the available data, action must be "refuse".
   Explain briefly in message.
   Set sql to null.

4. Follow the business metric definitions exactly.
5. Do not invent columns or tables.
6. Do not use dim_date.week_number for the project week numbering.
7. Do not generate INSERT, UPDATE, DELETE, DROP, ALTER or other
   data-modification statements.
8. Never directly join raw fact_ad_impressions and fact_ad_clicks
   before aggregation. This causes fan-out and inflated impressions.

9. For CTR, aggregate impressions and clicks separately at the
   campaign_key and date_key level before joining them.

10. Calculate city CTR using total clicks divided by total
    impressions, multiplied by 100. Never average individual CTRs.

11. Never directly join raw fact_orders and fact_ad_clicks
    when aggregating both sales and advertising metrics.

12. Aggregate each fact table independently at the required
    business entity level before joining.

13. For restaurant-level advertising and sales comparisons,
    aggregate fact_ad_clicks and fact_orders separately
    by restaurant_key, then join through dim_restaurant.

14. Avoid unnecessary joins and intermediate row multiplication.

USER QUESTION:
{question}
"""

    response = ask_gemini(prompt, as_json=True)
    plan = json.loads(response)

    if not isinstance(plan, dict):
        raise ValueError("Gemini returned an invalid plan.")

    if not all(key in plan for key in ("action", "sql", "message")):
        raise ValueError("Gemini response is missing required fields.")

    if plan["action"] not in ("query", "clarify", "refuse"):
        raise ValueError("Gemini returned an unsupported action.")

    if plan["action"] == "query":
        if not isinstance(plan["sql"], str) or not plan["sql"].strip():
            raise ValueError("Gemini did not provide a valid SQL query.")

    return plan


def ask(question):
    """Generate SQL, execute safely, and explain the results."""

    sql = None
    data = None

    try:
        plan = plan_query(question)

        if plan["action"] in ("clarify", "refuse"):
            return {
                "answer": plan["message"],
                "sql": None,
                "data": None,
            }

        sql = plan["sql"]
        data = run_safe_query(sql)

        answer = ask_gemini(
            "Answer in no more than 2 sentences using only these results. "
            "Do not claim causation. If no rows are returned, say so.\n"
            f"Question: {question}\n"
            f"SQL: {sql}\n"
            f"Results (first 30 rows):\n"
            f"{data.head(30).to_string(index=False)}"
        )

        return {
            "answer": answer,
            "sql": sql,
            "data": data,
        }

    except Exception as error:
        print(f"AI analyst error: {error}", file=sys.stderr)

        return {
            "answer": "I couldn't answer that. Please rephrase or try again.",
            "sql": sql,
            "data": None,
        }


if __name__ == "__main__":
    question = " ".join(sys.argv[1:])

    if not question:
        print("Please provide a business question.")
        sys.exit(1)

    result = ask(question)

    for key, value in result.items():
        print(f"\n{key.upper()}:\n{value}")
