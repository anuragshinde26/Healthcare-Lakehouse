# File: dashboard/app.py
# What it does: Overview page (start page): headline KPIs, two key charts, auto-written
#   findings and the pipeline. Reads Gold tables only. Other pages are in dashboard/pages/.
import plotly.express as px
import streamlit as st

import data
import ui

ui.setup("Overview")
samples, years, split = ui.filters()
ui.hero(
    "Healthcare Data Lakehouse",
    "Synthetic Medicare claims turned into trusted KPIs: raw files, Bronze, Silver, Gold, Athena.",
)
ui.note("The data is synthetic (CMS DE-SynPUF). The KPIs show the method, not clinical findings.")

rd = data.readmission()
rd = rd[rd.sample_id.isin(samples) & rd.admission_year.between(*years)]
lo = data.length_of_stay()
lo = lo[lo.sample_id.isin(samples) & lo.admission_year.between(*years)].copy()
co = data.cost()
co = co[co.sample_id.isin(samples) & co.bene_year.between(*years)]
if rd.empty or lo.empty or co.empty:
    st.warning("No data for this selection.")
    st.stop()

stays = int(rd.stays.sum())
readm = int(rd.readmissions_excl_same_day.sum())
cols = ["stays", "readmissions_excl_same_day"]
yr = rd.groupby("admission_year")[cols].sum()
yr["rate"] = yr.readmissions_excl_same_day / yr.stays
delta = None
if len(yr) > 1:
    delta = f"{(yr.rate.iloc[-1] - yr.rate.iloc[0]) * 100:+.1f} pts"
n_los = lo.stays_with_los.sum()
avg_los = (lo.avg_los_days * lo.stays_with_los).fillna(0).sum() / n_los
avg_cost = co.total_payment.sum() / co.beneficiaries.sum()

k1, k2, k3, k4, k5 = st.columns(5)
k1.metric("Inpatient stays", f"{stays:,}")
k2.metric("Readmissions (30 days)", f"{readm:,}")
k3.metric(
    "Readmission rate", f"{readm / stays:.1%}", delta, delta_color="off",
    help="Without same-day transfers. Change from the first to the last selected year.",
)
k4.metric("Average stay", f"{avg_los:.1f} days")
k5.metric("Payment per person-year", f"${avg_cost:,.0f}")

left, right = st.columns(2)
with left:
    g = rd.groupby(ui.keys(split, "admission_year"), as_index=False)[cols].sum()
    g["rate"] = g.readmissions_excl_same_day / g.stays
    g = ui.label(g)
    fig = px.line(
        g, x="admission_year", y="rate", markers=True,
        color="Sample" if split else None,
        color_discrete_map=ui.SAMPLE_COLORS, color_discrete_sequence=[ui.TEAL],
        title="30-day readmission rate by year",
    )
    fig.update_yaxes(tickformat=".0%", rangemode="tozero", title="Rate")
    fig.update_xaxes(dtick=1, title="Admission year")
    ui.show(ui.style(fig))
with right:
    parts = ["beneficiaries", "total_payment"]
    cc = co.groupby(ui.keys(split, "condition_count"), as_index=False)[parts].sum()
    cc["avg"] = cc.total_payment / cc.beneficiaries
    cc = ui.label(cc)
    title = "Average payment by number of chronic conditions"
    if split:
        fig2 = px.bar(
            cc, x="condition_count", y="avg", color="Sample", barmode="group",
            color_discrete_map=ui.SAMPLE_COLORS, title=title,
        )
    else:
        fig2 = px.bar(
            cc, x="condition_count", y="avg", color="avg",
            color_continuous_scale="Teal", title=title,
        )
        fig2.update_coloraxes(showscale=False)
    fig2.update_yaxes(tickprefix="$", tickformat=",.0f", title="Per person-year")
    fig2.update_xaxes(dtick=1, title="Chronic conditions")
    ui.show(ui.style(fig2))

tot = co.groupby("condition_count")[parts].sum()
lowc, highc = tot.index.min(), tot.index.max()
avg_low = tot.loc[lowc, "total_payment"] / tot.loc[lowc, "beneficiaries"]
avg_high = tot.loc[highc, "total_payment"] / tot.loc[highc, "beneficiaries"]
many = tot[tot.index >= 5]
people = many.beneficiaries.sum() / tot.beneficiaries.sum()
spend = many.total_payment.sum() / tot.total_payment.sum()
st.subheader("Key findings for this selection")
st.markdown(
    f"- Average payment per person-year rises from **{ui.usd(avg_low)}** with {lowc} "
    f"chronic conditions to **{ui.usd(avg_high)}** with {highc}.\n"
    f"- People with 5 or more chronic conditions are **{people:.1%}** of beneficiary-years "
    f"but account for **{spend:.1%}** of payments.\n"
    f"- The 30-day readmission rate (without same-day transfers) is **{readm / stays:.1%}** "
    f"over the selected years."
)
st.subheader("How the data flows")
ui.pipeline_strip()
st.caption("Use the pages in the left menu to explore each KPI.")
