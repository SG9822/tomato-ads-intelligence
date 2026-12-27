
import os

import pandas as pd
import sqlglot
from sqlalchemy import create_engine, text
from sqlglot import exp

from database import database_url


ai_engine = create_engine(
    database_url.set(
        username=os.getenv("AI_DB_USER"),
        password=os.getenv("AI_DB_PASSWORD"),
    ),
    pool_pre_ping=True,
)

MAX_ROWS = 200

BLOCKED_FUNCTIONS = {
    "pg_read_file",
    "pg_read_binary_file",
    "pg_ls_dir",
    "pg_sleep",
    "dblink",
    "dblink_exec",
    "set_config",
    "lo_import",
    "lo_export",
    "query_to_xml",
    "table_to_xml",
    "schema_to_xml",
    "database_to_xml",
}


def validate_sql(sql):
    """Allow one SELECT query referencing mart tables only."""

    if not isinstance(sql, str) or not sql.strip():
        raise ValueError("SQL query cannot be empty.")

    statements = [s for s in sqlglot.parse(sql, read="postgres") if s]

    if len(statements) != 1 or not isinstance(statements[0], exp.Query):
        raise ValueError("Only a single SELECT query is allowed.")

    tree = statements[0]

    if tree.find(exp.Insert, exp.Update, exp.Delete, exp.Into, exp.Lock):
        raise ValueError("Queries that change or lock data are not allowed.")

    cte_names = {
        cte.alias_or_name.lower()
        for cte in tree.find_all(exp.CTE)
    }

    for table in tree.find_all(exp.Table):
        is_cte = (
            not table.db
            and not table.catalog
            and table.name.lower() in cte_names
        )

        if not is_cte:
            if table.db.lower() != "mart" or table.catalog:
                raise ValueError(f"Table not allowed: {table.name}")

    for func in tree.find_all(exp.Func):
        function_name = func.sql_name().lower()

        if isinstance(func, exp.Anonymous):
            function_name = func.name.lower()

        if (
            function_name in BLOCKED_FUNCTIONS
            or function_name.startswith("pg_")
        ):
            raise ValueError(f"Function not allowed: {function_name}")

    return tree.sql(dialect="postgres")


def run_safe_query(sql):
    """Validate and execute SQL in a read-only transaction."""

    safe_sql = validate_sql(sql)

    with ai_engine.connect() as connection:
        with connection.begin():
            connection.execute(text("SET TRANSACTION READ ONLY"))
            connection.execute(text("SET LOCAL statement_timeout = '10s'"))

            result = connection.execute(text(safe_sql))

            columns = result.keys()
            rows = result.fetchmany(MAX_ROWS + 1)

            if len(rows) > MAX_ROWS:
                rows = rows[:MAX_ROWS]

            return pd.DataFrame.from_records(
                [tuple(r) for r in rows],
                columns=list(columns),
                coerce_float=True,
            )
