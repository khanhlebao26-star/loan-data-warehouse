WITH monthly AS (
    SELECT
        DATE_TRUNC(
            'month',
            loan_date
        ) :: DATE AS month_start,
        COUNT(*) AS loan_count,
        SUM(loan_amount) AS disbursed_amount
    FROM
        dw.fact_loan
    GROUP BY
        1
)
SELECT
    month_start,
    loan_count,
    disbursed_amount,
    SUM(disbursed_amount) over (
        ORDER BY
            month_start
    ) AS cumulative_disbursed
FROM
    monthly
ORDER BY
    month_start;
WITH paid_by_loan AS (
        SELECT
            loan_id,
            SUM(payment_amount) FILTER (
                WHERE
                    paid_date <= DATE '2025-12-31'
            ) AS principal_paid
        FROM
            dw.fact_payment
        GROUP BY
            loan_id
    )
SELECT
    p.product_name,
    C.region,
    COUNT(*) AS loan_count,
    SUM(
        l.loan_amount
    ) AS total_disbursed,
    SUM(
        GREATEST(
            l.loan_amount - COALESCE(
                pb.principal_paid,
                0
            ),
            0
        )
    ) AS estimated_outstanding_principal
FROM
    dw.fact_loan AS l
    JOIN dw.dim_customer AS C
    ON C.customer_id = l.customer_id
    JOIN dw.dim_product AS p
    ON p.product_name = l.product_name
    LEFT JOIN paid_by_loan AS pb
    ON pb.loan_id = l.loan_id
WHERE
    l.loan_date <= DATE '2025-12-31'
GROUP BY
    p.product_name,
    C.region
ORDER BY
    p.product_name,
    C.region;
SELECT
    DATE_TRUNC(
        'month',
        fp.due_date
    ) :: DATE AS due_month,
    p.product_name,
    C.region,
    COUNT(*) AS installments_due_by_snapshot,
    COUNT(*) FILTER (
        WHERE
            fp.paid_date <= DATE '2025-12-31'
    ) AS paid_by_snapshot,
    COUNT(*) FILTER (
        WHERE
            fp.paid_date <= DATE '2025-12-31'
            AND fp.paid_date > fp.due_date
    ) AS paid_late_by_snapshot,
    COUNT(*) FILTER (
        WHERE
            fp.due_date < DATE '2025-12-31'
            AND (
                fp.paid_date IS NULL
                OR fp.paid_date > DATE '2025-12-31'
            )
    ) AS overdue_unpaid_by_snapshot,
    ROUND(100.0 * COUNT(*) FILTER (
WHERE
    fp.paid_date <= DATE '2025-12-31'
    AND fp.paid_date > fp.due_date) / NULLIF(COUNT(*) FILTER (
WHERE
    fp.paid_date <= DATE '2025-12-31'), 0), 2) AS late_rate_pct
FROM
    dw.fact_payment AS fp
    JOIN dw.fact_loan AS l
    ON l.loan_id = fp.loan_id
    JOIN dw.dim_customer AS C
    ON C.customer_id = l.customer_id
    JOIN dw.dim_product AS p
    ON p.product_name = l.product_name
WHERE
    fp.due_date <= DATE '2025-12-31'
GROUP BY
    1,
    2,
    3
ORDER BY
    1,
    2,
    3;
