# Airbnb Analytics Pipeline: Snowflake / DuckDB → dbt → Power BI

An end-to-end analytics engineering project: raw Airbnb data is loaded as-is (ELT), transformed and tested with **dbt**, orchestrated with **Dagster**, shipped through **CI/CD**, and served in a 3-page **Power BI** report, including a page that monitors the pipeline itself.

The same dbt code runs on **Snowflake** (cloud) and **DuckDB** (local, zero cost).

![dbt](https://img.shields.io/badge/dbt_Core-1.11-FF694B?logo=dbt&logoColor=white)
![Snowflake](https://img.shields.io/badge/Snowflake-29B5E8?logo=snowflake&logoColor=white)
![DuckDB](https://img.shields.io/badge/DuckDB-FFF000?logo=duckdb&logoColor=black)
![Power BI](https://img.shields.io/badge/Power_BI-F2C811?logo=powerbi&logoColor=black)
![GitHub Actions](https://img.shields.io/badge/CI%2FCD-GitHub_Actions-2088FF?logo=githubactions&logoColor=white)
![Dagster](https://img.shields.io/badge/Dagster-4F43DD?logo=dagster&logoColor=white)
![dbt_project_evaluator](https://img.shields.io/badge/dbt__project__evaluator-0_warnings-3E9A6A)

📖 **Live dbt docs & lineage:** https://rehamessa.github.io/dbt-snowflake-airbnb/

---

## Architecture

![Architecture](assets/architecture.png)

```mermaid
flowchart LR
    A[Inside Airbnb CSVs] -->|COPY INTO| B[(Snowflake RAW)]
    A -.->|CSV backup| C[(DuckDB local)]
    B --> D[dbt Core]
    C --> D
    D --> E[(DEV / PROD / MART schemas)]
    E --> F[Power BI report]
    D -->|run_results.json| F
    G[GitHub Actions<br/>Slim CI + prod build] --> D
    H[Dagster] --> D
    D --> I[dbt docs on GitHub Pages]
```

## Lineage

```mermaid
flowchart LR
    classDef source fill:#3E9A6A,color:#fff,stroke:none
    classDef staging fill:#5BA4C7,color:#fff,stroke:none
    classDef core fill:#14617E,color:#fff,stroke:none
    classDef mart fill:#6A3E8E,color:#fff,stroke:none
    classDef py fill:#F2B632,color:#172541,stroke:none
    classDef exposure fill:#E8833A,color:#fff,stroke:none

    s_l[airbnb.listings]:::source --> src_listings:::staging
    s_h[airbnb.hosts]:::source --> src_hosts:::staging
    s_r[airbnb.reviews]:::source --> src_reviews:::staging
    s_l --> scd_raw_listings[scd_raw_listings<br/>snapshot]:::core
    s_h --> scd_raw_hosts[scd_raw_hosts<br/>snapshot]:::core

    src_listings --> dim_listings_cleansed:::core
    src_hosts --> dim_hosts_cleansed[dim_hosts_cleansed<br/>v1 / v2]:::core
    src_reviews --> fct_reviews[fct_reviews<br/>incremental]:::core

    dim_listings_cleansed --> dim_listings_w_hosts:::mart
    dim_hosts_cleansed --> dim_listings_w_hosts
    dim_listings_cleansed --> int_host_performance:::mart
    dim_hosts_cleansed --> int_host_performance
    dim_listings_cleansed --> dim_long_term_listings[dim_long_term_listings<br/>Python]:::py
    fct_reviews --> fct_reviews_sentiment_score[fct_reviews_sentiment_score<br/>Python + TextBlob]:::py

    seed[seed_full_moon_dates]:::source --> mart_fullmoon_reviews[mart_fullmoon_reviews<br/>microbatch]:::mart
    fct_reviews --> mart_fullmoon_reviews

    mart_fullmoon_reviews --> bi[Power BI report<br/>exposure]:::exposure
    dim_listings_w_hosts --> bi
    int_host_performance --> bi
```

Lineage in dbt docs:

![dbt lineage](assets/dbt-dag.png)

---

## Power BI report

| Overview | Hosts & Pricing | Pipeline Health |
|---|---|---|
| ![Overview](assets/dashboard-overview.png) | ![Hosts & Pricing](assets/dashboard-hosts-pricing.png) | ![Pipeline Health](assets/dashboard-pipeline-health.png) |

- **Overview:** reviews, guest satisfaction, negative reviews, listings, prices and hosts over time (Deneb KPI cards with gradient trends).
- **Hosts & Pricing:** top-10 hosts leaderboard (HTML), market concentration (Deneb Lorenz curve), price by host status and portfolio size.
- **Pipeline Health:** reads dbt's `run_results.json` to show checks passed, warnings, the slowest models and a **Gantt chart of the dbt build across threads**.

The report is saved as **PBIP / TMDL**, so the semantic model and every visual are version-controlled in Git.

## Key insights

- **COVID-19:** reviews dropped **53%** in 2020.
- **The market is fragmented:** 90% of hosts list a single place; the top 10 hosts own only **2.3%** of listings, and the top 10% own 27%.
- **Superhosts charge more**, except for hotel rooms. Bigger hosts charge more.
- **The full-moon effect is a myth:** chi-square test on full moon vs review sentiment gives χ² = 4.84, **p = 0.089**, Cramér's V = 0.003.
- **Data quality:** tests flag a listing priced above $5,000 and exact duplicate reviews without text in the raw data (filtered out in `fct_reviews`).

---

## What's inside

### dbt
- Layered models: `src_` (staging) → `dim_` / `fct_` → `int_` / `mart_`
- Materializations: view, table, ephemeral, **incremental**, **microbatch**
- **Snapshots (SCD Type 2)**, seeds, sources with freshness
- **Python models** (Snowpark): long-term listings, TextBlob sentiment score
- **Model versions** (`dim_hosts_cleansed` v1 / v2) and **enforced contracts** on every model the BI layer reads
- 130+ tests: generic, singular, custom generic, **unit tests**, `dbt_utils`, `dbt_expectations`
- Macros, hooks (audit log), grants, variables, analyses, exposure
- **dbt_project_evaluator: 0 warnings**, 100% documentation and test coverage
- Cross-database SQL (`dbt.dateadd`, portable casts) so the project runs on both engines

### DevOps
- Feature branches + Pull Requests, branch protection on `main`
- GitHub Actions:
  - `pr-slim-ci.yml`: builds only modified models (`state:modified+`, `--defer` to prod), and catches **breaking contract changes**
  - `prod-build.yml`: production build on merge to `main`
  - `pr-cleanup.yml`: drops the PR schema when a PR closes
- Dagster orchestration (`my_dagster_project/`)

---

## Run it locally (DuckDB, no cloud account)

```bash
git clone https://github.com/rehamessa/dbt-snowflake-airbnb.git
cd dbt-snowflake-airbnb
python -m venv .venv
.venv\Scripts\activate          # macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt

# put the raw CSVs in data_export/: raw_listings.csv, raw_hosts.csv, raw_reviews.csv
cd airbnb
dbt deps
dbt build --profiles-dir _local_profiles
```

The whole project builds locally in about 40 seconds. The two Snowpark Python models run on Snowflake only.

## Project structure

```
├── airbnb/                    dbt project
│   ├── models/
│   │   ├── src/airbnb/        staging models + sources
│   │   ├── dim/  fct/         core models
│   │   ├── intermediate/      int_host_performance
│   │   └── mart/              mart_fullmoon_reviews
│   ├── snapshots/  seeds/  macros/  tests/  analyses/
│   ├── _local_profiles/       DuckDB profile (no secrets)
│   └── _prod_profiles/        CI profile (env vars only)
├── PBI/                       Power BI project (PBIP) + dbt artifacts
├── my_dagster_project/        Dagster orchestration
├── docs/                      dbt docs site (GitHub Pages)
├── assets/                    screenshots
├── .github/workflows/         CI/CD
└── backup_to_csv.py           Snowflake → CSV backup
```

---

**Reham Essa** · Data Analyst / BI Developer
