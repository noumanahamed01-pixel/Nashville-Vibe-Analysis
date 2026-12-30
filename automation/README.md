# Nashville Vibe Analysis — n8n Automation

This document describes the recommended redesign of the `Nashville-Vibe-Analysis_Mart_Report_Pipeline` workflow.

> **Implementation status:** This is a workflow blueprint based on the supplied n8n editor screenshot and the repository's documented PostgreSQL mart. It is not an export of the live n8n workflow. Reconfigure the nodes in n8n to match this design, then replace the example/unknown settings below with the values from the actual workflow. Do not commit credentials, OAuth tokens, spreadsheet IDs or recipient addresses.

## Purpose

Run a scheduled preflight check against the PostgreSQL reporting mart. When the required views contain data, generate two separate reports:

1. **Segment performance:** annual results by ZIP code and category from `mart.segment_year`.
2. **Business risk shortlist:** businesses flagged for a Q3-to-Q4 2021 rating decline from `mart.priority`.

Each report is delivered to its own Google Sheets destination and as a CSV email attachment through Gmail.

## Redesigned workflow

![Redesigned n8n workflow](diagrams/n8n_workflow_redesigned.png)

Editable Mermaid source: [`diagrams/n8n_workflow_redesigned.mmd`](diagrams/n8n_workflow_redesigned.mmd).

```mermaid
flowchart LR
    subgraph CONTROL["CONTROL & VALIDATION"]
        ST([Schedule Trigger]) --> VAL["PostgreSQL · Validate Mart Readiness"]
        VAL --> IF{"IF · is_valid = true?"}
        IF -- "False" --> ERR["Stop and Error"]
    end

    IF -- "True" --> SY["PostgreSQL · Segment Year Query"]
    IF -- "True" --> PR["PostgreSQL · Priority Q3–Q4 Query"]

    subgraph SEG["REPORT 01 · SEGMENT PERFORMANCE"]
        SY --> SHT1["Google Sheets · Append Segment Rows"]
        SY --> CSV1["Convert to File · Segment CSV"]
        CSV1 --> WAIT1["Wait · Optional delay"]
        WAIT1 --> MAIL1["Gmail · Send Segment Report"]
    end

    subgraph PRI["REPORT 02 · BUSINESS RISK SHORTLIST"]
        PR --> SHT2["Google Sheets · Append Priority Rows"]
        PR --> CSV2["Convert to File · Priority CSV"]
        CSV2 --> WAIT2["Wait · Optional delay"]
        WAIT2 --> MAIL2["Gmail · Send Priority Report"]
    end
```

### What changes from the current wiring?

- The `Total_Count` preflight query runs **before** the report queries.
- The `IF` node receives one clear validation result (`is_valid`) rather than being fed by two separate PostgreSQL nodes.
- The **true** output starts both report branches.
- The **false** output goes only to `Stop and Error`. It must not send a report when validation fails.
- Each report query fans out into two independent paths: Google Sheets append and CSV generation/email. This keeps the CSV converter connected to the original query rows rather than relying on whatever response the Sheets node returns.
- `Wait` is optional. Keep it only if an actual API rate-limit or timing requirement exists.

## Execution sequence

### 1. Schedule Trigger

Starts the workflow on the configured schedule.

- **Schedule / cron:** `<!-- SET FROM N8N -->`
- **Timezone:** `<!-- SET FROM N8N -->`
- **Workflow active/published:** `<!-- VERIFY IN N8N -->`

### 2. Validate Mart Readiness (PostgreSQL)

Run [`sql/validate_mart_readiness.sql`](sql/validate_mart_readiness.sql). It returns row counts for both reporting views, the number of eligible businesses, the number of flagged businesses, and `is_valid`.

Use the `is_valid` output as the IF condition. A zero `flagged_businesses` value is not a validation failure; it can mean no businesses met the decline rule. The validation only confirms that the reporting views return data. It does **not** prove that the underlying source extract is fresh or that the ETL ran successfully today.

### 3. IF — validation gate

- **True:** execute both reporting branches.
- **False:** execute `Stop and Error` with a message that includes the two row counts.

Do not connect the false output to either reporting branch.

### 4. Segment performance branch

Run [`sql/segment_year_report.sql`](sql/segment_year_report.sql) against `mart.segment_year`.

The output grain is one row per report year, segment type, segment and business. The query includes ZIP and category segment records; category-tagged businesses can appear in more than one category.

From this PostgreSQL node, create two connections:

- **Google Sheets:** append the query rows to the configured segment-report spreadsheet/tab.
- **Convert to File:** convert the original query rows to CSV, then pass the binary file to Gmail as an attachment.

### 5. Business risk branch

Run [`sql/priority_q3_q4_report.sql`](sql/priority_q3_q4_report.sql) against `mart.priority`, joined to `mart.v_business` for the business name and ZIP code.

The query returns only rows where `flagged = TRUE`, sorted by the largest rating decline first. From this PostgreSQL node, create two connections:

- **Google Sheets:** append the priority rows to the configured priority-report spreadsheet/tab.
- **Convert to File:** convert the original query rows to CSV, then pass the binary file to Gmail as an attachment.

The current repository README reports four flagged businesses for the documented historical extract. Treat that as a project validation expectation, not a guarantee for a different dataset or refresh.

### 6. Gmail delivery

Each Gmail node should send its matching CSV attachment, not the output of the Google Sheets append node.

- **Segment email recipient / subject:** `<!-- SET FROM N8N -->`
- **Priority email recipient / subject:** `<!-- SET FROM N8N -->`
- **CSV binary property name:** `<!-- VERIFY THE CONVERT TO FILE OUTPUT -->`

