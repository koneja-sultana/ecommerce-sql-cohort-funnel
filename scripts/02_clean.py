"""Validate and clean the raw Olist CSVs, write data/clean/*.parquet.

Cleaning is deliberately light. We drop exact duplicate rows, trim text, cast
types and keep every other anomaly in place, because the SQL data-quality file
(sql/01_data_quality.sql) reports and handles them. Prints row counts, nulls
and duplicate counts for every table.
"""
from pathlib import Path
import duckdb
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
RAW, CLEAN = ROOT / "data" / "raw", ROOT / "data" / "clean"
CLEAN.mkdir(parents=True, exist_ok=True)

SPEC = {  # file -> (table, key columns, timestamp columns)
    "olist_customers_dataset.csv": ("customers", ["customer_id"], []),
    "olist_orders_dataset.csv": ("orders", ["order_id"], [
        "order_purchase_timestamp", "order_approved_at", "order_delivered_carrier_date",
        "order_delivered_customer_date", "order_estimated_delivery_date"]),
    "olist_order_items_dataset.csv": ("order_items", ["order_id", "order_item_id"], ["shipping_limit_date"]),
    "olist_order_payments_dataset.csv": ("order_payments", ["order_id", "payment_sequential"], []),
    "olist_order_reviews_dataset.csv": ("order_reviews", ["review_id", "order_id"],
                                        ["review_creation_date", "review_answer_timestamp"]),
    "olist_products_dataset.csv": ("products", ["product_id"], []),
    "olist_sellers_dataset.csv": ("sellers", ["seller_id"], []),
    "product_category_name_translation.csv": ("category_translation", ["product_category_name"], []),
}

for fname, (table, key, ts) in SPEC.items():
    df = pd.read_csv(RAW / fname, encoding="utf-8-sig", dtype={"customer_zip_code_prefix": str,
                                                                "seller_zip_code_prefix": str})
    n_raw = len(df)
    exact_dupes = int(df.duplicated().sum())
    df = df.drop_duplicates()
    key_dupes = int(df.duplicated(subset=key).sum())
    for c in df.columns:
        if not pd.api.types.is_numeric_dtype(df[c]) and not pd.api.types.is_datetime64_any_dtype(df[c]):
            df[c] = df[c].str.strip()
    for c in ts:
        df[c] = pd.to_datetime(df[c], errors="coerce")
    if table == "products":  # source column names carry a spelling typo ("lenght")
        df = df.rename(columns={"product_name_lenght": "product_name_length",
                                "product_description_lenght": "product_description_length"})
    if table == "order_reviews":  # keep free text out of the clean copy: not needed, saves space
        df = df.drop(columns=["review_comment_title", "review_comment_message"])
    nulls = {c: int(v) for c, v in df.isna().sum().items() if v}
    print(f"{table:22s} raw={n_raw:>7} exact_dupes={exact_dupes} key_dupes={key_dupes} "
          f"rows_out={len(df):>7} nulls={nulls}")
    duckdb.sql(f"COPY df TO '{CLEAN / (table + '.parquet')}' (FORMAT PARQUET)")
print("Clean tables written to", CLEAN)
