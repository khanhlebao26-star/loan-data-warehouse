# Loan Data Warehouse

**An end-to-end data engineering project that transforms synthetic loan and payment data into an analytical warehouse.**

![Python](https://img.shields.io/badge/Python-3.9%2B-3776AB?logo=python&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-18-4169E1?logo=postgresql&logoColor=white)
![Docker Compose](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)

> Synthetic data only. No real customer or financial records are used.

## Contents

- [Project goals](#project-goals)
- [Data pipeline](#data-pipeline)
- [Technology](#technology)
- [Repository structure](#repository-structure)
- [Synthetic input data](#synthetic-input-data)
- [Warehouse model](#warehouse-model)
- [Data definitions and limitations](#data-definitions-and-limitations)
- [Prerequisites](#prerequisites)
- [Setup](#setup)
- [Run the pipeline](#run-the-pipeline)
- [Expected row counts](#expected-row-counts)
- [Stop PostgreSQL](#stop-postgresql)
- [Future improvements](#future-improvements)

## Project goals

The warehouse supports questions such as:

- How much was disbursed each month?
- What is the estimated outstanding principal by product and customer region?
- How many installments were paid late or were overdue and unpaid at the reporting snapshot?
- How do payment outcomes vary by month, product, and region?

This project focuses on Python, SQL, ETL, data quality, and dimensional modeling. It does not use machine learning or real customer data.

## Data pipeline

````mermaid
flowchart LR
    A[Generated CSV files] --> B[Python and pandas]
    B --> C[PostgreSQL staging]
    C --> D[SQL data quality checks]
    D --> E[Warehouse dimensions and facts]
    E --> F[SQL reports]
```s
````

## Technology

- Python
- pandas
- SQLAlchemy
- psycopg
- PostgreSQL 18
- Docker Compose
- SQL

## Repository structure

```text
loan-data-warehouse/
├── data/
│   └── raw/
│       ├── customers.csv
│       ├── loans.csv
│       └── payments.csv
├── src/
│   ├── generate_data.py
│   └── run_pipeline.py
├── sql/
│   ├── 01_create_staging.sql
│   ├── 02_profile_staging.sql
│   ├── 03_create_warehouse.sql
│   ├── 04_transform_warehouse.sql
│   └── 05_reports.sql
├── .env.example
├── .gitignore
├── compose.yaml
├── requirements.txt
└── README.md
```

## Synthetic input data

All data in this project is fictional and generated locally by `src/generate_data.py`. The generator uses a fixed random seed, so it produces repeatable data.

| File            | Grain                             | Main columns                                                                             |
| --------------- | --------------------------------- | ---------------------------------------------------------------------------------------- |
| `customers.csv` | One row per customer              | `customer_id`, `signup_date`, `region`                                                   |
| `loans.csv`     | One row per loan                  | `loan_id`, `customer_id`, `loan_date`, `product`, `loan_amount`, `term_months`, `status` |
| `payments.csv`  | One row per scheduled installment | `payment_id`, `loan_id`, `due_date`, `paid_date`, `payment_amount`                       |

The generator deliberately adds a few data quality issues so the pipeline can be exercised:

- A duplicate customer ID: `C00001`
- An invalid customer signup date: `C_BAD_DATE`
- A loan referencing a nonexistent customer: `L_BAD_CUSTOMER`
- A loan with a negative amount: `L_NEGATIVE_AMOUNT`
- A duplicate payment ID: `P000001_01`
- An invalid payment due date: `P_BAD_DATE`

The payment data represents principal only. It does not include interest or fees.

## Warehouse model

The warehouse uses two PostgreSQL schemas:

- `staging` holds the CSV data as text before validation and transformation.
- `dw` holds the dimensions and fact tables used for analysis.

| Table             | Grain                             |
| ----------------- | --------------------------------- |
| `dw.dim_date`     | One row per calendar date         |
| `dw.dim_customer` | One row per valid customer        |
| `dw.dim_product`  | One row per product               |
| `dw.fact_loan`    | One row per valid loan            |
| `dw.fact_payment` | One row per scheduled installment |

An unpaid scheduled installment is retained in `dw.fact_payment` with `paid_date` and `payment_amount` set to `NULL`.

### Entity relationships

```mermaid
erDiagram
    DIM_CUSTOMER ||--o{ FACT_LOAN : has
    DIM_PRODUCT ||--o{ FACT_LOAN : classifies
    DIM_DATE ||--o{ FACT_LOAN : loan_date
    FACT_LOAN ||--o{ FACT_PAYMENT : schedules
    DIM_DATE ||--o{ FACT_PAYMENT : due_date
    DIM_DATE ||--o{ FACT_PAYMENT : paid_date
```

## Data definitions and limitations

- The reporting snapshot date is **2025-12-31**.
- `payment_amount` is the principal paid for an installment. Interest and fees are not modeled.
- The outstanding balance report estimates remaining principal as loan principal minus principal paid by the snapshot date.
- Unpaid installments do not have a scheduled amount in the input data. The project can count overdue unpaid installments, but cannot calculate their total overdue monetary amount.
- Loan status is generated independently of payment history, so `active`, `closed`, and `defaulted` should not be interpreted as reconciled real-world statuses.
- The data is for learning and portfolio demonstration only. It is not suitable for lending or credit decisions.

## Prerequisites

- Windows with PowerShell
- Python 3.9 or newer
- Docker Desktop with Docker Compose
- Git

Docker Compose publishes PostgreSQL on host port `5433` and container port `5432`. The non-default host port avoids conflicts with a PostgreSQL installation already using port `5432`.

## Setup

Clone the repository and enter its directory:

```powershell
git clone https://github.com/khanhlebao26-star/loan-data-warehouse.git
cd loan-data-warehouse
```

Create and activate a virtual environment:

```powershell
py -m venv .venv
.venv\Scripts\Activate.ps1
```

Install the Python dependencies:

```powershell
python -m pip install -r requirements.txt
```

Create the local environment file:

```powershell
Copy-Item .env.example .env
```

The example file contains local development settings:

```text
POSTGRES_DB=loans_dw
POSTGRES_USER=loan_user
POSTGRES_PASSWORD=loan_dev_password_2026
```

You may change the password in your local `.env`. Do not commit `.env`; it is excluded by `.gitignore`. The example credentials are for local development only.

> PostgreSQL initializes its database user and password when the data volume is first created. Changing values in `.env` later does not automatically change credentials in an existing database volume.

Start PostgreSQL:

```powershell
docker compose up -d db
docker compose ps
```

Check that PostgreSQL is ready. The commands below use the defaults from `.env.example`. If you changed `POSTGRES_USER` or `POSTGRES_DB`, substitute your values:

```powershell
docker compose exec db pg_isready -U loan_user -d loans_dw
```

## Run the pipeline

Run these steps from the repository root.

### 1. Generate the CSV files

The CSV files are included in `data/raw/`. To regenerate them:

```powershell
python .\src\generate_data.py
```

The generator writes the files to `data/raw/`.

### 2. Create staging tables

```powershell
Get-Content .\sql\01_create_staging.sql -Raw |
  docker compose exec -T db psql -U loan_user -d loans_dw
```

Staging columns use the `TEXT` type so invalid values can be loaded and inspected before casting.

### 3. Load CSV files into staging

```powershell
python .\src\run_pipeline.py
```

The Python pipeline:

1. Reads all three CSV files with pandas.
2. Connects to PostgreSQL using the settings in `.env`.
3. Truncates the staging tables.
4. Reloads the CSV data into staging.

This is a full refresh of staging. Running it again with the same CSV files should leave staging row counts unchanged.

### 4. Inspect staging data quality

```powershell
Get-Content .\sql\02_profile_staging.sql -Raw |
  docker compose exec -T db psql -U loan_user -d loans_dw
```

This script reports the deliberate duplicate IDs, invalid dates, negative amount, and orphan loan. It does not modify the staging rows.

### 5. Create warehouse tables

```powershell
Get-Content .\sql\03_create_warehouse.sql -Raw |
  docker compose exec -T db psql -U loan_user -d loans_dw
```

### 6. Transform staging data into the warehouse

```powershell
Get-Content .\sql\04_transform_warehouse.sql -Raw |
  docker compose exec -T db psql -U loan_user -d loans_dw
```

Invalid and duplicate records are excluded from the warehouse facts and dimensions. Staging remains available for inspection.

### 7. Run reports

```powershell
Get-Content .\sql\05_reports.sql -Raw |
  docker compose exec -T db psql -U loan_user -d loans_dw
```

The report script contains:

1. Monthly disbursements and cumulative disbursements.
2. Estimated outstanding principal by product and region.
3. Payment lateness and overdue unpaid installment counts by due month, product, and region.

The delinquency rate is late installments paid by the snapshot date divided by installments paid by the snapshot date. Overdue unpaid installments are reported separately.

## Expected row counts

With the included generated CSV files, the expected input counts are:

| Source file     |   Rows |
| --------------- | -----: |
| `customers.csv` |    602 |
| `loans.csv`     |  1,502 |
| `payments.csv`  | 17,942 |

The expected warehouse counts after transformation are:

| Warehouse table   |   Rows |
| ----------------- | -----: |
| `dw.dim_date`     |  2,185 |
| `dw.dim_customer` |    600 |
| `dw.dim_product`  |      4 |
| `dw.fact_loan`    |  1,500 |
| `dw.fact_payment` | 17,940 |

The date dimension currently spans `2021-01-04` through `2026-12-28`.

To check the fact table counts:

```powershell
docker compose exec db psql -U loan_user -d loans_dw -c "SELECT 'loans' AS table_name, COUNT(*) FROM dw.fact_loan UNION ALL SELECT 'payment_schedule', COUNT(*) FROM dw.fact_payment;"
```

If you customized `POSTGRES_USER` or `POSTGRES_DB`, update the `-U` and `-d` values in the command.

## Stop PostgreSQL

Stop the container while keeping the named database volume:

```powershell
docker compose down
```

The database volume preserves PostgreSQL data between starts. Avoid `docker compose down -v` unless you intentionally want to delete the local database volume.

## Future improvements

Possible extensions after the MVP include:

- Add automated database quality tests.
- Write rejected records to dedicated quarantine tables.
- Add logging and structured error handling to the Python pipeline.
- Add incremental loading instead of full refresh.
- Add a dashboard for the SQL reports.
- Schedule the pipeline with Airflow or another workflow tool.
