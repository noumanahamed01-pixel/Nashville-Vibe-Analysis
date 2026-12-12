# pipeline/transformation.py

import os #os module provides a way of using operating system dependent functionality like reading or writing to the file system, interacting with environment variables, and executing shell commands.
import psycopg2 #postgres database adapter for python 
from dotenv import load_dotenv #dotenv is a python library that allows you to read key-value pairs from a .env file and set them as environment variables.


def connect_db():
    load_dotenv()
    return psycopg2.connect(
        dbname=os.getenv("PGDATABASE"),
        user=os.getenv("PGUSER"),
        password=os.getenv("PGPASSWORD"),
        host=os.getenv("PGHOST"),
        port=os.getenv("PGPORT"),
    )


def run_transformations():
    queries = { # convert "null" string to actual NULL value for _rescued_data column and insert data into core tables from raw tables with appropriate type casting and conflict handling.
        
        "business": """
            INSERT INTO core.business (
                address, attributes, business_id, categories, city, hours,
                is_open, latitude, longitude, name, postal_code,
                review_count, stars, state, _rescued_data
            )
            SELECT
                address,
                attributes,
                business_id,
                categories,
                city,
                hours,
                is_open::integer::boolean,
                latitude::decimal(9, 6),
                longitude::decimal(9, 6),
                name,
                postal_code,
                review_count::integer,
                stars::decimal(2, 1),
                state,
                NULLIF(TRIM(_rescued_data), 'null') AS _rescued_data
            FROM raw.business
            ON CONFLICT (business_id) DO UPDATE
            SET
                address = EXCLUDED.address,
                attributes = EXCLUDED.attributes,
                categories = EXCLUDED.categories,
                city = EXCLUDED.city,
                hours = EXCLUDED.hours,
                is_open = EXCLUDED.is_open,
                latitude = EXCLUDED.latitude,
                longitude = EXCLUDED.longitude,
                name = EXCLUDED.name,
                postal_code = EXCLUDED.postal_code,
                review_count = EXCLUDED.review_count,
                stars = EXCLUDED.stars,
                state = EXCLUDED.state,
                _rescued_data = EXCLUDED._rescued_data;
        """,
        "checkin": """
            INSERT INTO core.checkin (
                business_id, date, _rescued_data
            )
            SELECT DISTINCT
                business_id,
                NULLIF(TRIM(split_date), '')::timestamp,
                NULLIF(NULLIF(TRIM(_rescued_data), ''), 'null') AS _rescued_data
            FROM raw.checkin,
            LATERAL unnest(string_to_array(date, ',')) AS split_date
            WHERE NULLIF(TRIM(split_date), '') IS NOT NULL
            ON CONFLICT (business_id, date) DO UPDATE
            SET 
                _rescued_data = EXCLUDED._rescued_data;
        """,
        "review": """
            INSERT INTO core.review (
                business_id, cool, date, funny, review_id,
                stars, text, useful, user_id, _rescued_data
            )
            SELECT
                business_id,
                cool::integer,
                NULLIF(TRIM(date), '')::timestamp,
                funny::integer,
                review_id,
                stars::decimal(2, 1),
                text,
                useful::integer,
                user_id,
                NULLIF(TRIM(_rescued_data), 'null') AS _rescued_data
            FROM raw.review
            ON CONFLICT (review_id) DO UPDATE
            SET
                business_id = EXCLUDED.business_id,
                cool = EXCLUDED.cool,
                date = EXCLUDED.date,
                funny = EXCLUDED.funny,
                stars = EXCLUDED.stars,
                text = EXCLUDED.text,
                useful = EXCLUDED.useful,
                user_id = EXCLUDED.user_id,
                _rescued_data = EXCLUDED._rescued_data;
        """,
        "tip": """
            TRUNCATE TABLE core.tip RESTART IDENTITY;
            INSERT INTO core.tip (
                business_id, compliment_count, date, text, user_id, _rescued_data
            )
            SELECT
                business_id,
                compliment_count::integer,
                NULLIF(TRIM(date), '')::timestamp,
                text,
                user_id,
                NULLIF(TRIM(_rescued_data), 'null') AS _rescued_data
            FROM raw.tip;
        """,
        "user": """
            TRUNCATE TABLE core.user RESTART IDENTITY;
            INSERT INTO core.user (
                average_stars, compliment_cool, compliment_cute, compliment_funny,
                compliment_hot, compliment_list, compliment_more, compliment_note,
                compliment_photos, compliment_plain, compliment_profile, compliment_writes,
                cool, elite, fans, friends, funny, name, review_count, useful,
                user_id, yelping_since, _rescued_data
            )
            SELECT
                average_stars::decimal(3, 2),
                compliment_cool::integer,
                compliment_cute::integer,
                compliment_funny::integer,
                compliment_hot::integer,
                compliment_list::integer,
                compliment_more::integer,
                compliment_note::integer,
                compliment_photos::integer,
                compliment_plain::integer,
                compliment_profile::integer,
                compliment_writes::integer,
                cool::integer,
                elite,
                fans::integer,
                friends,
                funny::integer,
                name,
                review_count::integer,
                useful::integer,
                user_id,
                NULLIF(TRIM(yelping_since), '')::timestamp,
                NULLIF(TRIM(_rescued_data), 'null') AS _rescued_data
            FROM raw.user
            ON CONFLICT (user_id) DO UPDATE
            SET
                average_stars = EXCLUDED.average_stars,
                compliment_cool = EXCLUDED.compliment_cool,
                compliment_cute = EXCLUDED.compliment_cute,
                compliment_funny = EXCLUDED.compliment_funny,
                compliment_hot = EXCLUDED.compliment_hot,
                compliment_list = EXCLUDED.compliment_list,
                compliment_more = EXCLUDED.compliment_more,
                compliment_note = EXCLUDED.compliment_note,
                compliment_photos = EXCLUDED.compliment_photos,
                compliment_plain = EXCLUDED.compliment_plain,
                compliment_profile = EXCLUDED.compliment_profile,
                compliment_writes = EXCLUDED.compliment_writes,
                cool = EXCLUDED.cool,
                elite = EXCLUDED.elite,
                fans = EXCLUDED.fans,
                friends = EXCLUDED.friends,
                funny = EXCLUDED.funny,
                name = EXCLUDED.name,
                review_count = EXCLUDED.review_count,
                useful = EXCLUDED.useful,
                yelping_since = EXCLUDED.yelping_since,
                _rescued_data = EXCLUDED._rescued_data;
        """,
    }
        
# This block calls connection function, executes sql query, saves the changes and closes the connections.

    conn = None
    try:
        conn = connect_db()
        cursor = conn.cursor()

        for table_name, query in queries.items():
            # Count before
                 cursor.execute(f"SELECT count(*) FROM core.{table_name};")
                 before = cursor.fetchone()[0]
                 print(f"[{table_name}] Before: {before} rows")
        
            # Execute transformation
                 cursor.execute(query)
        
            # Count after
                 cursor.execute(f"SELECT count(*) FROM core.{table_name};")
                 after = cursor.fetchone()[0]
                 print(f"[{table_name}] After: {after} rows")

        conn.commit()
        print("All transformations committed successfully.")
        cursor.close()
    except Exception as e:
        if conn:
            conn.rollback()
        print(f"Error during transformation: {e}")
        raise
    finally:
        if conn:
            conn.close()

if __name__ == "__main__":
    run_transformations()
