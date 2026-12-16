# operation_sla_analytics
A PostgreSQL and Power BI project that analyzes incident volume, resolution time, SLA breaches and root-cause patterns for an IT service desk

# IT Service Desk: Operations SLA Analytics

A PostgreSQL and Power BI project that analyzes incident volume, resolution time, SLA breaches and root-cause patterns for an IT service desk. Built for **Project 2 of the ArrowStack Data Analytics Internship**.

<img width="1307" height="732" alt="SLA_Dashboard" src="https://github.com/user-attachments/assets/05e69eb2-1908-431f-a45e-28198f7045c0" />


## Business problem

A service desk manager needs to know how often incidents breach their SLA, how long resolution takes, and where breaches come from, so that staffing, escalation and process fixes go where they matter most.

**Stakeholder:** IT Service Desk Manager
**Decisions supported:** how to route and escalate incidents, which priorities and categories need attention, and which teams need support.

## Data

- **Source:** [Incident Management Process Enriched Event Log](https://archive.ics.uci.edu/dataset/498/incident+management+process+enriched+event+log) (UCI Machine Learning Repository), an event log from a ServiceNow service desk. Check the dataset page for its license and citation details.
- **Size:** 141,712 event rows covering 24,918 incidents. Each incident appears once per logged event, so the log has to be reduced to one row per incident.
- **Analysis window:** 1 Mar 2016 to 31 May 2016 (**24,437 incidents**). Feb 2016 has 207 incidents (log start-up) and Jun 2016 to Feb 2017 has only 274 in total, so those months are excluded (481 incidents). Because the window covers three months, the trend is weekly.

The raw CSV is not included in this repository (about 44 MB). Download it from the link above.

## Approach

1. **Load:** imported the CSV into PostgreSQL with every column as text, treating `?` as NULL.
2. **Clean:** built an `incidents` table with one row per incident. Attributes come from the latest event (highest `sys_mod_count`); timestamps are taken across all events of the incident (earliest opened, latest resolved and closed). `resolution_hours` is resolved minus opened.
3. **Validate:** ran SQL checks for duplicates, missing values, invalid timestamps, state and priority distributions, monthly volume and the meaning of the SLA flag.
4. **Model and visualize:** loaded the clean table into Power BI, added a Calendar table, wrote the DAX measures and built the dashboard.
5. **Report:** wrote the executive summary, definitions page, validation log and decision log.

## Verifying the SLA flag

The `made_sla` column was not trusted at face value. Across the 23,362 incidents with a resolution time, the group where `made_sla = false` had a median resolution time of **201.4 hours** (8,930 incidents), against **1.1 hours** for `made_sla = true` (14,432 incidents). So **false means the SLA was breached** and **true means it was met**.

## KPI definitions

| KPI | Definition |
|---|---|
| Total Incidents | Distinct incidents opened in the period |
| SLA Breaches | Incidents where `made_sla` is false |
| Breach Rate | SLA Breaches divided by Total Incidents |
| SLA Compliance | 1 minus Breach Rate |
| Median Resolution Hours | Median of resolved minus opened, in hours, for resolved incidents |
| Reopen Rate | Incidents with a reopen count above 0, divided by Total Incidents |
| Avg Reassignments | Average number of times an incident was reassigned between groups |

Median resolution time is shown rather than the average because a few very long incidents skew the average.

## Headline results

| Total incidents | SLA compliance | Median resolution (hrs) | Reopen rate | Avg reassignments |
|---|---|---|---|---|
| 24,437 | 63.4% | 21.5 | 1.1% | 0.94 |

## Key insights and recommendations

1. **Incidents that are reassigned breach far more often.** Breach rate rises from 21.5% with no reassignments to 43.1% with one, 60.4% with two and 75.3% with three or more. *Action:* improve first-time routing and triage so incidents reach the right team the first time.
2. **Critical and High priority incidents almost always breach.** Breach rates are 98.4% for Critical and 99.5% for High, against 35.6% for Moderate and 13.4% for Low. Across the whole dataset there are only 270 Critical and 408 High incidents, against 23,466 Moderate, so overall compliance mostly reflects Moderate performance. *Action:* review whether the SLA targets for the top two priorities are realistic, add escalation or capacity for them, and look at Moderate incidents to move overall compliance.
3. **Breaches are spread across many categories.** The top three categories (Category 46, 26 and 53) account for about 36% of breaches and the top ten for about 73%, so no single category dominates. *Action:* start with the top categories, where each fix removes the most breaches, and look for causes they share.
4. **Performance varies widely between teams.** Among the ten largest assignment groups, breach rates range from 10.8% to 57.4%, and incidents with no assignment group breach 51.4% of the time. *Action:* review workload and handling in the highest-breach groups, and make sure every incident is assigned to a group.
5. **Breach rate and resolution time both fell through the window.** The weekly breach rate peaked in the first weeks of March and settled at roughly 20% to 35% for most of April and May, while average resolution time fell from about 324 hours in the first week to about 125 hours in the last. *Action:* find out what changed (staffing, backlog clearance or process) and keep it in place.

## Data validation

| Check | Result |
|---|---|
| Raw event rows to distinct incidents | 141,712 rows to 24,918 incidents |
| Raw rows with an opened date | All 141,712 |
| Raw rows with no resolved date | 3,141 (likely events of incidents closed without a resolved date) |
| Incidents with no resolution time | 1,556, all in Closed state (excluded from resolution metrics, kept in volume and breach rate) |
| Incidents resolved before opened | 0 |
| Incident state | All 24,918 incidents are Closed |
| Priority mix (full dataset) | 270 Critical, 408 High, 23,466 Moderate, 774 Low |
| Missing assignment group | 2,157 incidents, labelled "Unassigned" |
| Missing category | 7 incidents |
| Window reconciliation | 24,437 in window + 481 excluded = 24,918 |

Full results: `docs/validation_log.xlsx`. Design choices: `docs/decision_log.xlsx`.

## Key DAX measures

```
Total Incidents = DISTINCTCOUNT(incidents[number])

SLA Breaches = CALCULATE([Total Incidents], incidents[made_sla] = FALSE())

Breach Rate = DIVIDE([SLA Breaches], [Total Incidents])

SLA Compliance = 1 - [Breach Rate]

Median Resolution Hours = MEDIAN(incidents[resolution_hours])

Reopen Rate =
DIVIDE(
    CALCULATE([Total Incidents], incidents[reopen_count] > 0),
    [Total Incidents]
)

Avg Reassignments = AVERAGE(incidents[reassignment_count])

Week Start = Calendar[Date] - WEEKDAY(Calendar[Date], 2) + 1
```

## Limitations

- The log is anonymized and effectively covers February to May 2016, so conclusions about seasonality or long-term trends are not possible.
- SLA outcomes come from the source system's `made_sla` flag. SLA targets by priority are not in the data, so they could not be independently recalculated. The meaning of the flag was inferred from resolution times.
- Category and assignment group names are anonymized, so the analysis shows where breaches happen, not why.
- Incidents without a resolution time are excluded from resolution-time metrics.
- The first and last weeks of the window are partial weeks.
- The log holds only closed incidents. A weekly check showed no sign that late-opened incidents are missing, but incidents open longer than the log's extraction date would be absent.

## Repository structure

```
.
├── README.md
├── sql/
│   ├── 01_create_raw_table.sql
│   ├── 02_build_incidents.sql
│   └── 03_validation_queries.sql
├── dashboard/
│   ├── incident_sla_dashboard.pbix
│   └── incident_sla_dashboard.pdf
├── docs/
│   ├── requirements_document.pdf
│   ├── validation_log.xlsx
│   ├── decision_log.xlsx
│   └── executive_summary.pdf
└── evidence/
    └── (validation screenshots and dashboard images)
```

## How to reproduce

1. Download the dataset (link above) and unzip `incident_event_log.csv`.
2. Create a PostgreSQL database and run `sql/01_create_raw_table.sql`.
3. Import the CSV into `incident_event_log_raw` (CSV format, header on, NULL string `?`).
4. Run `sql/02_build_incidents.sql`, then the checks in `sql/03_validation_queries.sql`.
5. Open the `.pbix` file in Power BI Desktop and point the data source to your `incidents` table, or to an export of it.

## Tools

PostgreSQL (window functions, date parsing, validation queries), Power BI (Power Query, DAX), Excel (validation and decision logs).

## Acknowledgements

Data: UCI Machine Learning Repository. This is an independent analysis for learning and portfolio purposes.

## Author

Nife
LinkedIn: https://www.linkedin.com/in/oluwanifemi-anjolaoluwa-laoye-b5ab0a315
