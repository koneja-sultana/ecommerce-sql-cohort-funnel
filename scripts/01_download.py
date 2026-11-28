"""Download the Olist Brazilian E-Commerce dataset into data/raw/. Idempotent.

Official source : https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce
Licence         : CC BY-NC-SA 4.0 (attribution, non-commercial, share-alike)
Order of tries  : 1) files already present -> nothing to do
                  2) Kaggle API, if credentials exist (~/.kaggle/kaggle.json or
                     KAGGLE_USERNAME/KAGGLE_KEY)
                  3) GitHub mirror https://github.com/spdrio/Brazilian-E-Commerce-Public-Dataset-by-Olist
                     (files/ folder), fetched from raw.githubusercontent.com
The geolocation file is not used by this project and is skipped.
"""
import os
import subprocess
import sys
import urllib.request
import zipfile
from pathlib import Path

RAW = Path(__file__).resolve().parents[1] / "data" / "raw"
FILES = [
    "olist_customers_dataset.csv",
    "olist_order_items_dataset.csv",
    "olist_order_payments_dataset.csv",
    "olist_order_reviews_dataset.csv",
    "olist_orders_dataset.csv",
    "olist_products_dataset.csv",
    "olist_sellers_dataset.csv",
    "product_category_name_translation.csv",
]
MIRROR = ("https://raw.githubusercontent.com/spdrio/"
          "Brazilian-E-Commerce-Public-Dataset-by-Olist/master/files/")


def missing():
    return [f for f in FILES if not (RAW / f).exists()]


def try_kaggle():
    has_creds = (Path.home() / ".kaggle" / "kaggle.json").exists() or (
        os.environ.get("KAGGLE_USERNAME") and os.environ.get("KAGGLE_KEY"))
    if not has_creds:
        return False
    try:
        subprocess.run(["kaggle", "datasets", "download", "-d", "olistbr/brazilian-ecommerce",
                        "-p", str(RAW), "--unzip"], check=True)
        return not missing()
    except Exception as e:  # kaggle CLI missing or auth failed
        print("Kaggle API failed:", e)
        return False


def from_mirror():
    for f in missing():
        print("fetching", f)
        urllib.request.urlretrieve(MIRROR + f, RAW / f)


if __name__ == "__main__":
    RAW.mkdir(parents=True, exist_ok=True)
    if not missing():
        print("All 8 raw files already in", RAW, "- nothing to download.")
        sys.exit(0)
    if not try_kaggle():
        from_mirror()
    left = missing()
    print("Done." if not left else f"Still missing: {left}")
    sys.exit(1 if left else 0)
