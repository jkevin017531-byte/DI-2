"""schema.sql → marts.sql → analysis.sql 을 차례로 실행하고 결과를 출력합니다.

사용법:  pip install duckdb pandas  →  python run_all.py
"""
from pathlib import Path
import duckdb

HERE = Path(__file__).parent
con = duckdb.connect()
for name in ["schema.sql", "marts.sql", "analysis.sql"]:
    sql = (HERE / name).read_text(encoding="utf-8")
    statements = con.extract_statements(sql)
    print(f"\n########## {name} — 문장 {len(statements)}개")
    for st in statements:
        result = con.execute(st.query)
        if name == "analysis.sql":
            print(result.df().to_string(index=False), "\n")
print("완료: 테이블 5개 · 마트 3개 · 분석 쿼리 실행")
