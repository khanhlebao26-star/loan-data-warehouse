-- ID khách hàng bị trùng
SELECT
    customer_id,
    COUNT(*) AS row_count
FROM
    staging.stg_customers
GROUP BY
    customer_id
HAVING
    COUNT(*) > 1;
-- Ngày đăng ký sai định dạng
SELECT
    customer_id,
    signup_date
FROM
    staging.stg_customers
WHERE
    NOT pg_input_is_valid(
        signup_date,
        'date'
    );
-- Khoản vay có số tiền không hợp lệ hoặc âm
SELECT
    loan_id,
    loan_amount
FROM
    staging.stg_loans
WHERE
    NOT pg_input_is_valid(
        loan_amount,
        'numeric'
    )
    OR CASE
        WHEN pg_input_is_valid(
            loan_amount,
            'numeric'
        ) THEN loan_amount :: numeric < 0
        ELSE FALSE
    END;
-- Khoản vay tham chiếu khách hàng không tồn tại
SELECT
    l.loan_id,
    l.customer_id
FROM
    staging.stg_loans AS l
    LEFT JOIN staging.stg_customers AS C
    ON C.customer_id = l.customer_id
WHERE
    C.customer_id IS NULL;
-- Ngày đến hạn thanh toán không hợp lệ
SELECT
    payment_id,
    due_date
FROM
    staging.stg_payments
WHERE
    NOT pg_input_is_valid(
        due_date,
        'date'
    );
-- ID thanh toán bị trùng
SELECT
    payment_id,
    COUNT(*) AS row_count
FROM
    staging.stg_payments
GROUP BY
    payment_id
HAVING
    COUNT(*) > 1;
