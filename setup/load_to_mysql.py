"""Olist CSV 8개를 로컬 MySQL의 olist 데이터베이스에 넣는다 (데이터 적재 준비용, Claude 작성).

사용법 (olist-analysis 폴더에서, CSV는 data/ 에 둔다):
    python setup/load_to_mysql.py
root 비밀번호를 물어보면 입력한다(화면에 표시되지 않음). 환경변수 MYSQL_PWD가 있으면 그 값을 쓴다.
실행할 때마다 테이블을 지우고 처음부터 다시 넣는다.
"""
import getpass
import os
import pathlib
import time

import pandas as pd
import pymysql

ROOT = pathlib.Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
if not DATA.exists():  # 로컬 작업 환경: 기존 프로젝트의 CSV를 같이 쓴다
    DATA = ROOT.parent / "olist-repurchase-analysis" / "data"
FILES = {  # 테이블 이름: CSV 파일
    "orders": "olist_orders_dataset.csv",
    "customers": "olist_customers_dataset.csv",
    "order_items": "olist_order_items_dataset.csv",
    "order_payments": "olist_order_payments_dataset.csv",
    "order_reviews": "olist_order_reviews_dataset.csv",
    "products": "olist_products_dataset.csv",
    "sellers": "olist_sellers_dataset.csv",
    "category_translation": "product_category_name_translation.csv",
}
BATCH = 5000

password = os.environ.get("MYSQL_PWD") or getpass.getpass("MySQL root 비밀번호: ")
if not password.isascii():  # 입력창이 한글 모드면 영문 비밀번호가 한글로 들어간다
    raise SystemExit("비밀번호에 한글이 들어갔습니다. [한/영] 키로 영문 모드로 바꾼 뒤 다시 실행하세요.")
con = pymysql.connect(host="127.0.0.1", port=3306, user="root", password=password, charset="utf8mb4")
cur = con.cursor()
cur.execute("CREATE DATABASE IF NOT EXISTS olist CHARACTER SET utf8mb4")
# Workbench 등으로 olist를 먼저 만들었으면 utf8(3바이트)일 수 있다 → 리뷰의 이모지가 안 들어가므로 바꿔 둔다
cur.execute("ALTER DATABASE olist CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci")
cur.execute("USE olist")

schema = (ROOT / "setup" / "00_schema.sql").read_text(encoding="utf-8")
for stmt in schema.split(";"):
    body = "\n".join(l for l in stmt.splitlines() if not l.strip().startswith("--")).strip()
    if body:
        cur.execute(body)
print("테이블 생성 완료")

for table, fname in FILES.items():
    t0 = time.time()
    # 모든 값을 글자로 읽고(우편번호 앞자리 0 보존), 빈 칸만 NULL로 바꾼다
    df = pd.read_csv(DATA / fname, dtype=str, keep_default_na=False, na_values=[""])
    df = df.astype(object).where(df.notna(), None)
    cols = ", ".join(df.columns)
    marks = ", ".join(["%s"] * len(df.columns))
    sql = f"INSERT INTO {table} ({cols}) VALUES ({marks})"
    rows = df.values.tolist()
    for i in range(0, len(rows), BATCH):
        cur.executemany(sql, rows[i:i + BATCH])
    con.commit()
    cur.execute(f"SELECT COUNT(*) FROM {table}")
    n_db = cur.fetchone()[0]
    status = "OK" if n_db == len(df) else "!! 개수 불일치"
    print(f"{table:<22} CSV {len(df):>7,}행 → DB {n_db:>7,}행  {status}  ({time.time() - t0:.1f}초)")

con.close()
print("완료")
