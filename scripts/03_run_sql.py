"""Build an in-memory DuckDB from data/clean/*.parquet, run every sql/*.sql
and save each result to outputs/<file>.csv. Prints the head of each result."""
from pathlib import Path
import sys
import duckdb
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
CLEAN, SQL, OUT = ROOT / "data" / "clean", ROOT / "sql", ROOT / "outputs"
OUT.mkdir(exist_ok=True)
pd.set_option("display.width", 200, "display.max_columns", 30)

con = duckdb.connect()  # in memory; PK/FK constraints are enforced on load
con.execute((SQL / "00_schema.sql").read_text())
# load order respects foreign keys
for t in ["customers", "sellers", "category_translation", "products", "orders",
          "order_items", "order_payments", "order_reviews"]:
    cols = [r[0] for r in con.execute(f"DESCRIBE {t}").fetchall()]
    con.execute(f"INSERT INTO {t} SELECT {', '.join(cols)} FROM read_parquet('{CLEAN / (t + '.parquet')}')")
    print(f"loaded {t:22s}", con.execute(f"SELECT COUNT(*) FROM {t}").fetchone()[0])

failed = 0
for f in sorted(SQL.glob("*.sql")):
    if f.name.startswith("00_"):
        continue
    try:
        df = con.execute(f.read_text()).fetchdf()
        df.to_csv(OUT / f"{f.stem}.csv", index=False)
        print(f"\n=== {f.name}: {len(df)} rows")
        print(df.head(8).to_string(index=False))
    except Exception as e:
        failed += 1
        print(f"\n=== {f.name}: FAILED {e}")
sys.exit(1 if failed else 0)
