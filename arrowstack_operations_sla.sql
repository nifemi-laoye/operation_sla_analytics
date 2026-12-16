
SELECT
    COUNT(*) AS raw_rows,
    COUNT(DISTINCT number) AS distinct_incidents
FROM incident_event_log_raw;

SELECT *
FROM incident_event_log_raw
LIMIT 20;

SELECT COUNT(*) AS total_columns
FROM information_schema.columns
WHERE table_name = 'incident_event_log_raw'
AND table_schema = 'public';

SELECT
    COUNT(*) FILTER (WHERE number IS NULL OR number = '?') AS missing_number,
    COUNT(*) FILTER (WHERE opened_at IS NULL OR opened_at = '?') AS missing_opened_at,
    COUNT(*) FILTER (WHERE resolved_at IS NULL OR resolved_at = '?') AS missing_resolved_at,
    COUNT(*) FILTER (WHERE closed_at IS NULL OR closed_at = '?') AS missing_closed_at,
    COUNT(*) FILTER (WHERE priority IS NULL OR priority = '?') AS missing_priority,
    COUNT(*) FILTER (WHERE category IS NULL OR category = '?') AS missing_category,
    COUNT(*) FILTER (WHERE assignment_group IS NULL OR assignment_group = '?') AS missing_assignment_group
FROM incident_event_log_raw;

SELECT
    priority,
    COUNT(*) AS total_records
FROM incident_event_log_raw
GROUP BY priority
ORDER BY priority;

SELECT
    incident_state,
    COUNT(*) AS total_records
FROM incident_event_log_raw
GROUP BY incident_state
ORDER BY total_records DESC;

SELECT
    category,
    COUNT(*) AS total_records
FROM incident_event_log_raw
GROUP BY category
ORDER BY total_records DESC;

SELECT
    assignment_group,
    COUNT(*) AS total_records
FROM incident_event_log_raw
GROUP BY assignment_group
ORDER BY total_records DESC
LIMIT 20;

SELECT
    MIN(opened_at) AS earliest_opened_at,
    MAX(opened_at) AS latest_opened_at
FROM incident_event_log_raw
WHERE opened_at IS NOT NULL
AND opened_at <> '?';

SELECT
    number,
    incident_state,
    sys_mod_count,
    ROW_NUMBER() OVER (
        PARTITION BY number
        ORDER BY sys_mod_count DESC
    ) AS row_num
FROM incident_event_log_raw;


DROP TABLE IF EXISTS incidents;

CREATE TABLE incidents AS

WITH cleaned AS (
    SELECT
        *,
        NULLIF(TRIM(sys_mod_count), '?') AS clean_mod_count,
        NULLIF(TRIM(reassignment_count), '?') AS clean_reassignment_count,
        NULLIF(TRIM(reopen_count), '?') AS clean_reopen_count,
        NULLIF(TRIM(made_sla), '?') AS clean_made_sla,
        NULLIF(TRIM(opened_at), '?') AS clean_opened_at,
        NULLIF(TRIM(resolved_at), '?') AS clean_resolved_at,
        NULLIF(TRIM(closed_at), '?') AS clean_closed_at,
        NULLIF(TRIM(sys_updated_at), '?') AS clean_updated_at
    FROM incident_event_log_raw
),

parsed AS (
    SELECT
        *,
        CASE
            WHEN clean_opened_at ~ '^[0-9]{2}/[0-9]{2}/[0-9]{4} [0-9]{2}:[0-9]{2}$'
            THEN to_timestamp(clean_opened_at, 'DD/MM/YYYY HH24:MI')
        END AS opened_ts,

        CASE
            WHEN clean_resolved_at ~ '^[0-9]{2}/[0-9]{2}/[0-9]{4} [0-9]{2}:[0-9]{2}$'
            THEN to_timestamp(clean_resolved_at, 'DD/MM/YYYY HH24:MI')
        END AS resolved_ts,

        CASE
            WHEN clean_closed_at ~ '^[0-9]{2}/[0-9]{2}/[0-9]{4} [0-9]{2}:[0-9]{2}$'
            THEN to_timestamp(clean_closed_at, 'DD/MM/YYYY HH24:MI')
        END AS closed_ts,

        CASE
            WHEN clean_updated_at ~ '^[0-9]{2}/[0-9]{2}/[0-9]{4} [0-9]{2}:[0-9]{2}$'
            THEN to_timestamp(clean_updated_at, 'DD/MM/YYYY HH24:MI')
        END AS updated_ts
    FROM cleaned
),

ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY number
            ORDER BY
                CASE WHEN clean_mod_count ~ '^[0-9]+$'
                     THEN clean_mod_count::int END DESC NULLS LAST,
                updated_ts DESC NULLS LAST
        ) AS rn
    FROM parsed
)

