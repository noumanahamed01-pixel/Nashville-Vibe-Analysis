# System Architecture Blueprint: Nashville Vibe Analysis

**Document Path:** `docs/architecture.md`  
**Status:** Active Living Document (Baseline Verified — December 8, 2026)  
**Scope:** Completed and verified data architecture, PostgreSQL DDL schemas, and Python ETL transformation pipeline. Components not yet built are intentionally omitted and will be added iteratively as implementation progresses.

## 1. Overview

The **Nashville Vibe Analysis** project is a structured data engineering and analytics pipeline designed to ingest, standardize, and store raw source data in PostgreSQL so it can be reliably queried for downstream analysis of Nashville's local business and community landscape.

The current architecture establishes a two-tier relational warehouse pattern (**Raw Schema** to **Core Analytics Schema**) connected by a Python-based ETL transformation layer. As of December 8, 2026, all foundational database schemas (`02_table_creation.sql` and `04_core_schema_table_creation.sql`) and the core transformation script (`pipeline/transformation.py`) have been designed, debugged, and verified.

### Completed Project Artifacts

| Artifact Path | Layer | Role in Architecture | Verification Status |
| :--- | :--- | :--- | :--- |
| `02_table_creation.sql` | Raw Schema (PostgreSQL) | Defines landing tables for source data ingestion with verified syntax and standardized column names. | Completed & Verified |
| `04_core_schema_table_creation.sql` | Core Analytics Schema (PostgreSQL) | Defines cleaned, normalized analytics tables with enforced primary keys and `TEXT` fields. | Completed & Verified |
| `pipeline/transformation.py` | ETL / Transformation (Python) | Connects to PostgreSQL via `psycopg2` and `dotenv`, transforms raw records, and loads the core schema. | Completed & Verified |
| `docs/architecture.md` | Documentation | Living architectural blueprint capturing verified design decisions and data flow. | Active Baseline |

## 2. System Layers

The verified system is organized into three distinct architectural layers, separating raw data preservation from transformation logic and analytics-ready storage.

### Layer 1: Raw Schema Layer (`02_table_creation.sql`)

The raw layer acts as the persistent landing zone in PostgreSQL. It preserves source data in a structured relational format prior to normalization or structural reshaping.

- **Purpose:** Decouple data ingestion from downstream transformation logic so raw records remain auditable and re-processable without re-acquiring source files.
- **Verified Refinements:**
  - Resolved initial PostgreSQL DDL syntax errors to guarantee clean, repeatable table creation.
  - Standardized column names across raw tables by correcting naming typos identified during schema review.
  - Updated large, variable-length string columns to PostgreSQL `TEXT` to eliminate string-length truncation failures during load.

### Layer 2: ETL & Transformation Layer (`pipeline/transformation.py`)

The transformation layer bridges the raw and core schemas using a modular Python pipeline.

- **Database Connectivity:** Uses `psycopg2` to establish direct, transactional connections to PostgreSQL and execute SQL transformations and loads.
- **Configuration Injection:** Uses `python-dotenv` (`dotenv`) to load database connection parameters (host, port, database name, user, password) from a local `.env` file at runtime rather than hardcoding credentials.
- **Core Transformation Responsibilities:**
  - Maps standardized raw columns cleanly into their target core analytics columns.
  - Splits multi-timestamp check-in records into atomic rows compatible with the core composite primary key.
  - Preserves unbounded narrative and free-text fields without truncation into `TEXT` target columns.
  - Loads tip records into the core tips table where each row receives a generated surrogate primary key.

### Layer 3: Core Analytics Schema Layer (`04_core_schema_table_creation.sql`)

The core layer holds cleaned, constrained, analytics-ready tables optimized for reliable joins, deduplication, and downstream querying.

- **Composite Primary Keys for Split Check-Ins:** Because raw check-in records can contain multiple timestamps per entity, check-in timestamps are split into individual records in the core schema. A composite primary key enforces row-level uniqueness across the entity identifier and each split check-in timestamp, preventing duplicate event rows.
- **Surrogate Primary Keys for Tips:** Tip records lack a reliable natural unique key across repeated user-business interactions. A surrogate primary key was added to the core tips table so every tip row is uniquely addressable and joinable.
- **`TEXT` Field Standardization:** Large text attributes use PostgreSQL's `TEXT` data type instead of restrictive `VARCHAR(n)` limits, ensuring long-form descriptions, reviews, or tips load cleanly with zero truncation risk.
- **Consistent Naming & Syntax Integrity:** All column typos and DDL syntax issues resolved during development are locked into `04_core_schema_table_creation.sql`, keeping schema definitions aligned with `pipeline/transformation.py`.

