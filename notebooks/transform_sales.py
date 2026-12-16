# Databricks notebook source
acct = "stdatapipedev7k2q"   # CHANGE ME: run `terraform output lake_name`
raw  = f"abfss://bronze@{acct}.dfs.core.windows.net/sales/"
gold = f"abfss://gold@{acct}.dfs.core.windows.net/sales/daily_revenue"

df = (spark.read.option("header", True)
      .option("inferSchema", True).csv(raw))

(df.dropDuplicates(["order_id"])
   .groupBy("order_date")
   .sum("amount")
   .write.format("delta").mode("overwrite").save(gold))