Verify that the Gmail node's attachment field references the binary property created by its preceding Convert to File node. Do not assume the binary property is named `data`; inspect the node output.

## Node inventory

| Node | Type | Responsibility | Expected result |
|---|---|---|---|
| Schedule Trigger | Schedule Trigger | Starts a scheduled run | Workflow execution begins |
| Validate Mart Readiness | PostgreSQL `executeQuery` | Counts rows in both reporting views | One row containing `is_valid` and counts |
| IF — validation gate | IF | Routes on `is_valid` | True or false branch |
| Segment Year Query | PostgreSQL `executeQuery` | Reads `mart.segment_year` | Segment-level records |
| Priority Q3–Q4 Query | PostgreSQL `executeQuery` | Reads flagged businesses from `mart.priority` | Priority shortlist records |
| Append Segment Rows | Google Sheets `append: sheet` | Appends segment records | Rows appended to configured tab |
| Append Priority Rows | Google Sheets `append: sheet` | Appends priority records | Rows appended to configured tab |
| Convert Segment CSV | Convert to File | Creates segment CSV from query rows | Binary CSV file |
| Convert Priority CSV | Convert to File | Creates priority CSV from query rows | Binary CSV file |
| Wait (optional) | Wait | Applies a deliberate delay if required | Execution resumes after delay |
| Send Segment Report | Gmail `send: message` | Sends segment CSV attachment | Email send result |
| Send Priority Report | Gmail `send: message` | Sends priority CSV attachment | Email send result |
| Stop and Error | Stop and Error | Stops the run when preflight validation fails | Execution marked as failed |

## Configuration checklist

Fill these values from the actual n8n nodes before calling this workflow fully documented:

| Setting | Value to record |
|---|---|
| Schedule interval / cron | `<!-- VERIFY -->` |
| Workflow timezone | `<!-- VERIFY -->` |
| PostgreSQL credential name | `<!-- VERIFY; never include the password -->` |
| Segment Google Spreadsheet and tab | `<!-- VERIFY; do not publish private IDs -->` |
| Priority Google Spreadsheet and tab | `<!-- VERIFY; do not publish private IDs -->` |
| Gmail recipient(s) | `<!-- VERIFY; publish only if appropriate -->` |
| Email subjects | `<!-- VERIFY -->` |
| CSV binary property | `<!-- VERIFY -->` |
| Wait duration | `<!-- VERIFY or remove Wait nodes -->` |
| Error workflow / notification | `<!-- VERIFY -->` |

## Error handling and operational safeguards

- **Validation returns false:** stop the run with `Stop and Error`; do not append to Sheets or send email.
- **PostgreSQL query fails:** the workflow execution should fail. Configure an n8n error workflow if an operator notification is required.
- **Google Sheets append fails:** the corresponding execution should fail; verify the error is visible in n8n Executions. Because the Sheets and CSV/email paths are separate branches, test the failure behaviour in your n8n version. A parallel email path may not be gated on a successful Sheets append. If email must be sent only after the sheet append succeeds, add and test an explicit synchronization/gating step.
- **CSV conversion or Gmail fails:** inspect the failed execution and confirm the input binary property and attachment mapping.
- **Duplicate scheduled emails:** the source mart is based on a historical 2020–2021 extract. A schedule alone does not create new data. Unless a new source batch is loaded, the workflow can send the same report repeatedly. Use a refresh/run identifier or disable recurring delivery after the demonstration if repeat sends are not intended.
- **Empty priority shortlist:** zero flagged rows can be a valid outcome. Decide whether to send an explicit “no businesses flagged” email or skip that email. Test this case rather than assuming the downstream nodes will run with zero input items.

`Stop and Error` handles a failed preflight condition. It does not automatically provide a separate operator notification for every possible node failure. Configure and test an n8n Error Workflow for that purpose.

## Reproduction and testing

1. Confirm the PostgreSQL connection can read `mart.segment_year`, `mart.priority` and `mart.v_business`.
2. Run the validation query manually and confirm that it returns exactly one row with `is_valid`.
3. Test the IF node with a valid result and a deliberately invalid result.
4. Test each report query independently and compare its row count with PostgreSQL.
5. Confirm the Google Sheets nodes append to the intended tabs and do not overwrite existing data.
6. Confirm each Convert to File node receives the original PostgreSQL query output.
7. Inspect the binary output and map that exact property to the Gmail attachment field.
8. Test a failed Gmail/Sheets credential and verify that the execution is visibly marked as failed.
9. Test the zero-flagged-business case and decide the intended notification behaviour.
10. Export the final workflow JSON with credentials excluded and commit it only after checking that it contains no secrets or personal recipient data.

## Limitations

- The source data represents historical Yelp activity from 2020 and 2021; this is not a live business-monitoring feed.
- Schedule frequency, timezone, spreadsheet/tab names, Gmail recipients, wait durations and exact node options must be confirmed from the live workflow configuration.
- The validation query checks that views return rows. It does not validate freshness, source completeness, reconciliation totals or all data-quality rules.
- `mart.priority` uses a screening rule. Its `high_confidence_flag` should not be described as definitive statistical proof.

## Repository files

```text
automation/
├── README.md
├── diagrams/
│   ├── n8n_workflow_redesigned.mmd
│   ├── n8n_workflow_redesigned.svg
│   └── n8n_workflow_redesigned.png
└── sql/
    ├── validate_mart_readiness.sql
    ├── segment_year_report.sql
    └── priority_q3_q4_report.sql
```
