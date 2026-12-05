# File: dashboard/pages/4_Population.py
# What it does: who is in the data: chronic condition prevalence and age of the synthetic
#   beneficiaries (from gold_dim_beneficiary). Gold tables only.
import pandas as pd
import plotly.express as px
import streamlit as st

import data
import ui

ui.setup("Population")
samples, years, split = ui.filters(show_split=False)
ui.hero(
    "Who is in the data",
    "Chronic conditions and age of the synthetic beneficiaries (gold_dim_beneficiary).",
)
pv = data.prevalence()
pv = pv[pv.sample_id.isin(samples) & pv.bene_year.between(*years)]
ag = data.ages()
ag = ag[ag.sample_id.isin(samples) & ag.bene_year.between(*years)].copy()
if pv.empty or ag.empty:
    st.warning("No data for this selection.")
    st.stop()

by = pv.groupby("bene_year")[["beneficiaries"] + data.COND].sum()
latest = by.iloc[-1]
share = {c: latest[c] / latest["beneficiaries"] for c in data.COND}
top = max(share, key=share.get)
ag["w"] = ag.avg_conditions * ag.beneficiaries
avg_cond = ag.w.sum() / ag.beneficiaries.sum()

k1, k2, k3 = st.columns(3)
k1.metric("Beneficiary-years", f"{int(by.beneficiaries.sum()):,}")
k2.metric("Most common condition", data.COND_NAMES[top], f"{share[top]:.1%} of people", delta_color="off")
k3.metric("Average conditions per person", f"{avg_cond:.2f}")

t1, t2, t3 = st.tabs(["Conditions", "Age", "Data"])

with t1:
    years_list = [int(i) for i in by.index]
    yr = st.selectbox("Year", years_list, index=len(years_list) - 1)
    row = by.loc[yr]
    prev = pd.DataFrame({
        "Condition": [data.COND_NAMES[c] for c in data.COND],
        "Share": [row[c] / row["beneficiaries"] for c in data.COND],
    }).sort_values("Share")
    fig = px.bar(
        prev, x="Share", y="Condition", orientation="h", color="Share",
        color_continuous_scale="Teal", text_auto=".1%",
    )
    fig.update_xaxes(tickformat=".0%", title="Share of beneficiaries")
    fig.update_coloraxes(showscale=False)
    ui.show(ui.style(fig, height=430))

    names = [data.COND_NAMES[c] for c in data.COND]
    default = list(prev.sort_values("Share", ascending=False).Condition.head(3))
    pick = st.multiselect("Compare over time", names, default=default)
    if pick and len(years_list) > 1:
        inv = {v: k for k, v in data.COND_NAMES.items()}
        cols = [inv[p] for p in pick]
        tr = by[cols].div(by["beneficiaries"], axis=0).reset_index()
        tr = tr.melt(id_vars="bene_year", var_name="key", value_name="Share")
        tr["Condition"] = tr["key"].map(data.COND_NAMES)
        fig2 = px.line(tr, x="bene_year", y="Share", color="Condition", markers=True)
        fig2.update_xaxes(dtick=1, title="Year")
        fig2.update_yaxes(tickformat=".0%", rangemode="tozero")
        ui.show(ui.style(fig2))

with t2:
    a = ag.groupby("age_band", as_index=False)[["beneficiaries", "w"]].sum()
    a["avg"] = a.w / a.beneficiaries
    a["Age"] = a.age_band.astype(str) + "-" + (a.age_band + 9).astype(str)
    order = {"Age": list(a.Age)}
    left, right = st.columns(2)
    with left:
        fig = px.bar(
            a, x="Age", y="beneficiaries", category_orders=order,
            color_discrete_sequence=[ui.BLUE], title="Beneficiaries by age band",
        )
        fig.update_yaxes(title="Beneficiary-years")
        ui.show(ui.style(fig))
    with right:
        fig = px.line(
            a, x="Age", y="avg", markers=True, category_orders=order,
            color_discrete_sequence=[ui.ROSE], title="Average chronic conditions by age band",
        )
        fig.update_yaxes(title="Conditions per person", rangemode="tozero")
        ui.show(ui.style(fig))

with t3:
    out = by.reset_index()
    ui.table(out)
    ui.download(out, "condition_counts.csv")
