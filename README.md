# E-commerce Cohort, Retention and Funnel Analysis (Advanced SQL)

**Personal portfolio project using public data.**

Sixteen SQL files answer the questions an e-commerce analytics team asks every week: how fast is revenue growing, do customers come back, where do orders drop out, does late delivery hurt reviews, and who are the best customers, categories and sellers. SQL does the work. Python only loads the data into DuckDB, runs the files and draws the charts.

![Dashboard charts](images/monthly_revenue.png)

## Data

Brazilian E-Commerce Public Dataset by Olist, 100k orders from 2016 to 2018, 8 relational tables (geolocation not used).
Source: https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce. Licence: **CC BY-NC-SA 4.0** (attribution, non-commercial, share-alike). Please cite: Olist, *Brazilian E-Commerce Public Dataset by Olist*, Kaggle, 2018. The data keeps its own licence; the code is MIT.
`scripts/01_download.py` uses the Kaggle API when credentials exist, otherwise the GitHub mirror https://github.com/spdrio/Brazilian-E-Commerce-Public-Dataset-by-Olist. Raw files are 62 MB, so `data/raw/` is gitignored.

**Date filter used everywhere:** `order_purchase_timestamp >= '2017-01-01' AND order_purchase_timestamp < '2018-09-01'` (20 full months). The data has 329 orders in Sep-Dec 2016 and 20 in Sep-Oct 2018, so those months are not reliable. That leaves 99,092 orders. The filter lives in one place, the `v_orders` view in `sql/00_schema.sql`. Cohort queries find a customer's first order over all history so a 2016 buyer is not counted as new in 2017.

## Headline findings

- Revenue (price + freight) rose from BRL 0.14M in Jan 2017 to BRL 1.17M in Nov 2017 (Black Friday, +53% MoM), then held at BRL 1.0-1.16M a month. Total for the window: BRL 15.7M over 97,905 non-cancelled orders, AOV BRL 160.
- Customers rarely return. 3.0% of 94,697 customers placed a second order, and about 31% of those repeats came within one day (likely split baskets). Only 0.48% of a cohort buys again in month 1; no cohort cell exceeds 0.71%.
- The funnel is clean: 97.1% of orders reach delivery. The largest step loss is approval to carrier handover (1.6%, 1,595 orders).
- Late deliveries (6.8% of delivered orders) score 2.26 on average versus 4.28 for on-time or early ones. Orders 8+ days late average 1.69 and 70% of them get 1 star. Late rate peaked at 12.4% in Nov 2017 and 19.0% in Mar 2018.
- 22% of customers are lapsed big spenders and carry 40% of revenue. Repeat customers are only 3% of customers and 5.6% of revenue.
- 18 of 74 categories make up 81% of revenue. The top three are health_beauty (9.1%), watches_gifts (8.3%) and bed_bath_table (7.9%).

## Query guide

| File | Question | Techniques | Key result |
|---|---|---|---|
| `00_schema.sql` | What is the model and scope? | PK/FK, shared views | One scope view, filter in one place |
| `01_data_quality.sql` | Can we trust the tables? | UNION ALL scorecard, anti-joins, HAVING | No broken keys; 555 multi-review orders, 775 orders without items, 249 payment mismatches |
| `02_monthly_revenue.sql` | How fast is revenue growing? | DATE_TRUNC, LAG | BRL 0.14M to 1.17M in 10 months; Nov 2017 +53% MoM |
| `03_first_purchase_cohorts.sql` | How many new customers per month? | ROW_NUMBER, CTE chain | 752 in Jan 2017, 7,190 in Nov 2017 |
| `04_cohort_retention.sql` | Do cohorts come back? | CTEs, month index, FIRST_VALUE | 0.48% buy again in month 1 |
| `05_repeat_purchase.sql` | Repeat rate and wait time? | ROW_NUMBER, LAG, PERCENTILE_CONT | 3.0% repeat; median 28 days to 2nd order |
| `06_funnel_overall.sql` | Where do orders drop out? | Cumulative flags, LAG, FIRST_VALUE | 97.1% reach delivery |
| `07_funnel_by_month.sql` | Is the funnel improving? | Conditional aggregation, moving average | End-to-end 93.5% (Jan 2017) to 97.5% (Aug 2018) |
| `08_delivery_performance.sql` | Do we deliver on the estimate? | Date diff, PERCENTILE_CONT, LAG | 6.8% late; 19.0% in Mar 2018 |
| `09_delay_vs_review.sql` | What does lateness cost in reviews? | CASE buckets, window share | 4.32 early, 1.69 when 8+ days late |
| `10_rfm_segments.sql` | Which customers matter? | NTILE(5), CASE segments | Lapsed big spenders: 22% of customers, 40% of revenue |
| `11_category_pareto.sql` | How concentrated is revenue? | RANK, running SUM, Pareto class | 18 of 74 categories = 81% |
| `12_seller_ranking.sql` | Top sellers per state? | DENSE_RANK PARTITION BY | BA leader holds 77% of state revenue |
| `13_payment_mix.sql` | How do customers pay? | UNION ALL, PERCENTILE_CONT | Credit card 78.5% of value; median 68 BRL single vs 205 BRL for 7-10 instalments |
| `14_month_spine_recursive.sql` | Which states have empty months? | Recursive CTE, CROSS JOIN, COALESCE | RR has 4 empty months of 20 |
| `15_rolling_7day_orders.sql` | What is the underlying daily trend? | Recursive day spine, ROWS window | Peak 1,166 orders on 24 Nov 2017 |

