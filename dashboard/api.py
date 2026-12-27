
from datetime import date
from decimal import Decimal

import pandas as pd
from fastapi import FastAPI
from pydantic import BaseModel

from ai_analyst import ask

app = FastAPI()


class Question(BaseModel):
    question: str


def headline(data):
    """First cell of the result, converted to a JSON-friendly value."""
    if data is None or data.empty:
        return None

    value = data.iloc[0, 0]

    if pd.isna(value):
        return None

    if isinstance(value, Decimal):
        return float(value)

    if isinstance(value, date):
        return value.isoformat()

    return value.item() if hasattr(value, "item") else value


@app.post("/api/ask")
def ask_endpoint(body: Question):
    result = ask(body.question)
    data = result["data"]

    return {
        "answer": result["answer"],
        "value": headline(data),
        "sql": result["sql"] if data is not None else None,
    }
