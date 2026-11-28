"""Plotly figure builders shared by 04_charts.py (dashboard + PNGs) and the notebook.
All inputs are the CSVs in outputs/ produced by 03_run_sql.py.
Palette (Okabe-Ito, colour-blind safe): blue #0072B2, vermillion #D55E00, grey #6b7280."""
from pathlib import Path
import pandas as pd
import plotly.graph_objects as go

OUT = Path(__file__).resolve().parents[1] / "outputs"
BLUE, ORANGE, GREY, INK = "#0072B2", "#D55E00", "#9ca3af", "#1f2937"
LAYOUT = dict(template="simple_white", font=dict(family="Arial, sans-serif", size=13, color=INK),
              margin=dict(l=60, r=30, t=70, b=55), title_x=0.0)


def load(name):
    return pd.read_csv(OUT / f"{name}.csv")


def fig_revenue():
    d = load("02_monthly_revenue")
    peak = d.loc[d.revenue.idxmax()]
    nov = d[d.order_month == "2017-11-01"].iloc[0]
    f = go.Figure(go.Scatter(x=d.order_month, y=d.revenue / 1e6, mode="lines+markers",
                             line=dict(color=BLUE, width=2.5), marker=dict(size=7),
                             hovertemplate="%{x|%b %Y}<br>BRL %{y:.2f}M<extra></extra>"))
    f.add_annotation(x=nov.order_month, y=nov.revenue / 1e6, text="Nov 2017: BRL 1.17M<br>(Black Friday, +53% MoM)",
                     showarrow=True, arrowhead=0, ax=-90, ay=-10, font=dict(size=12))
    f.update_layout(**LAYOUT, title="Revenue rose from BRL 0.14M (Jan 2017) to 1.17M (Nov 2017), then held near 1.0-1.15M",
                    yaxis_title="Revenue, BRL million (items + freight)", xaxis_title=None)
    f.update_yaxes(rangemode="tozero", gridcolor="#e5e7eb")
    return f


def fig_funnel():
    d = load("06_funnel_overall")
    labels = [f"{s}  ({p:.1f}%)" for s, p in zip(d.stage, d.pct_of_purchased)]
    f = go.Figure(go.Funnel(y=labels, x=d.orders, textinfo="text",
                            text=[f"{o:,.0f}" + ("" if pd.isna(c) else f"  |  {c:.1f}% of previous step") for o, c in zip(d.orders, d.step_conversion_pct)],
                            textfont=dict(color="white", size=13), marker=dict(color=[BLUE] * 5),
                            connector=dict(line=dict(color=GREY)),
                            hovertemplate="%{y}<br>%{x:,} orders<extra></extra>"))
    f.update_layout(**{**LAYOUT, "margin": dict(l=170, r=30, t=90, b=30)},
                    title="97% of orders reach delivery;<br>the largest step loss is approval to carrier handover (1.6%)")
    return f


def fig_retention():
    d = load("04_cohort_retention")
    d["cohort"] = pd.to_datetime(dict(year=d.cohort_year, month=d.cohort_month_num, day=1)).dt.strftime("%Y-%m")
    d = d[d.months_since_first > 0]
    p = d.pivot(index="cohort", columns="months_since_first", values="retention_pct").sort_index()
    f = go.Figure(go.Heatmap(z=p.values, x=[f"M+{c}" for c in p.columns], y=p.index,
                             colorscale=[[0, "#eaf3fb"], [1, "#08306b"]], zmin=0, zmax=1.2,
                             text=[[("" if pd.isna(v) else f"{v:.2f}") for v in r] for r in p.values],
                             texttemplate="%{text}", textfont=dict(size=9),
                             hovertemplate="Cohort %{y}<br>%{x}: %{z:.2f}% bought again<extra></extra>",
                             colorbar=dict(title="% of cohort", ticksuffix="%"), xgap=1, ygap=1))
    f.update_layout(**LAYOUT, title="Fewer than 1% of a cohort order again in any later month",
                    xaxis_title="Months since first purchase", yaxis_title="First-purchase month",
                    height=620)
    f.update_yaxes(autorange="reversed", type="category", dtick=1)
    return f


def fig_delay_review():
    d = load("09_delay_vs_review")
    late = d.delay_bucket.str.contains("late")
    f = go.Figure(go.Bar(x=d.delay_bucket.str[3:], y=d.avg_review_score,
                         marker_color=[ORANGE if l else BLUE for l in late], width=0.65,
                         text=d.avg_review_score.map("{:.2f}".format), textposition="outside",
                         customdata=d[["reviewed_orders", "pct_1_star"]],
                         hovertemplate="%{x}<br>avg score %{y:.2f}<br>%{customdata[0]:,} orders<br>"
                                       "%{customdata[1]}% gave 1 star<extra></extra>"))
    f.update_layout(**LAYOUT, title="Review score drops from 4.3 to 1.7 once a delivery is late",
                    yaxis_title="Average review score (1-5)", xaxis_title="Delivery vs estimated date (blue = on time or early, orange = late)")
    f.update_yaxes(range=[0, 5], gridcolor="#e5e7eb")
    return f


def kpis():
    r, m = load("02_monthly_revenue"), load("08_delivery_performance")
    rep = load("05_repeat_purchase").query("cohort_quarter == 'ALL'").iloc[0]
    rv = load("09_delay_vs_review")
    late_n = (m.delivered_orders * m.late_pct / 100).sum() / m.delivered_orders.sum() * 100
    return {"Revenue (Jan 2017 - Aug 2018)": f"BRL {r.revenue.sum()/1e6:.1f}M",
            "Orders": f"{r.orders.sum():,}",
            "Average order value": f"BRL {r.revenue.sum()/r.orders.sum():.0f}",
            "Repeat-purchase rate": f"{rep.repeat_rate_pct:.1f}%",
            "Delivered late": f"{late_n:.1f}%",
            "Score if 8+ days late": f"{rv.avg_review_score.iloc[-1]:.2f}"}