Full outputs are in `outputs/*.csv`. Each SQL file starts with a header giving the question, the technique and how to read the result.

## Query notes

### Revenue choice (02)
Revenue is `SUM(price + freight_value)` from `order_items` on non-cancelled orders. Payments add instalment interest and vouchers and cannot be tied to a category or seller. The two agree closely (Nov 2017: 1,172,192 items vs 1,172,639 payments).
```sql
ROUND(100.0 * (m.revenue - LAG(m.revenue) OVER (ORDER BY m.order_month))
      / LAG(m.revenue) OVER (ORDER BY m.order_month), 1) AS mom_revenue_pct
```
| Month | Orders | Revenue (BRL) | AOV | MoM revenue |
|---|---|---|---|---|
| 2017-01 | 787 | 136,943 | 174 | |
| 2017-10 | 4,547 | 764,756 | 168 | +6.6% |
| 2017-11 | 7,421 | 1,172,192 | 158 | +53.3% |
| 2017-12 | 5,618 | 861,527 | 153 | -26.5% |
| 2018-08 | 6,421 | 996,974 | 155 | -4.1% |

![Revenue](images/monthly_revenue.png)

### Cohorts and retention (03, 04)
`customer_unique_id` identifies the person. `customer_id` changes with every order, so using it would make everyone look new. Month index uses `year*12+month` arithmetic, which is portable.
```sql
cohort_idx AS (EXTRACT(YEAR FROM first_ts) * 12 + EXTRACT(MONTH FROM first_ts)),
...
FIRST_VALUE(active_customers) OVER (PARTITION BY cohort_idx ORDER BY months_since_first) AS cohort_size
```
Across all cohorts, 0.48% buy again in month 1, 0.23% in month 6. Olist is mostly one-off purchases, so read the heatmap relatively: the Aug-Oct 2017 cohorts return most in month 1 (0.68-0.71%).

![Retention heatmap](images/cohort_retention.png)

### Repeat purchase (05)
| Cohort | Customers | Repeat rate | Median days to 2nd order |
|---|---|---|---|
| 2017-Q1 | 5,013 | 5.07% | 93.7 |
| 2017-Q4 | 17,021 | 3.18% | 32.0 |
| 2018-Q2 | 19,204 | 1.64% | 20.5 |
| All | 94,697 | 3.03% | 28.0 |

Later cohorts have had less time to return, so their rates fall by construction. Compare like with like (same months since first order) using query 04.

### Funnel (06, 07)
```sql
CASE WHEN o.order_approved_at IS NOT NULL
      AND o.order_delivered_carrier_date IS NOT NULL THEN 1 ELSE 0 END AS shipped
...
ROUND(100.0 * orders / LAG(orders) OVER (ORDER BY stage_no), 2) AS step_conversion_pct
```
| Stage | Orders | Step conversion | Of purchased |
|---|---|---|---|
| purchased | 99,092 | | 100% |
| approved | 98,957 | 99.86% | 99.86% |
| shipped (carrier) | 97,362 | 98.39% | 98.25% |
| delivered | 96,189 | 98.80% | 97.07% |
| reviewed | 96,189 | 100.00% | 97.07% |

The last step shows no drop because the dataset has a review row for every order, including cancelled ones. Treat "reviewed" as a data property, not customer behaviour. The monthly file shows the end-to-end rate improving from 93.5% to 97.5%; early 2017 had more orders with no carrier date.

![Funnel](images/funnel.png)

### Delivery and reviews (08, 09)
```sql
DATEDIFF('day', CAST(o.order_estimated_delivery_date AS DATE),
                CAST(o.order_delivered_customer_date AS DATE)) AS delay_days
```
| Delivery vs estimate | Orders | Avg score | 1-star |
|---|---|---|---|
| 15+ days early | 34,693 | 4.32 | 6.7% |
| On the estimated day | 1,291 | 4.01 | 9.1% |
| 1-3 days late | 1,869 | 3.28 | 25.4% |
| 4-7 days late | 1,802 | 2.09 | 59.1% |
| 8+ days late | 2,860 | 1.69 | 69.9% |

The estimates are cautious (the median order arrives 7 to 29 days before the estimate in every month), so lateness is rare but costly. Correlation, not proof of cause: late orders may also differ in product or region.

![Delay vs review](images/delay_vs_review.png)

