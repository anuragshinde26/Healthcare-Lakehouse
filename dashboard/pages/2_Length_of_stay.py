# File: dashboard/pages/2_Length_of_stay.py
# What it does: length of stay by year and a diagnosis group explorer. Gold tables only.
import plotly.express as px
import streamlit as st

import data
import ui

ui.setup("Length of stay")
samples, years, split = ui.filters()
ui.hero(
    "Length of stay",
    "Days from admission to discharge for each inpatient claim. A same-day stay counts as 0 days.",
)
lo = data.length_of_stay()
lo = lo[lo.sample_id.isin(samples) & lo.admission_year.between(*years)].copy()
if lo.empty:
    st.warning("No data for this selection.")
    st.stop()
lo["dx_group"] = lo["dx_group"].fillna("(missing)")
lo["w"] = (lo.avg_los_days * lo.stays_with_los).fillna(0)
n = lo.stays_with_los.sum()

k1, k2, k3, k4 = st.columns(4)
k1.metric("Claims with a stay length", f"{int(n):,}")
k2.metric("Average stay", f"{lo.w.sum() / n:.2f} days")
k3.metric("Longest stay", f"{int(lo.max_los_days.max())} days")
k4.metric("Diagnosis groups", f"{lo.dx_group.nunique():,}")

t1, t2, t3 = st.tabs(["By year", "Diagnosis groups", "Data"])

with t1:
    cols = ["w", "stays_with_los"]
    y = lo.groupby(ui.keys(split, "admission_year"), as_index=False)[cols].sum()
    y["avg"] = y.w / y.stays_with_los
    y = ui.label(y)
    fig = px.bar(
        y, x="admission_year", y="avg", text_auto=".2f", barmode="group",
        color="Sample" if split else None,
        color_discrete_map=ui.SAMPLE_COLORS, color_discrete_sequence=[ui.BLUE],
    )
    fig.update_xaxes(dtick=1, title="Admission year")
    fig.update_yaxes(title="Average days", rangemode="tozero")
    ui.show(ui.style(fig))

with t2:
    c1, c2, c3 = st.columns(3)
    top = c1.slider("Show top", 5, 30, 15)
    min_stays = c2.slider("Minimum stays per group", 1, 500, 50)
    order = c3.radio("Rank by", ["Longest average stay", "Most stays"], horizontal=True)
    q = st.text_input("Find a diagnosis group (ICD-9 code starts with ...)")
    d = lo.groupby("dx_group", as_index=False).agg(
        stays=("stays", "sum"), with_los=("stays_with_los", "sum"),
        w=("w", "sum"), longest=("max_los_days", "max"),
    )
    d["avg"] = d.w / d.with_los
    d = d.dropna(subset=["avg"])
    d = d[d.stays >= min_stays]
    if q.strip():
        d = d[d.dx_group.str.upper().str.startswith(q.strip().upper())]
    d = d.sort_values("avg" if order.startswith("Longest") else "stays", ascending=False)
    d = d.head(top)
    if d.empty:
        st.info("No diagnosis groups match. Lower the minimum stays or clear the search.")
    else:
        fig = px.bar(
            d.sort_values("avg"), x="avg", y="dx_group", orientation="h",
            color="stays", color_continuous_scale="Teal",
            hover_data={"stays": ":,", "longest": True},
            labels={"avg": "Average days", "dx_group": "ICD-9 group", "stays": "Stays"},
        )
        fig.update_yaxes(type="category", title="ICD-9 group (first 3 characters)")
        ui.show(ui.style(fig, height=max(320, 28 * len(d) + 120)))
        fig2 = px.scatter(
            d, x="stays", y="avg", size="stays", color="avg", hover_name="dx_group",
            log_x=True, size_max=40, color_continuous_scale="Teal",
            labels={"stays": "Stays (log scale)", "avg": "Average days"},
        )
        fig2.update_coloraxes(showscale=False)
        ui.show(ui.style(fig2))
    st.caption("ICD-9 descriptions are not in the data, so groups are shown as codes.")

with t3:
    ui.table(lo.drop(columns=["w"]))
    ui.download(lo.drop(columns=["w"]), "length_of_stay_kpi.csv")
