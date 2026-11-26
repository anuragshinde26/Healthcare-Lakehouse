"""Shared helpers for the Glue jobs (Bronze, Silver, Gold).

Keep this file small: column cleaning and row-count logging used by every job.
Upload it with the job scripts and pass it with --extra-py-files.
"""
from pyspark.sql import DataFrame


def clean_columns(df: DataFrame) -> DataFrame:
    """Lowercase and trim every column name (naming contract: snake_case, lowercase)."""
    return df.toDF(*[c.strip().lower() for c in df.columns])


def log_count(label: str, df: DataFrame) -> int:
    """Print and return a row count. CloudWatch keeps the printed line as evidence for the proof checklist."""
    n = df.count()
    print(f"ROWCOUNT {label} {n}")
    return n
