# File: dashboard/pages/3_Cost_and_conditions.py
# What it does: payments per beneficiary by number of chronic conditions: average, where the
#   money goes, and how concentrated spending is. Gold tables only.
import plotly.express as px
import streamlit as st

import data
import ui

ui.setup("Cost and conditions")
samples, years, split = ui.filters()
ui.hero(
    "Cost by number of chronic conditions",
    "Payments per beneficiary-year (inpatient + outpatient + carrier) by how many of 11 conditions a person has.",
)
co = data.cost()
co = co[co.sample_id.isin(samples) & co.bene_year.between(*years)]
s1, s2 = st.columns([2, 1])
lo_c, hi_c = s1.slider("Chronic conditions to show", 0, 11, (0, 11))
by_year = s2.checkbox("Also split by year")
co = co[co.condition_count.between(lo_c, hi_c)]
if co.empty:
    st.warning("No data for this selection.")
    st.stop()

parts = [
    "beneficiaries", "inpatient_payment", "outpatient_payment",
    "carrier_payment", "total_payment",
]
gkeys = ui.keys(split, "condition_count") + (["bene_year"] if by_year else [])
g = co.groupby(gkeys, as_index=False)[parts].sum()
g["avg_total"] = g.total_payment / g.beneficiaries
grouped = split or by_year
if grouped:
    g["Group"] = ""
    if split:
        g["Group"] = "Sample " + g.sample_id.astype(str)
    if by_year:
        yr_txt = g.bene_year.astype(str)
        g["Group"] = yr_txt if not split else g.Group + " / " + yr_txt

k1, k2, k3, k4 = st.columns(4)
k1.metric("Beneficiary-years", f"{int(co.beneficiaries.sum()):,}")
k2.metric("Total payments", f"${co.total_payment.sum() / 1e6:,.0f} million")
k3.metric("Average per beneficiary-year", f"${co.total_payment.sum() / co.beneficiaries.sum():,.0f}")
k4.metric("Highest group average", f"${g.avg_total.max():,.0f}")

t1, t2, t3, t4 = st.tabs(["Average payment", "Where the money goes", "Concentration", "Data"])

with t1:
    if grouped:
        fig = px.bar(g, x="condition_count", y="avg_total", color="Group", barmode="group")
    else:
        fig = px.bar(
            g, x="condition_count", y="avg_total", color="avg_total",
            color_continuous_scale="Teal",
        )
        fig.update_coloraxes(showscale=False)
    fig.update_xaxes(dtick=1, title="Number of chronic conditions")
    fig.update_yaxes(title="Average payment per beneficiary-year", tickprefix="$", tickformat=",.0f")
    ui.show(ui.style(fig))

with t2:
    t = co.groupby("condition_count", as_index=False)[parts].sum()
    kinds = {
        "inpatient_payment": "Inpatient",
        "outpatient_payment": "Outpatient",
        "carrier_payment": "Carrier",
    }
    for col, name in kinds.items():
        t[name] = t[col] / t.beneficiaries
    m = t.melt(
        id_vars="condition_count", value_vars=list(kinds.values()),
        var_name="Claim type", value_name="Average payment",
    )
    fig = px.bar(
        m, x="condition_count", y="Average payment", color="Claim type", barmode="stack",
        color_discrete_map={"Inpatient": ui.ROSE, "Outpatient": ui.AMBER, "Carrier": ui.BLUE},
    )
    fig.update_xaxes(dtick=1, title="Number of chronic conditions")
    fig.update_yaxes(tickprefix="$", tickformat=",.0f")
    ui.show(ui.style(fig))

with t3:
    k = st.slider("People with at least this many conditions", 1, 11, 5)
    tt = co.groupby("condition_count")[["beneficiaries", "total_payment"]].sum()
    sel = tt[tt.index >= k]
    sp = sel.beneficiaries.sum() / tt.beneficiaries.sum()
    ss = sel.total_payment.sum() / tt.total_payment.sum()
    st.markdown(
        f"**{sp:.1%}** of beneficiary-years have {k} or more conditions, "
        f"and they account for **{ss:.1%}** of payments."
    )
    sh = tt.assign(**{
        "Share of beneficiaries": tt.beneficiaries / tt.beneficiaries.sum(),
        "Share of payments": tt.total_payment / tt.total_payment.sum(),
    }).reset_index()
    m = sh.melt(
        id_vars="condition_count",
        value_vars=["Share of beneficiaries", "Share of payments"],
        var_name="Measure", value_name="Share",
    )
    fig = px.bar(
        m, x="condition_count", y="Share", color="Measure", barmode="group",
        color_discrete_map={"Share of beneficiaries": ui.BLUE, "Share of payments": ui.ROSE},
    )
    fig.update_xaxes(dtick=1, title="Number of chronic conditions")
    fig.update_yaxes(tickformat=".0%")
    ui.show(ui.style(fig))

with t4:
    ui.table(g)
    ui.download(g, "cost_by_conditions.csv")
