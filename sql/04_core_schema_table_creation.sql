-- This file contains the SQL statements to create the tables for the core schema.
CREATE TABLE IF NOT EXISTS core.business (
    address VARCHAR(150),
    attributes TEXT,
    business_id VARCHAR(50) PRIMARY KEY,
    categories TEXT,
    city VARCHAR(50),
    hours TEXT,
    is_open BOOLEAN,
    latitude DECIMAL(9, 6),
    longitude DECIMAL(9, 6),
    name VARCHAR(150),
    postal_code VARCHAR(20),
    review_count INTEGER,
    stars DECIMAL(2, 1),
    state VARCHAR(150),
    _rescued_data TEXT
);

CREATE TABLE IF NOT EXISTS core.checkin (
    business_id VARCHAR(50),
    date TIMESTAMP,
    _rescued_data TEXT,
    PRIMARY KEY (business_id, date)
);

CREATE TABLE IF NOT EXISTS core.review (
    business_id VARCHAR(50),
    cool INTEGER,
    date TIMESTAMP,
    funny INTEGER,
    review_id VARCHAR(50) PRIMARY KEY,
    stars DECIMAL(2, 1),
    text TEXT,
    useful INTEGER,
    user_id VARCHAR(100),
    _rescued_data TEXT
);

CREATE TABLE IF NOT EXISTS core.tip (
    tip_id SERIAL PRIMARY KEY,
    business_id VARCHAR(50),
    compliment_count INTEGER,
    date TIMESTAMP,
    text TEXT,
    user_id VARCHAR(100),
    _rescued_data TEXT
);

CREATE TABLE IF NOT EXISTS core.user (
    average_stars DECIMAL(3, 2),
    compliment_cool INTEGER,
    compliment_cute INTEGER,
    compliment_funny INTEGER,
    compliment_hot INTEGER,
    compliment_list INTEGER,
    compliment_more INTEGER,
    compliment_note INTEGER,
    compliment_photos INTEGER,
    compliment_plain INTEGER,
    compliment_profile INTEGER,
    compliment_writes INTEGER,
    cool INTEGER,
    elite TEXT,
    fans INTEGER,
    friends TEXT,
    funny INTEGER,
    name VARCHAR(200),
    review_count INTEGER,
    useful INTEGER,
    user_id VARCHAR(150) PRIMARY KEY,
    yelping_since TIMESTAMP,
    _rescued_data TEXT
);