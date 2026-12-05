# File: dashboard/pages/1_Readmissions.py
# What it does: 30-day readmission page: trend, what is counted, days between stays,
#   a sample-by-year heatmap and the KPI table. Reads Gold tables only.
import plotly.express as px
import streamlit as st

import data
import ui

ui.setup("Readmissions")
samples, years, split = ui.filters()
ui.hero(
    "30-day readmissions",
    "Share of inpatient stays that begin 0 to 30 days after the same person's previous discharge.",
)
mode = st.radio(
    "Which rate?",
    ["Headline: without same-day transfers", "Including same-day gaps"],
    horizontal=True,
)
st.caption("A gap of 0 days is probably a transfer, so the headline rate leaves it out.")
col = "readmissions_excl_same_day" if mode.startswith("Headline") else "readmissions"

rd = data.readmission()
rd = rd[rd.sample_id.isin(samples) & rd.admission_year.between(*years)]
if rd.empty:
    st.warning("No data for this selection.")
    st.stop()

tot = rd[["stays", "readmissions", "same_day_readmissions"]].sum()
sel = rd[col].sum()
k1, k2, k3, k4 = st.columns(4)
k1.metric("Stays", f"{int(tot['stays']):,}")
k2.metric("Readmissions", f"{int(sel):,}")
k3.metric("Readmission rate", f"{sel / tot['stays']:.1%}")
k4.metric("Same-day gaps", f"{int(tot['same_day_readmissions']):,}")

t1, t2, t3, t4, t5 = st.tabs(
    ["Trend", "What is counted", "Days between stays", "Heatmap", "Data"]
)

with t1:
    g = rd.groupby(ui.keys(split, "admission_year"), as_index=False)[["stays", col]].sum()
    g["rate"] = g[col] / g.stays
    g = ui.label(g)
    fig = px.line(
        g, x="admission_year", y="rate", markers=True,
        color="Sample" if split else None,
        color_discrete_map=ui.SAMPLE_COLORS, color_discrete_sequence=[ui.TEAL],
    )
    fig.update_traces(texttemplate="%{y:.1%}", textposition="top center", mode="lines+markers+text")
    fig.update_yaxes(tickformat=".0%", rangemode="tozero", title="Readmission rate")
    fig.update_xaxes(dtick=1, title="Admission year")
    ui.show(ui.style(fig))

with t2:
    names = {
        "readmissions_excl_same_day": "1 to 30 days after discharge",
        "same_day_readmissions": "Same day (0 days)",
    }
    m = rd.groupby(ui.keys(split, "admission_year"), as_index=False)[list(names)].sum()
    m = ui.label(m.rename(columns=names))
    ids = ["admission_year"] + (["Sample"] if split else [])
    m = m.melt(id_vars=ids, value_vars=list(names.values()), var_name="Type", value_name="Count")
    fig = px.bar(
        m, x="admission_year", y="Count", color="Type", barmode="stack",
        facet_col="Sample" if split else None,
        color_discrete_map={"1 to 30 days after discharge": ui.TEAL, "Same day (0 days)": ui.AMBER},
    )
    fig.update_xaxes(dtick=1, title="Admission year")
    ui.show(ui.style(fig))

with t3:
    gp = data.gaps()
    gp = gp[gp.sample_id.isin(samples) & gp.admission_year.between(*years)]
    limit = st.slider("Show gaps up to (days)", 30, 90, 60)
    h = gp[gp.gap_days <= limit].groupby("gap_days", as_index=False).stays.sum()
    if h.empty:
        st.info("No stays in this range.")
    else:
        h["Window"] = h.gap_days.apply(
            lambda d: "0 to 30 days (counted)" if d <= 30 else "After 30 days (not counted)"
        )
        fig = px.bar(
            h, x="gap_days", y="stays", color="Window",
            color_discrete_map={
                "0 to 30 days (counted)": ui.TEAL,
                "After 30 days (not counted)": "#94A3B8",
            },
        )
        fig.update_xaxes(title="Days since the same person's previous discharge")
        fig.update_yaxes(title="Stays")
        ui.show(ui.style(fig))
        peak = h.loc[h.stays.idxmax()]
        st.caption(f"Most common gap: day {int(peak.gap_days)} ({int(peak.stays):,} stays).")

with t4:
    hm = rd.groupby(["sample_id", "admission_year"], as_index=False)[["stays", col]].sum()
    hm["rate"] = hm[col] / hm.stays
    pv = hm.pivot(index="sample_id", columns="admission_year", values="rate")
    pv.index = ["Sample " + str(i) for i in pv.index]
    fig = px.imshow(
        pv, text_auto=".1%", color_continuous_scale="Teal", aspect="auto",
        labels=dict(x="Admission year", y="", color="Rate"),
    )
    fig.update_xaxes(type="category")
    ui.show(ui.style(fig, height=260))

with t5:
    ui.table(rd)
    ui.download(rd, "readmission_kpi.csv")
