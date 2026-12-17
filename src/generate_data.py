"""Generate deterministic, fictional CSV data for the loan warehouse MVP."""

import csv
import random
from calendar import monthrange
from datetime import date, timedelta
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path


SEED = 42
AS_OF_DATE = date(2025, 12, 31)
CUSTOMER_COUNT = 600
LOAN_COUNT = 1_500
OUTPUT_DIR = Path(__file__).resolve().parents[1] / "data" / "raw"


def random_date(rng: random.Random, start: date, end: date) -> date:
    """Return a random date in the inclusive range."""
    return start + timedelta(days=rng.randint(0, (end - start).days))


def add_months(value: date, months: int) -> date:
    """Add calendar months, keeping the day where possible."""
    month_index = value.month - 1 + months
    year = value.year + month_index // 12
    month = month_index % 12 + 1
    day = min(value.day, monthrange(year, month)[1])
    return date(year, month, day)


def money(value: Decimal) -> str:
    return str(value.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP))


def write_csv(path: Path, fieldnames: list[str], rows: list[dict[str, str]]) -> None:
    with path.open("w", newline="", encoding="utf-8") as file:
        writer = csv.DictWriter(file, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def main() -> None:
    rng = random.Random(SEED)
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    customers = []
    for number in range(1, CUSTOMER_COUNT + 1):
        customers.append(
            {
                "customer_id": f"C{number:05d}",
                "signup_date": random_date(rng, date(2021, 1, 1), date(2024, 12, 31)).isoformat(),
                "region": rng.choice(["North", "Central", "South", "Mekong"]),
            }
        )

    loans = []
    payments = []
    products = ["Personal", "Auto", "Home", "Education"]
    terms = [6, 12, 18]

    for loan_number in range(1, LOAN_COUNT + 1):
        loan_id = f"L{loan_number:06d}"
        loan_date = random_date(rng, date(2022, 1, 1), date(2025, 6, 30))
        principal = Decimal(rng.randrange(500_000, 50_000_001)).quantize(Decimal("0.01"))
        term_months = rng.choice(terms)
        loans.append(
            {
                "loan_id": loan_id,
                "customer_id": rng.choice(customers)["customer_id"],
                "loan_date": loan_date.isoformat(),
                "product": rng.choice(products),
                "loan_amount": money(principal),
                "term_months": str(term_months),
                "status": rng.choices(
                    ["active", "closed", "defaulted"], weights=[55, 38, 7], k=1
                )[0],
            }
        )

        # Payments are principal-only for this MVP; interest and fees are omitted.
        regular_installment = (principal / term_months).quantize(Decimal("0.01"))
        for installment_number in range(1, term_months + 1):
            due_date = add_months(loan_date, installment_number)
            installment_amount = (
                principal - regular_installment * (term_months - 1)
                if installment_number == term_months
                else regular_installment
            )
            paid_date = ""
            payment_amount = ""
            if due_date <= AS_OF_DATE and rng.random() < 0.82:
                delay_days = rng.choices([-3, 0, 7, 20, 45], weights=[12, 48, 22, 13, 5], k=1)[0]
                paid_date = (due_date + timedelta(days=delay_days)).isoformat()
                payment_amount = money(installment_amount)
            payments.append(
                {
                    "payment_id": f"P{loan_number:06d}_{installment_number:02d}",
                    "loan_id": loan_id,
                    "due_date": due_date.isoformat(),
                    "paid_date": paid_date,
                    "payment_amount": payment_amount,
                }
            )

    # Add a few deliberate data-quality problems for the ETL to detect.
    customers.append(dict(customers[0]))  # duplicate customer_id
    bad_customer_date = dict(customers[1])
    bad_customer_date["customer_id"] = "C_BAD_DATE"
    bad_customer_date["signup_date"] = "31-13-2024"
    customers.append(bad_customer_date)

    bad_loan = dict(loans[0])
    bad_loan["loan_id"] = "L_BAD_CUSTOMER"
    bad_loan["customer_id"] = "C_DOES_NOT_EXIST"
    loans.append(bad_loan)
    negative_loan = dict(loans[1])
    negative_loan["loan_id"] = "L_NEGATIVE_AMOUNT"
    negative_loan["loan_amount"] = "-100000.00"
    loans.append(negative_loan)

    duplicate_payment = dict(payments[0])
    payments.append(duplicate_payment)  # duplicate payment_id
    bad_payment_date = dict(payments[1])
    bad_payment_date["payment_id"] = "P_BAD_DATE"
    bad_payment_date["due_date"] = "not-a-date"
    payments.append(bad_payment_date)

    write_csv(OUTPUT_DIR / "customers.csv", ["customer_id", "signup_date", "region"], customers)
    write_csv(
        OUTPUT_DIR / "loans.csv",
        ["loan_id", "customer_id", "loan_date", "product", "loan_amount", "term_months", "status"],
        loans,
    )
    write_csv(
        OUTPUT_DIR / "payments.csv",
        ["payment_id", "loan_id", "due_date", "paid_date", "payment_amount"],
        payments,
    )

    print(f"CSV files created in: {OUTPUT_DIR}")
    print(f"customers.csv: {len(customers):,} rows (including deliberate bad rows)")
    print(f"loans.csv:     {len(loans):,} rows (including deliberate bad rows)")
    print(f"payments.csv:  {len(payments):,} rows (including deliberate bad rows)")
    print("Amounts are fictional and payment_amount represents principal paid only.")


if __name__ == "__main__":
    main()
