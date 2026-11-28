{{
  config(
    materialized = 'incremental',
    incremental_strategy = 'microbatch',
    on_schema_change = 'fail',
    event_time = 'review_date',
    begin = '2009-06-20',
    batch_size = 'year',
    full_refresh = false,
    tags = ['fact'],
    schema = 'mart'
  )
}}

WITH fct_reviews AS (
    SELECT * FROM {{ ref('fct_reviews') }}
),
full_moon_dates AS (
    SELECT * FROM {{ ref('seed_full_moon_dates') }}
)

SELECT
    r.*,
    CASE
        WHEN fm.full_moon_date IS NULL THEN 'not full moon'
        ELSE 'full moon'
    END AS is_full_moon
FROM fct_reviews r
LEFT JOIN full_moon_dates fm
    ON (CAST(r.review_date AS DATE) = CAST({{ dbt.dateadd('day', 1, 'fm.full_moon_date') }} AS DATE))