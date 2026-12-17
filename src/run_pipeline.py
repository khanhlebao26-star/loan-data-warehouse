import os
import pandas as pd
from dotenv import load_dotenv
from pathlib import Path
from sqlalchemy import text, create_engine, URL


ROOT_DIR = Path(__file__).resolve().parents[1]
# print(ROOT_DIR)

load_dotenv(ROOT_DIR / ".env")

postgres_db = os.getenv("POSTGRES_DB")
postgres_user = os.getenv("POSTGRES_USER")
postgres_password = os.getenv("POSTGRES_PASSWORD")

# print(f"DB: {postgres_db}, User: {postgres_user}")

if not all([postgres_db, postgres_user, postgres_password]):
    raise ValueError("Missing PostgreSQL Environment variables")

connection_url = URL.create(
    drivername="postgresql+psycopg",
    username=postgres_user,
    password=postgres_password,
    host="localhost",
    port=5433,
    database=postgres_db,
)

engine = create_engine(connection_url)

files = {
    "stg_customers": ROOT_DIR / "data" / "raw" / "customers.csv",
    "stg_loans": ROOT_DIR / "data" / "raw" / "loans.csv",
    "stg_payments": ROOT_DIR / "data" / "raw" / "payments.csv"
}

dataframes = {}

for table_name, file_path in files.items():
    df = pd.read_csv(file_path, dtype=str, keep_default_na=False)
    dataframes[table_name] = df
    print(f"Đã đọc {file_path.name}: {len(df)} dòng, {len(df.columns)} cột")
    
    
with engine.begin() as conn:
    conn.execute(text("""
        TRUNCATE TABLE
            staging.stg_payments,
            staging.stg_loans,
            staging.stg_customers
    """))
    
    for table_name, df in dataframes.items():
        df.to_sql(
            name=table_name,
            schema="staging",
            con=conn,
            if_exists="append",
            index=False,
            chunksize=1000,
        )    
        print(f"Đã nạp stading.{table_name}: {len(df)} dòng")