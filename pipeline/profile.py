import os
import sys
import warnings
import pandas as pd
import psycopg2
from dotenv import load_dotenv

# Suppress pandas warning about using a raw psycopg2 connection
warnings.filterwarnings("ignore", message='pandas only supports SQLAlchemy connectable (engine/connection) or database string URI for PostgreSQL, MySQL, SQLite, and Oracle. Using a raw DBAPI connection is not recommended and will be deprecated in a future version.')

# Load environment variables from .env file
load_dotenv()

DB_CONFIG = {
    "dbname": os.getenv("PGDATABASE"),
    "user": os.getenv("PGUSER"),
    "password": os.getenv("PGPASSWORD"),
    "host": os.getenv("PGHOST"),
    "port": os.getenv("PGPORT"),
}

EXPECTED_TABLES = [
    "business",
    "checkin",
    "review",
    "tip",
    "user",
]


def validate_db_config():
    missing = [key for key, value in DB_CONFIG.items() if not value]
    if missing:
        raise ValueError(f"Missing database environment variables for: {', '.join(missing)}")


def profile_schema(schema="core"):
    validate_db_config()
    conn = None
    summary = []
    # existing connection &summary setup ...
    failed_tables = []

    try:
        conn = psycopg2.connect(**DB_CONFIG)

        for table in EXPECTED_TABLES:
            print(f"\n--- Profiling: {schema}.{table} ---", flush=True)
            try:
                # Double-quote identifiers so reserved words like "user" work safely
                query = f'SELECT * FROM "{schema}"."{table}";'
                df = pd.read_sql_query(query, conn)

                row_count = len(df)
                col_count = len(df.columns)
                nulls_count = df.isnull().sum()
                nulls_percentage = (df.isnull().mean() * 100).round(2)
                total_nulls = int(nulls_count.sum())
                duplicate_rows = int(df.duplicated().sum())

                print(f"Columns ({col_count}): {df.columns.tolist()}")
                print(f"Total rows: {row_count}")
                print(f"Duplicate rows: {duplicate_rows}")
                print(f"Total nulls count: {total_nulls}\n")
                print("Nulls by column:")
                null_report = pd.DataFrame({
                    "null_count": nulls_count,
                    "null_pct": nulls_percentage,
                })
                print(null_report)

                summary.append({
                    "table_name": table,
                    "column_count": col_count,
                    "duplicate": duplicate_rows,
                    "total_rows": row_count,
                    "null_count": total_nulls,
                })

            except Exception as e:
                print(f"Error profiling {schema}.{table}: {e}")
                conn.rollback()
                failed_tables.append(table)

        # Print summary as a DataFrame (matches your Excel layout)
        if summary:
            summary_df = pd.DataFrame(summary)
            print("\n=== SUMMARY ===")
            print(summary_df.to_string(index=False))
        if failed_tables:
            print(f"\nFailed to profile tables: {', '.join(failed_tables)}")
            return False

    except Exception as e:
        print(f"Database connection error: {e}")
        return False
    finally:
        if conn:
            conn.close()
            
    return True


if __name__ == "__main__":
    target_schema = sys.argv[1] if len(sys.argv) > 1 else "core"
    success = profile_schema(target_schema)
    sys.exit(0 if success else 1)