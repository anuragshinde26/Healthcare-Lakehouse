"""Bronze job: raw CSV -> Parquet, everything kept as text.

Reads  s3://<bucket>/raw/<table>/sample=<n>/
Writes s3://<bucket>/bronze/<table>/sample_id=<n>/  (Parquet)
Adds   source_file, load_ts, batch_id, sample_id.
Nothing is typed, fixed or filtered here: Bronze is an exact copy of the source in a faster format.

Job arguments: --BUCKET --TABLE --SAMPLE --BATCH_ID
"""
import sys
from awsglue.utils import getResolvedOptions
from pyspark.sql import SparkSession, functions as F

args = getResolvedOptions(sys.argv, ["BUCKET", "TABLE", "SAMPLE", "BATCH_ID"])
spark = SparkSession.builder.getOrCreate()
# Re-running a sample replaces only that sample's partition
spark.conf.set("spark.sql.sources.partitionOverwriteMode", "dynamic")

src = f"s3://{args['BUCKET']}/raw/{args['TABLE']}/sample={args['SAMPLE']}/"
dst = f"s3://{args['BUCKET']}/bronze/{args['TABLE']}/"

df = (spark.read.option("header", "true")
      .option("inferSchema", "false")      # everything stays text
      .csv(src))

# lowercase, trimmed column names (naming contract)
df = df.toDF(*[c.strip().lower() for c in df.columns])

df = (df.withColumn("source_file", F.input_file_name())
        .withColumn("load_ts", F.current_timestamp())
        .withColumn("batch_id", F.lit(args["BATCH_ID"]))
        .withColumn("sample_id", F.lit(int(args["SAMPLE"]))))

print("SOURCE_ROWS", args["TABLE"], args["SAMPLE"], df.count())

(df.write.mode("overwrite")
   .partitionBy("sample_id")
   .parquet(dst))
print("DONE", dst)
