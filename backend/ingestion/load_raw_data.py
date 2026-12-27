
import os
import csv
import re
from pathlib import Path

import psycopg2
from psycopg2 import sql
from dotenv import load_dotenv


# ==================================================
# 1. PROJECT CONFIGURATION
# ==================================================

PROJECT_ROOT = Path(__file__).resolve().parents[2]
DATA_FOLDER = PROJECT_ROOT / "data" / "raw"

load_dotenv(PROJECT_ROOT / ".env")

DATASETS = {
    "orders.csv": "orders",
    "restaurants.csv": "restaurants",
    "campaigns.csv": "campaigns",
    "ad_clicks.csv": "ad_clicks",
    "ad_impressions.csv": "ad_impressions",
    "sessions.csv": "sessions",
    "calendar.csv": "calendar"
}


# ==================================================
# 2. DATABASE CONNECTION
# ==================================================

def get_connection():

    required = [
        "DB_HOST",
        "DB_NAME",
        "DB_USER",
        "DB_PASSWORD"
    ]

    missing = [key for key in required if not os.getenv(key)]

    if missing:
        raise ValueError(f"Missing .env variables: {missing}")

    return psycopg2.connect(
        host=os.getenv("DB_HOST"),
        port=int(os.getenv("DB_PORT", 5432)),
        database=os.getenv("DB_NAME"),
        user=os.getenv("DB_USER"),
        password=os.getenv("DB_PASSWORD"),
        connect_timeout=10
    )


# ==================================================
# 3. EXTRACT CSV COLUMN NAMES
# ==================================================

def get_csv_columns(file_path):

    with open(
        file_path,
        "r",
        encoding="utf-8-sig",
        newline=""
    ) as file:

        reader = csv.reader(file)
        columns = next(reader)

    if not columns:
        raise ValueError(f"Empty CSV: {file_path.name}")

    for column in columns:
        if not re.fullmatch(r"[a-zA-Z_][a-zA-Z0-9_]*", column):
            raise ValueError(f"Invalid column name: {column}")

    if len(columns) != len(set(columns)):
        raise ValueError(f"Duplicate columns: {file_path.name}")

    return columns


# ==================================================
# 4. CREATE RAW TABLE
# ==================================================

def create_raw_table(cursor, table_name, columns):

    column_definitions = [
        sql.SQL("{} TEXT").format(sql.Identifier(column))
        for column in columns
    ]

    query = sql.SQL(
        "CREATE TABLE IF NOT EXISTS raw.{} ({})"
    ).format(
        sql.Identifier(table_name),
        sql.SQL(", ").join(column_definitions)
    )

    cursor.execute(query)


# ==================================================
# 5. LOAD CSV INTO POSTGRESQL
# ==================================================

def load_dataset(connection, file_name, table_name):

    file_path = DATA_FOLDER / file_name

    if not file_path.exists():
        raise FileNotFoundError(f"File not found: {file_path}")

    columns = get_csv_columns(file_path)

    with connection.cursor() as cursor:

        # Create table
        create_raw_table(cursor, table_name, columns)

        # Replace previous raw import
        cursor.execute(
            sql.SQL("TRUNCATE TABLE raw.{}").format(
                sql.Identifier(table_name)
            )
        )

        # PostgreSQL bulk loading
        copy_query = sql.SQL(
            """
            COPY raw.{} ({})
            FROM STDIN
            WITH (
                FORMAT CSV,
                HEADER TRUE,
                ENCODING 'UTF8'
            )
            """
        ).format(
            sql.Identifier(table_name),
            sql.SQL(", ").join(
                sql.Identifier(column)
                for column in columns
            )
        )

        with open(
            file_path,
            "r",
            encoding="utf-8-sig",
            newline=""
        ) as csv_file:

            cursor.copy_expert(
                copy_query.as_string(connection),
                csv_file
            )

        cursor.execute(
            sql.SQL("SELECT COUNT(*) FROM raw.{}").format(
                sql.Identifier(table_name)
            )
        )

        loaded_rows = cursor.fetchone()[0]

    return loaded_rows, columns


# ==================================================
# 6. MAIN INGESTION PROCESS
# ==================================================

def main():

    print("\n" + "=" * 60)
    print("       TOMATO ADS - RAW DATA INGESTION")
    print("=" * 60)

    if not DATA_FOLDER.exists():
        raise FileNotFoundError(
            f"Data folder does not exist: {DATA_FOLDER}"
        )

    connection = get_connection()

    try:

        print("\nPostgreSQL connection successful!")
        print("Database:", os.getenv("DB_NAME"))

        total_rows = 0

        for file_name, table_name in DATASETS.items():

            print("\n" + "-" * 50)
            print("Processing:", file_name)

            try:

                loaded_rows, columns = load_dataset(
                    connection,
                    file_name,
                    table_name
                )

                # Commit each successful dataset
                connection.commit()

                total_rows += loaded_rows

                print("Status: SUCCESS")
                print("Destination: raw." + table_name)
                print("Columns:", len(columns))
                print("Rows loaded:", f"{loaded_rows:,}")

            except Exception:

                connection.rollback()
                print("FAILED:", file_name)
                raise

        print("\n" + "=" * 60)
        print("ALL DATASETS LOADED SUCCESSFULLY")
        print("Total rows loaded:", f"{total_rows:,}")
        print("=" * 60)

    finally:
        connection.close()


if __name__ == "__main__":
    main()