SELECT
    number,
    incident_state,

    CASE
        WHEN LOWER(clean_made_sla) IN ('true', 't', 'yes', '1') THEN TRUE
        WHEN LOWER(clean_made_sla) IN ('false', 'f', 'no', '0') THEN FALSE
        ELSE NULL
    END AS made_sla,

    contact_type,
    location,
    category,
    subcategory,
    impact,
    urgency,
    priority,
    assignment_group,

    CASE
        WHEN clean_reassignment_count ~ '^[0-9]+$'
        THEN clean_reassignment_count::int
    END AS reassignment_count,

    CASE
        WHEN clean_reopen_count ~ '^[0-9]+$'
        THEN clean_reopen_count::int
    END AS reopen_count,

    opened_ts::timestamp AS opened_ts,
    resolved_ts::timestamp AS resolved_ts,
    closed_ts::timestamp AS closed_ts,

    ROUND(
        (EXTRACT(EPOCH FROM (resolved_ts - opened_ts)) / 3600.0)::numeric,
        2
    ) AS resolution_hours

FROM ranked
WHERE rn = 1
AND number IS NOT NULL
AND number <> '?';

SELECT
    COUNT(*) AS incidents,
    COUNT(DISTINCT number) AS distinct_incidents
FROM incidents;

SELECT
    COUNT(*) FILTER (WHERE opened_ts IS NULL) AS no_opened,
    COUNT(*) FILTER (WHERE resolved_ts IS NULL) AS no_resolved,
    COUNT(*) FILTER (WHERE closed_ts IS NULL) AS no_closed,
    COUNT(*) FILTER (WHERE priority IS NULL OR priority = '?') AS no_priority,
    COUNT(*) FILTER (WHERE category IS NULL OR category = '?') AS no_category,
    COUNT(*) FILTER (WHERE assignment_group IS NULL OR assignment_group = '?') AS no_group
FROM incidents;

SELECT COUNT(*) AS resolved_before_opened
FROM incidents
WHERE resolved_ts < opened_ts;

SELECT
    incident_state,
    COUNT(*) AS incidents
FROM incidents
GROUP BY incident_state
ORDER BY incidents DESC;

SELECT
    priority,
    COUNT(*) AS incidents
FROM incidents
GROUP BY priority
ORDER BY priority;

SELECT
    DATE_TRUNC('month', opened_ts)::date AS month,
    COUNT(*) AS incidents
FROM incidents
WHERE opened_ts IS NOT NULL
GROUP BY 1
ORDER BY 1;

SELECT
    made_sla,
    COUNT(*) AS incidents,
    ROUND(AVG(resolution_hours), 1) AS avg_hours,
    ROUND(
        (PERCENTILE_CONT(0.5)
        WITHIN GROUP (ORDER BY resolution_hours))::numeric,
        1
    ) AS median_hours
FROM incidents
WHERE resolution_hours IS NOT NULL 
GROUP BY made_sla;

SELECT date_trunc('week', opened_ts)::date AS week,
       COUNT(*) AS incidents,
       ROUND(AVG(resolution_hours)::numeric, 1) AS avg_hours,
       MAX(closed_ts) AS latest_close
FROM incidents
WHERE opened_ts >= '2016-03-01' AND opened_ts < '2016-06-01'
GROUP BY 1 ORDER BY 1;
















