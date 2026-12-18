CREATE schema IF NOT EXISTS dw;
CREATE TABLE IF NOT EXISTS dw.dim_date (
    date_day DATE primary key,
    calendar_year SMALLINT NOT NULL,
    quarter SMALLINT NOT NULL CHECK (
        quarter BETWEEN 1
        AND 4
    ),
    MONTH SMALLINT NOT NULL CHECK (
        MONTH BETWEEN 1
        AND 12
    ),
    day_of_month SMALLINT NOT NULL CHECK (
        day_of_month BETWEEN 1
        AND 31
    )
);
CREATE TABLE IF NOT EXISTS dw.dim_customer (
    customer_id text primary key,
    signup_date DATE NOT NULL,
    region text NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.dim_product (
    product_name text primary key
);
CREATE TABLE IF NOT EXISTS dw.fact_loan (
    loan_id text primary key,
    customer_id text NOT NULL references dw.dim_customer(customer_id),
    product_name text NOT NULL references dw.dim_product(product_name),
    loan_date DATE NOT NULL references dw.dim_date(date_day),
    loan_amount numeric(
        14,
        2
    ) NOT NULL CHECK (
        loan_amount >= 0
    ),
    term_months SMALLINT NOT NULL CHECK (
        term_months > 0
    ),
    status text NOT NULL CHECK (status IN ('active', 'closed', 'defaulted'))
);
CREATE TABLE IF NOT EXISTS dw.fact_payment (
    payment_id text primary key,
    loan_id text NOT NULL references dw.fact_loan(loan_id),
    due_date DATE NOT NULL references dw.dim_date(date_day),
    paid_date DATE references dw.dim_date(date_day),
    payment_amount numeric(
        14,
        2
    ) CHECK (
        payment_amount >= 0
    )
);
