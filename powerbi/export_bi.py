"""Power BI용 주문 단위 테이블(bi_orders)을 CSV로 내보낸다.

약 10만 행이라 Workbench 결과 창에서 내보내는 것보다 빠르고, 타입·빈 값이 그대로 유지된다.
먼저 queries/11_bi_orders.sql 을 실행해 bi_orders 테이블을 만든 뒤 실행:
    python powerbi/export_bi.py
비밀번호는 환경변수 MYSQL_PWD가 없으면 물어본다. 결과: powerbi/data/bi_orders.csv (git 제외)
"""
import getpass
import os
import pathlib

import pandas as pd
import pymysql

OUT = pathlib.Path(__file__).parent / "data" / "bi_orders.csv"

password = os.environ.get("MYSQL_PWD") or getpass.getpass("MySQL root 비밀번호: ")
if not password.isascii():  # 입력창이 한글 모드면 영문 비밀번호가 한글로 들어간다
    raise SystemExit("비밀번호에 한글이 들어갔습니다. [한/영] 키로 영문 모드로 바꾼 뒤 다시 실행하세요.")
con = pymysql.connect(host="127.0.0.1", port=3306, user="root", password=password,
                      database="olist", charset="utf8mb4")
try:
    df = pd.read_sql("SELECT * FROM bi_orders", con)
finally:
    con.close()

OUT.parent.mkdir(parents=True, exist_ok=True)
df.to_csv(OUT, index=False, encoding="utf-8-sig")   # 엑셀·Power BI에서 한글이 깨지지 않게 BOM 포함
print(f"{len(df):,}행 저장 → {OUT}")
print(df["delivery_group"].value_counts().to_string())
