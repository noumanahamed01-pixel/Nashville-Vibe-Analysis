-- This file contains the SQL statements to create the necessary schemas for the data warehouse.
create schema if not exists raw; -- Schema for raw data ingested from various sources
create schema if not exists core; -- Schema for core business entities and dimensions
create schema if not exists mart; -- Schema for the data mart containing aggregated data for reporting
create schema if not exists ops; -- Schema for operational data and temporary tables