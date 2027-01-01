# Nashville Vibe Analysis: n8n Automation

A weekly n8n workflow, `Nashville-Vibe-Analysis_Mart_Report_Pipeline`, that checks the PostgreSQL mart and then delivers two reports to Google Sheets and Gmail.

![n8n workflow run](docs/img/n8n_workflow.png)

## Flow

![Workflow diagram](diagrams/n8n_workflow_redesigned.png)

Editable sources: [Mermaid](diagrams/n8n_workflow_redesigned.mmd), [Graphviz](diagrams/n8n_workflow_redesigned.dot).

1. **Schedule Trigger** runs weekly, with the trigger hour set to 4.
2. **Total_Segment_Year_Row_Count** and **Total_Priority_Row_Count** count rows in `mart.segment_year` and `mart.priority`.
3. **IF** passes only when both counts are greater than 0. Otherwise **Stop and Error** ends the run with `Row Count Mismatch`.
4. A passing run starts two branches.

| | Segment report | Watchlist alert |
| --- | --- | --- |
| Query | `mart.segment_year`, up to 500 rows | Flagged venues from `mart.priority`, lowest `welch_t` first |
| Google Sheet | `segment_report_n8n` | `Priority_Drop_n8n` |
| CSV attachment property | `segment_year_n8n` | `Priority_Drop_n8n` |
| Email subject | Automated Segment Analytics Report | Nashville-Vibe-Alert: Businesses with Significant Q3-Q4 Rating Declines |

In each branch the query output goes to both the Google Sheets append and the CSV conversion. The email follows the CSV path and does not wait for the append to succeed.

The successful run shown above took about 30 seconds and passed 500 segment rows and 4 flagged venues.

## Setup

1. Build the mart and confirm `pytest -v` passes.
2. Import [`n8n_workflow.json`](n8n_workflow.json) into n8n.
3. Attach your own PostgreSQL, Google Sheets and Gmail credentials. The Gmail connection needs the `gmail.send` scope.
4. Replace the two spreadsheet ID placeholders and enter a recipient in both Gmail nodes.
5. Run it once manually before activating the schedule.

## SQL

Reference copies of the queries stored inside the workflow. Editing these files does not change the nodes.

- [`validate_mart_readiness.sql`](sql/validate_mart_readiness.sql)
- [`segment_year_report.sql`](sql/segment_year_report.sql)
- [`priority_q3_q4_report.sql`](sql/priority_q3_q4_report.sql)

## Limitations

- The data is a 2020 to 2021 historical extract, so each weekly run resends the same results and appends them again.
- The segment report is capped at 500 rows without `ORDER BY`. Treat it as a sample, not the full report.
- The gate checks that rows exist. It does not check freshness or data quality.
- `welch_t <= -1.96` is an unadjusted screening cutoff, not a formal significance test.