-- 1. Nạp bảng dim_date
WITH source_dates AS (
    SELECT
        signup_date :: DATE AS date_day
    FROM
        staging.stg_customers
    WHERE
        pg_input_is_valid(
            signup_date,
            'date'
        )
    UNION
    SELECT
        loan_date :: DATE
    FROM
        staging.stg_loans
    WHERE
        pg_input_is_valid(
            loan_date,
            'date'
        )
    UNION
    SELECT
        due_date :: DATE
    FROM
        staging.stg_payments
    WHERE
        pg_input_is_valid(
            due_date,
            'date'
        )
    UNION
    SELECT
        paid_date :: DATE
    FROM
        staging.stg_payments
    WHERE
        NULLIF(
            paid_date,
            ''
        ) IS NOT NULL
        AND pg_input_is_valid(
            paid_date,
            'date'
        )
),
calendar AS (
    SELECT
        generate_series(
            (
                SELECT
                    MIN(date_day)
                FROM
                    source_dates
            ) :: TIMESTAMP,
            (
                SELECT
                    MAX(date_day)
                FROM
                    source_dates
            ) :: TIMESTAMP,
            INTERVAL '1 day'
        ) :: DATE AS date_day
)
INSERT INTO
    dw.dim_date (
        date_day,
        calendar_year,
        quarter,
        MONTH,
        day_of_month
    )
SELECT
    date_day,
    EXTRACT(
        YEAR
        FROM
            date_day
    ) :: SMALLINT,
    EXTRACT(
        quarter
        FROM
            date_day
    ) :: SMALLINT,
    EXTRACT(
        MONTH
        FROM
            date_day
    ) :: SMALLINT,
    EXTRACT(
        DAY
        FROM
            date_day
    ) :: SMALLINT
FROM
    calendar
    ON conflict (date_day) DO nothing;
-- 2. Nạp bảng dim_customer
    WITH parsed AS materialized (
        SELECT
            customer_id,
            CASE
                WHEN pg_input_is_valid(
                    signup_date,
                    'date'
                ) THEN signup_date :: DATE
            END AS signup_date,
            region
        FROM
            staging.stg_customers
        WHERE
            NULLIF(
                customer_id,
                ''
            ) IS NOT NULL
    ),
    ranked AS (
        SELECT
            customer_id,
            signup_date,
            region,
            ROW_NUMBER() over (
                PARTITION BY customer_id
                ORDER BY
                    signup_date,
                    region
            ) AS row_num
        FROM
            parsed
        WHERE
            signup_date IS NOT NULL
            AND NULLIF(
                region,
                ''
            ) IS NOT NULL
    )
INSERT INTO
    dw.dim_customer (
        customer_id,
        signup_date,
        region
    )
SELECT
    customer_id,
    signup_date,
    region
FROM
    ranked
WHERE
    row_num = 1
    ON conflict (customer_id) DO nothing;
-- 3. Nạp bảng dim_product
INSERT INTO
    dw.dim_product (product_name)
SELECT
    DISTINCT product
FROM
    staging.stg_loans
WHERE
    NULLIF(
        product,
        ''
    ) IS NOT NULL
    ON conflict (product_name) DO nothing;
WITH parsed_loans AS materialized (
        SELECT
            loan_id,
            customer_id,
            product AS product_name,
            CASE
                WHEN pg_input_is_valid(
                    loan_date,
                    'date'
                ) THEN loan_date :: DATE
            END AS loan_date,
            CASE
                WHEN pg_input_is_valid(
                    loan_amount,
                    'numeric'
                ) THEN loan_amount :: numeric
            END AS loan_amount,
            CASE
                WHEN pg_input_is_valid(
                    term_months,
                    'smallint'
                ) THEN term_months :: SMALLINT
            END AS term_months,
            status,
            ROW_NUMBER() over (
                PARTITION BY loan_id
                ORDER BY
                    loaded_at
            ) AS row_num
        FROM
            staging.stg_loans
    ),
    valid_loans AS (
        SELECT
            *
        FROM
            parsed_loans
        WHERE
            row_num = 1
            AND loan_date IS NOT NULL
            AND loan_amount IS NOT NULL
            AND loan_amount >= 0
            AND term_months IS NOT NULL
            AND term_months > 0
            AND status IN (
                'active',
                'closed',
                'defaulted'
            )
    )
INSERT INTO
    dw.fact_loan (
        loan_id,
        customer_id,
        product_name,
        loan_date,
        loan_amount,
        term_months,
        status
    )
SELECT
    l.loan_id,
    l.customer_id,
    l.product_name,
    l.loan_date,
    l.loan_amount,
    l.term_months,
    l.status
FROM
    valid_loans AS l
    JOIN dw.dim_customer AS C
    ON C.customer_id = l.customer_id
    JOIN dw.dim_product AS p
    ON p.product_name = l.product_name
    JOIN dw.dim_date AS d
    ON d.date_day = l.loan_date
    ON conflict (loan_id) DO nothing;
WITH parsed_payments AS materialized (
        SELECT
            payment_id,
            loan_id,
            CASE
                WHEN pg_input_is_valid(
                    due_date,
                    'date'
                ) THEN due_date :: DATE
            END AS due_date,
            CASE
                WHEN NULLIF(
                    paid_date,
                    ''
                ) IS NULL THEN NULL
                WHEN pg_input_is_valid(
                    paid_date,
                    'date'
                ) THEN paid_date :: DATE
            END AS paid_date,
            CASE
                WHEN NULLIF(
                    payment_amount,
                    ''
                ) IS NULL THEN NULL
                WHEN pg_input_is_valid(
                    payment_amount,
                    'numeric'
                ) THEN payment_amount :: numeric
            END AS payment_amount,
            paid_date AS raw_paid_date,
            payment_amount AS raw_payment_amount,
            ROW_NUMBER() over (
                PARTITION BY payment_id
                ORDER BY
                    loaded_at
            ) AS row_num
        FROM
            staging.stg_payments
    ),
    valid_payments AS (
        SELECT
            *
        FROM
            parsed_payments
        WHERE
            row_num = 1
            AND due_date IS NOT NULL
            AND (
                raw_paid_date = ''
                OR paid_date IS NOT NULL
            )
            AND (
                raw_payment_amount = ''
                OR (
                    payment_amount IS NOT NULL
                    AND payment_amount >= 0
                )
            )
            AND (
                (
                    raw_paid_date = ''
                    AND raw_payment_amount = ''
                )
                OR (
                    paid_date IS NOT NULL
                    AND payment_amount IS NOT NULL
                )
            )
    )
INSERT INTO
    dw.fact_payment (
        payment_id,
        loan_id,
        due_date,
        paid_date,
        payment_amount
    )
SELECT
    p.payment_id,
    p.loan_id,
    p.due_date,
    p.paid_date,
    p.payment_amount
FROM
    valid_payments AS p
    JOIN dw.fact_loan AS l
    ON l.loan_id = p.loan_id
    JOIN dw.dim_date AS due_day
    ON due_day.date_day = p.due_date
    LEFT JOIN dw.dim_date AS paid_day
    ON paid_day.date_day = p.paid_date
WHERE
    p.paid_date IS NULL
    OR (
        paid_day.date_day IS NOT NULL
        AND p.paid_date >= l.loan_date
    )
    ON conflict (payment_id) DO nothing;
