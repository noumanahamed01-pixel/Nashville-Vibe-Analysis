-- This file contains the SQL statements to create the tables for the raw schema.
CREATE TABLE IF NOT EXISTS raw.business (
    address VARCHAR(150),
    attributes TEXT,
    business_id VARCHAR(50) PRIMARY KEY,
    categories TEXT,
    city VARCHAR(50),
    hours TEXT,
    is_open BIGINT,
    latitude NUMERIC,
    longitude NUMERIC,
    name VARCHAR(150),
    postal_code VARCHAR(20),
    review_count BIGINT,
    stars NUMERIC,
    state VARCHAR(50),
    _rescued_data TEXT
);

CREATE TABLE IF NOT EXISTS raw.checkin (
    business_id VARCHAR(50) PRIMARY KEY,
    date TEXT,
    _rescued_data TEXT
);

CREATE TABLE IF NOT EXISTS raw.review (
    business_id VARCHAR(50),
    cool BIGINT,
    date VARCHAR(50),
    funny BIGINT,
    review_id VARCHAR(50) PRIMARY KEY,
    stars NUMERIC,
    text TEXT,
    useful BIGINT,
    user_id VARCHAR(50),
    _rescued_data TEXT
);

CREATE TABLE IF NOT EXISTS raw.tip (
    business_id VARCHAR(50),
    compliment_count BIGINT,
    date VARCHAR(50),
    text TEXT,
    user_id VARCHAR(50),
    _rescued_data TEXT
);

CREATE TABLE IF NOT EXISTS raw.user (
    average_stars DOUBLE PRECISION,
    compliment_cool BIGINT,
    compliment_cute BIGINT,
    compliment_funny BIGINT,
    compliment_hot BIGINT,
    compliment_list BIGINT,
    compliment_more BIGINT,
    compliment_note BIGINT,
    compliment_photos BIGINT,
    compliment_plain BIGINT,
    compliment_profile BIGINT,
    compliment_writes BIGINT,
    cool BIGINT,
    elite TEXT,
    fans BIGINT,
    friends TEXT,
    funny BIGINT,
    name VARCHAR(100),
    review_count BIGINT,
    useful BIGINT,
    user_id VARCHAR(50) PRIMARY KEY,
    yelping_since VARCHAR(50),
    _rescued_data TEXT
);