## 3. Data Flow

Data moves linearly from local source files into the PostgreSQL raw schema, is processed by the Python ETL pipeline, and lands in the constrained core analytics schema.

```mermaid
flowchart LR
    A["Local Source Data (data/)"] --> B["Raw Schema DDL (02_table_creation.sql)"]
    B --> C["PostgreSQL Raw Tables"]
    ENV["Environment Config (.env)"] -. "dotenv" .-> D["Python ETL Pipeline (pipeline/transformation.py)"]
    C -- "psycopg2 Read" --> D
    D -- "Clean, Split Check-Ins, Standardize" --> E["PostgreSQL Core Schema"]
    F["Core Schema DDL (04_core_schema_table_creation.sql)"] --> E
```

### End-to-End Execution Sequence

1. **Schema Provisioning (Raw):** `02_table_creation.sql` creates the raw landing tables in PostgreSQL with verified syntax, corrected column names, and `TEXT` fields for large strings.
2. **Schema Provisioning (Core):** `04_core_schema_table_creation.sql` creates the core analytics tables with composite primary keys for split check-ins, surrogate primary keys for tips, and `TEXT` fields.
3. **Runtime Configuration:** `pipeline/transformation.py` reads database credentials from `.env` via `dotenv` and opens a `psycopg2` connection.
4. **Extract & Transform:** The pipeline reads from the raw schema, standardizes column mappings, splits multi-value check-in timestamps into atomic rows, and prepares tip and text records.
5. **Load & Constraint Enforcement:** Transformed rows are written to the core analytics schema, where PostgreSQL enforces primary key uniqueness (composite check-in keys and surrogate tip keys) and data type integrity.

## 4. Key Technologies

Only technologies actively implemented and verified in the current codebase are listed below.

| Technology | Category | Usage in Current Build |
| :--- | :--- | :--- |
| **PostgreSQL** | Relational Database | Hosts both the Raw Schema and Core Analytics Schema; enforces primary keys, `TEXT` types, and relational integrity. |
| **SQL (DDL)** | Schema Definition | Codifies reproducible table structures in `02_table_creation.sql` and `04_core_schema_table_creation.sql`. |
| **Python** | ETL Runtime | Implements the raw-to-core transformation logic in `pipeline/transformation.py`. |
| **`psycopg2`** | PostgreSQL Driver | Manages database connections, cursors, and SQL execution from Python. |
| **`python-dotenv`** | Configuration Management | Loads database credentials and environment variables securely from `.env` into the Python runtime. |
| **Git & `.gitignore`** | Version Control Hygiene | Tracks SQL DDL scripts, Python pipeline code, and documentation while excluding secrets and local raw data. |

## 5. Security & Governance

Even at the foundational ETL stage, the architecture enforces strict separation of secrets, data layers, and schema integrity rules.

### Secrets & Repository Hygiene

- **Externalized Credentials:** Database hostnames, usernames, and passwords are stored exclusively in a local `.env` file and loaded at runtime via `python-dotenv` inside `pipeline/transformation.py`. No credentials are hardcoded in source files.
- **Explicit `.gitignore` Exclusions:** The project `.gitignore` file must explicitly list `.env` and `data/` to prevent accidental commits of database credentials or bulky local source datasets to version control.

### Data Integrity & Schema Governance

- **Raw-to-Core Isolation:** Separating `02_table_creation.sql` (raw) from `04_core_schema_table_creation.sql` (core) ensures raw inputs are never overwritten in place by transformation logic, providing a reliable audit trail and rollback baseline.
- **Key Enforcement:**
  - Composite primary keys on split check-ins prevent duplicate timestamp entries per entity.
  - Surrogate primary keys on tips guarantee deterministic row identification where natural keys are absent.
- **Truncation Prevention:** Standardizing long string columns to `TEXT` eliminates silent or hard data loss during ingestion and transformation.
- **Schema Standardization:** All column naming typos and DDL syntax defects have been corrected and verified across both SQL scripts to maintain a single, consistent contract between database tables and `pipeline/transformation.py`.
- **Living Documentation:** `docs/architecture.md` is maintained iteratively alongside the codebase; future pipeline additions will be documented here only once built and verified.