### RFM (10)
NTILE(5) scores recency and monetary value. Frequency is scored by rule (1, 2, 3+ orders) because 97% of customers have one order and NTILE would split identical values at random.
```sql
NTILE(5) OVER (ORDER BY recency_days DESC, customer_unique_id) AS r_score
```
| Segment | Customers | % customers | % revenue |
|---|---|---|---|
| Repeat, recent | 1,225 | 1.3 | 2.5 |
| Repeat, lapsing | 1,649 | 1.7 | 3.1 |
| New big spenders | 14,602 | 15.4 | 28.2 |
| New, smaller basket | 22,053 | 23.3 | 10.3 |
| Lapsed big spenders | 20,994 | 22.2 | 40.1 |
| Lapsed, smaller basket | 34,180 | 36.1 | 15.8 |

### Category Pareto (11)
```sql
SUM(revenue) OVER (ORDER BY revenue DESC, category ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_revenue
```
| Rank | Category | Share | Cumulative |
|---|---|---|---|
| 1 | health_beauty | 9.13% | 9.13% |
| 2 | watches_gifts | 8.26% | 17.39% |
| 3 | bed_bath_table | 7.90% | 25.29% |
| 4 | sports_leisure | 7.30% | 32.59% |
| 5 | computers_accessories | 6.69% | 39.28% |

### Seller ranking (12)
```sql
DENSE_RANK() OVER (PARTITION BY seller_state ORDER BY revenue DESC) AS rank_in_state
```
The top seller in Bahia has 358 orders and 77% of the state's seller revenue. In Sao Paulo (1,807 sellers) the leader holds only 2.5%. In Rio Grande do Norte the leader has a 2.64 score and 28.6% late orders (small sample of 14 orders).

### Payments (13)
| Type | Share of payments | Share of value | Median value (BRL) |
|---|---|---|---|
| credit_card | 74.0% | 78.5% | 106.9 |
| boleto | 19.0% | 18.0% | 93.8 |
| voucher | 5.5% | 2.2% | 39.0 |
| debit_card | 1.5% | 1.4% | 89.3 |

Credit-card instalments: median payment is 67.9 BRL for a single payment, 127.3 for 4-6 instalments and 205.3 for 7-10. Bigger baskets are split over more instalments.

### Date spine (14) and rolling average (15)
```sql
WITH RECURSIVE month_spine (month_start) AS (
    SELECT CAST('2017-01-01' AS DATE)
    UNION ALL
    SELECT CAST(month_start + INTERVAL '1' MONTH AS DATE) FROM month_spine
    WHERE month_start < CAST('2018-08-01' AS DATE))
```
Without the spine Roraima looks like 2.7 orders a month. With zeros filled it is 2.1 (4 of 20 months empty). Amapa has 2 empty months and Amazonas 1. Query 15 uses a daily spine and `AVG(orders) OVER (ORDER BY d ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)`. The 7-day average peaks at 488.7 orders a day on 29 Nov 2017, just after the Black Friday single-day peak of 1,166.

## Portability

All SQL is written for Postgres, Snowflake and DuckDB. Items to adjust:
- `DATEDIFF('day', a, b)` (queries 08, 09, 10, 12): works in DuckDB and Snowflake. In Postgres use `CAST(b AS DATE) - CAST(a AS DATE)`.
- `INTERVAL '1' MONTH` / `'1' DAY` in the recursive spines (14, 15): Snowflake prefers `DATEADD('month', 1, m)`.
- `EXTRACT(EPOCH FROM ...)` (query 05): Postgres and DuckDB; Snowflake uses `DATEDIFF('second', ...)`.
- The named `WINDOW w AS (...)` clause (query 15) is also valid in Postgres but not in Snowflake; inline it there.
- DuckDB-specific: only the loader (`read_parquet`, in `scripts/03_run_sql.py`). Snowflake does not enforce PK/FK.

## How to run

```bash
pip install -r requirements.txt
python scripts/01_download.py      # skips if data/raw is present
python scripts/02_clean.py         # validation printout, writes data/clean/*.parquet
python scripts/03_run_sql.py       # runs sql/*.sql on DuckDB, writes outputs/*.csv
python scripts/04_charts.py        # images/*.png and dashboard/dashboard.html
jupyter nbconvert --execute --to notebook --inplace notebooks/analysis.ipynb
```

## Repo map

```
sql/          00_schema.sql ... 15_rolling_7day_orders.sql
scripts/      01_download, 02_clean, 03_run_sql, 04_charts, charts.py
outputs/      one CSV per query
dashboard/    dashboard.html (Plotly, self-contained, 4 charts + KPI cards)
notebooks/    analysis.ipynb (executed)
images/       chart PNGs
```

## Limitations

- Retention counts repeat orders only; there is no tenure or churn signal in the data.
- 3% repeat rate means cohort cells hold small counts (often 1-5 customers in 2017 early cohorts), so single cells are noisy.
- Delivery dates for Nov 2017 and Feb-Mar 2018 show real spikes in late deliveries; the data cannot say why.
- Review text was not analysed.
