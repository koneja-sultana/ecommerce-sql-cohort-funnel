"""Build images/*.png and dashboard/dashboard.html from outputs/*.csv."""
from pathlib import Path
import plotly.io as pio
import charts as C


def add_mobile(html):
    """Insert the shared mobile CSS/JS (scripts/mobile_snippet.html) before the closing </body>."""
    snip = (Path(__file__).resolve().parent / "mobile_snippet.html").read_text(encoding="utf-8")
    i = html.rfind("</body>")
    return html[:i] + snip + html[i:]

ROOT = Path(__file__).resolve().parents[1]
figs = {"monthly_revenue": C.fig_revenue(), "funnel": C.fig_funnel(),
        "cohort_retention": C.fig_retention(), "delay_vs_review": C.fig_delay_review()}
(ROOT / "images").mkdir(exist_ok=True)
for name, f in figs.items():
    f.write_image(ROOT / "images" / f"{name}.png", width=1100, height=f.layout.height or 520, scale=2)

k = C.kpis()
cards = "".join(f'<div class="card"><div class="v">{v}</div><div class="l">{l}</div></div>' for l, v in k.items())
parts = [pio.to_html(f, full_html=False, include_plotlyjs=(True if i == 0 else False), config={"displaylogo": False, "responsive": True, "scrollZoom": False})
         for i, f in enumerate(figs.values())]
html = f"""<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Olist cohort, retention and funnel dashboard</title>
<style>body{{font-family:Arial,sans-serif;background:#f9fafb;color:#1f2937;margin:0;padding:24px;max-width:1200px;margin:auto}}
h1{{font-size:22px;margin:0 0 4px}}p.s{{margin:0 0 16px;color:#4b5563;font-size:14px}}
.kpis{{display:grid;grid-template-columns:repeat(6,1fr);gap:12px;margin-bottom:20px}}
.card{{background:#fff;border:1px solid #e5e7eb;border-radius:8px;padding:14px}}.v{{font-size:22px;font-weight:700;color:#0072B2}}
.l{{font-size:12px;color:#4b5563;margin-top:4px}}.grid{{display:grid;grid-template-columns:1fr 1fr;gap:16px}}
.panel{{background:#fff;border:1px solid #e5e7eb;border-radius:8px;padding:8px}}.wide{{grid-column:span 2}}
footer{{font-size:12px;color:#6b7280;margin-top:16px}}@media(max-width:900px){{.kpis{{grid-template-columns:repeat(2,1fr)}}.grid{{grid-template-columns:1fr}}.wide{{grid-column:span 1}}}}</style></head><body>
<h1>Olist e-commerce: revenue, cohorts, funnel and delivery</h1>
<p class="s">Personal portfolio project using public data. Orders placed 2017-01-01 to 2018-08-31. Every number comes from the SQL in sql/.</p>
<div class="kpis">{cards}</div>
<div class="grid"><div class="panel wide">{parts[0]}</div><div class="panel">{parts[1]}</div><div class="panel">{parts[3]}</div>
<div class="panel wide">{parts[2]}</div></div>
<footer>Data: Brazilian E-Commerce Public Dataset by Olist (Kaggle), CC BY-NC-SA 4.0.</footer></body></html>"""
(ROOT / "dashboard").mkdir(exist_ok=True)
(ROOT / "dashboard" / "dashboard.html").write_text(add_mobile(html), encoding="utf-8")
print("wrote images and dashboard;", k)
