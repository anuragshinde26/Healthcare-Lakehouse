# File: dashboard/ui.py
# What it does: look and feel shared by all pages: page setup, colours, CSS, the sidebar
#   filters and small helpers for charts, tables and downloads.
import streamlit as st

TEAL, BLUE, AMBER, ROSE = "#0F766E", "#2563EB", "#F59E0B", "#E11D48"
SAMPLE_COLORS = {"Sample 1": TEAL, "Sample 2": BLUE, "Sample 3": AMBER}

CSS = """
<style>
.block-container {padding-top: 1.4rem;}
[data-testid="stMetric"] {
  background: #FFFFFF; border: 1px solid #E2E8F0; border-left: 6px solid #0F766E;
  border-radius: 12px; padding: 14px 16px; box-shadow: 0 1px 4px rgba(15,23,42,.08);
}
[data-testid="stMetricLabel"] {color: #475569;}
[data-testid="stMetricValue"] {font-size: 1.7rem; color: #0F172A;}
.hero {
  background: linear-gradient(120deg, #0F766E 0%, #2563EB 100%);
  color: #FFFFFF; padding: 22px 28px; border-radius: 16px; margin-bottom: 18px;
}
.hero h1 {margin: 0; padding: 0; font-size: 2rem; color: #FFFFFF;}
.hero p {margin: 6px 0 0 0; font-size: 1.02rem; opacity: .95;}
.note {
  background: #FEF3C7; border-left: 5px solid #F59E0B; color: #78350F;
  padding: 10px 14px; border-radius: 8px; margin: 10px 0 16px 0;
}
.flow {display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin: 6px 0 14px 0;}
.chip {
  background: #F1F5F9; border: 1px solid #CBD5E1; color: #0F172A;
  padding: 6px 14px; border-radius: 999px; font-weight: 600;
}
.chip.hot {background: #0F766E; border-color: #0F766E; color: #FFFFFF;}
.arrow {color: #64748B; font-weight: 700;}
</style>
"""


def setup(title):
    st.set_page_config(page_title=title + " - Healthcare Lakehouse", layout="wide")
    st.markdown(CSS, unsafe_allow_html=True)


def hero(title, subtitle):
    html = '<div class="hero"><h1>' + title + "</h1><p>" + subtitle + "</p></div>"
    st.markdown(html, unsafe_allow_html=True)


def note(text):
    st.markdown('<div class="note">' + text + "</div>", unsafe_allow_html=True)


def pipeline_strip():
    steps = ["Raw CSV", "Bronze", "Silver", "Gold", "Athena", "Dashboard"]
    parts = []
    for s in steps:
        hot = " hot" if s in ("Gold", "Dashboard") else ""
        parts.append('<span class="chip' + hot + '">' + s + "</span>")
    arrow = '<span class="arrow">&rarr;</span>'
    st.markdown('<div class="flow">' + arrow.join(parts) + "</div>", unsafe_allow_html=True)


def filters(show_years=True, show_split=True):
    years, split = (2008, 2010), False
    toggle = getattr(st, "toggle", st.checkbox)
    with st.sidebar:
        st.markdown("## Filters")
        samples = st.multiselect(
            "Samples", [1, 2, 3], default=[1, 2, 3],
            format_func=lambda s: "Sample " + str(s), key="f_samples",
        )
        if show_years:
            years = st.slider("Years", 2008, 2010, (2008, 2010), key="f_years")
        if show_split:
            split = toggle("Show samples separately", value=False, key="f_split")
        if st.button("Refresh data from Athena"):
            st.cache_data.clear()
            st.rerun()
        st.caption("Source: CMS DE-SynPUF (synthetic). Gold tables via Athena.")
    if not samples:
        st.warning("Select at least one sample in the sidebar.")
        st.stop()
    return samples, years, split


def keys(split, *cols):
    return (["sample_id"] if split else []) + list(cols)


def label(df):
    out = df.copy()
    if "sample_id" in out.columns:
        out["Sample"] = "Sample " + out["sample_id"].astype(str)
    return out


def style(fig, height=380):
    fig.update_layout(
        template="plotly_white", height=height,
        margin=dict(l=10, r=10, t=50, b=10),
        legend=dict(orientation="h", y=-0.2),
        font=dict(family="Segoe UI, Arial", size=13),
    )
    return fig


def show(fig):
    try:
        st.plotly_chart(fig, width="stretch")
    except Exception:
        st.plotly_chart(fig, use_container_width=True)


def table(df):
    try:
        st.dataframe(df, width="stretch", hide_index=True)
    except Exception:
        st.dataframe(df, use_container_width=True, hide_index=True)


def download(df, name):
    st.download_button(
        "Download CSV", df.to_csv(index=False).encode("utf-8"),
        file_name=name, mime="text/csv",
    )


def usd(x):
    return "\\$" + format(x, ",.0f")
