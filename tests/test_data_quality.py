import os
import psycopg2
import pytest
from dotenv import load_dotenv

load_dotenv()

DB_CONFIG = {
    "dbname": os.getenv("PGDATABASE"),
    "user": os.getenv("PGUSER"),
    "password": os.getenv("PGPASSWORD"),
    "host": os.getenv("PGHOST"),
    "port": os.getenv("PGPORT"),
}


@pytest.fixture(scope="module")
def conn():
    missing = [key for key, value in DB_CONFIG.items() if not value]
    if missing:
        pytest.fail(f"Missing database environment variables: {', '.join(missing)}")

    connection = psycopg2.connect(**DB_CONFIG)
    yield connection
    connection.close()


def fetch_one(conn, query):
    with conn.cursor() as cur:
        cur.execute(query)
        return cur.fetchone()


# --- 1. Grain & Uniqueness Checks ---

def test_business_month_grain_and_row_count(conn):
    """mart.business_month must hold exactly 6,968 businesses × 24 months = 167,232 unique rows."""
    total_rows, distinct_keys = fetch_one(
        conn,
        """
        SELECT COUNT(*), COUNT(DISTINCT (business_id, month_start))
        FROM mart.business_month;
        """,
    )
    assert total_rows == 167232, f"Expected 167,232 rows, got {total_rows}"
    assert total_rows == distinct_keys, "Duplicate (business_id, month_start) keys found"


def test_core_primary_keys_unique(conn):
    """Core entities must have zero duplicate primary keys."""
    for table, pk in [
        ('core.business', 'business_id'),
        ('core.review', 'review_id'),
        ('core."user"', 'user_id'),
    ]:
        total_rows, distinct_pk = fetch_one(
            conn, f"SELECT COUNT(*), COUNT(DISTINCT {pk}) FROM {table};"
        )
        assert total_rows == distinct_pk, f"Duplicate {pk} values found in {table}"


# --- 2. Source Reconciliation (Zero Fanout) ---

def test_review_count_reconciliation(conn):
    """SUM(review_n) in mart.business_month must match 2020-2021 Nashville reviews in core.review."""
    mart_reviews = fetch_one(
        conn, "SELECT COALESCE(SUM(review_n), 0) FROM mart.business_month;"
    )[0]
    source_reviews = fetch_one(
        conn,
        """
        SELECT COUNT(*)
        FROM core.review r
        JOIN mart.v_business b USING (business_id)
        WHERE r.date >= DATE '2020-01-01'
          AND r.date <  DATE '2022-01-01';
        """,
    )[0]
    assert mart_reviews == source_reviews, (
        f"Review mismatch: mart={mart_reviews}, source={source_reviews}"
    )


def test_elite_2021_total_reviews(conn):
    """mart.elite_2021 must account for all 44,984 Nashville 2021 reviews (stars 1-5)."""
    total_elite_view = fetch_one(
        conn,
        "SELECT COALESCE(SUM(listed_n + unlisted_n + unknown_n), 0) FROM mart.elite_2021;",
    )[0]
    assert total_elite_view == 44984, f"Expected 44,984 rows, got {total_elite_view}"


# --- 3. NULL & Range Checks ---

def test_review_stars_valid_range(conn):
    """All core.review stars must be non-null and within 1 to 5."""
    invalid_count = fetch_one(
        conn,
        """
        SELECT COUNT(*)
        FROM core.review
        WHERE stars IS NULL OR stars NOT IN (1, 2, 3, 4, 5);
        """,
    )[0]
    assert invalid_count == 0, f"Found {invalid_count} reviews with invalid star ratings"


def test_business_month_non_negative_counts(conn):
    """Counts in mart.business_month cannot be negative or NULL."""
    bad_rows = fetch_one(
        conn,
        """
        SELECT COUNT(*)
        FROM mart.business_month
        WHERE review_n IS NULL OR review_n < 0;
        """,
    )[0]
    assert bad_rows == 0, f"Found {bad_rows} rows with negative or NULL review_n"


def test_open_rate_summary_reconciles(conn):
    """open + closed + unknown must equal total_businesses in mart.open_rate_summary."""
    total, open_n, closed_n, unknown_n = fetch_one(
        conn,
        """
        SELECT total_businesses, open_businesses, closed_businesses, unknown_status_businesses
        FROM mart.open_rate_summary;
        """,
    )
    assert open_n + closed_n + unknown_n == total, (
        f"Status buckets ({open_n} + {closed_n} + {unknown_n}) do not sum to {total}"
    )


def test_priority_welch_df_positive(conn):
    """Welch-Satterthwaite degrees of freedom must be positive wherever populated."""
    invalid_df = fetch_one(
        conn,
        """
        SELECT COUNT(*)
        FROM mart.priority
        WHERE welch_df IS NOT NULL AND welch_df <= 0;
        """,
    )[0]
    assert invalid_df == 0, f"Found {invalid_df} rows with non-positive welch_df"


def test_priority_status_values(conn):
    """mart.priority status must contain only the three expected labels."""
    unexpected = fetch_one(
        conn,
        """
        SELECT COUNT(*)
        FROM mart.priority
        WHERE status NOT IN ('Strong Signal', 'Flagged', 'Normal')
           OR status IS NULL;
        """,
    )[0]
    assert unexpected == 0, f"Found {unexpected} rows with unexpected status values"