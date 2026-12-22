"""從台股 SQLite 資料庫匯出 Power BI 用的三個 CSV。

用法：python export_for_powerbi.py data.db
"""
import sqlite3
import sys
from pathlib import Path

import numpy as np
import pandas as pd

db = Path(sys.argv[1] if len(sys.argv) > 1 else "data.db")
if not db.exists():
    sys.exit(f"找不到資料庫：{db}")
out = db.parent
con = sqlite3.connect(db)

# 0050 每日資料
px = pd.read_sql(
    'SELECT date, "還原收盤價" AS close FROM price WHERE stock_id = ? ORDER BY date',
    con, params=("0050",), parse_dates=["date"],
)
if px.empty:
    sys.exit("price 表裡找不到 0050")
px["daily_return"] = px["close"].pct_change()
px["vol_20d"] = px["daily_return"].rolling(20).std() * np.sqrt(252)  # 年化
px["drawdown"] = px["close"] / px["close"].cummax() - 1              # 與歷史最高點比較
px.to_csv(out / "0050_daily.csv", index=False, encoding="utf-8-sig")

# 每月營收（date 是公布日，營收單位是千元）
rev = pd.read_sql(
    """
    SELECT stock_id, date,
           "去年同月增減(%)" AS revenue_yoy,
           "去年當月營收"    AS revenue_last_year
    FROM monthly_revenue
    """,
    con, parse_dates=["date"],
)
rev.to_csv(out / "revenue_yoy.csv", index=False, encoding="utf-8-sig")

# 股票名稱與產業
names = pd.read_sql(
    'SELECT stock_id, "股票名稱" AS name, "產業別" AS industry FROM stockList', con
)
names.to_csv(out / "stock_list.csv", index=False, encoding="utf-8-sig")

con.close()
print(f"完成：0050 {len(px)} 天、營收 {len(rev)} 筆、股票 {len(names)} 檔")
