CREATE schema IF NOT EXISTS staging;
CREATE TABLE IF NOT EXISTS staging.stg_customers (
    customer_id text,
    signup_date text,
    region text,
    loaded_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS staging.stg_loans (
    loan_id text,
    customer_id text,
    loan_date text,
    product text,
    loan_amount text,
    term_months text,
    status text,
    loaded_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS staging.stg_payments (
    payment_id text,
    loan_id text,
    due_date text,
    paid_date text,
    payment_amount text,
    loaded_at timestamptz NOT NULL DEFAULT now()
);
