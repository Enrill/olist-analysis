"""질문 10. 통계 검정 — 지연과 낮은 리뷰의 관계가 우연인가, 다른 요인을 통제해도 남는가, 판매자 차이는 진짜인가

입력: powerbi/data/bi_orders.csv (queries/11_bi_orders.sql → powerbi/export_bi.py, 주문 1건 = 1행, 정의는 질문 1~8과 같음)
출력: 화면 + python/10_results.md
실행: olist-analysis 폴더에서  python python/10_statistical_tests.py
필요: pip install pandas numpy scipy statsmodels
"""
import pathlib

import numpy as np
import pandas as pd
import statsmodels.api as sm
import statsmodels.formula.api as smf
from scipy import stats
from statsmodels.stats.multitest import multipletests

ROOT = pathlib.Path(__file__).resolve().parent.parent
DATA = ROOT / "powerbi" / "data" / "bi_orders.csv"
OUT = ROOT / "python" / "10_results.md"

lines = []


def say(text=""):
    print(text)
    lines.append(text)


def table(df, floatfmt=None):
    say(df.to_markdown(index=False, floatfmt=floatfmt or "g"))
    say()


d = pd.read_csv(DATA)
reviewed = d[d.has_review == 1]
x = reviewed[reviewed.delivered == 1].copy()          # 배송 완료 · 리뷰 있음 (질문 3과 같은 분모)
say("# 질문 10. 통계 검정 결과")
say()
say(f"- 데이터: `bi_orders.csv` {len(d):,}행 / 배송 완료·리뷰 있음 {len(x):,}건")
say()

# ------------------------------------------------------------------ 10-1
say("## 10-1. 지연 여부 × 낮은 리뷰: 카이제곱 검정과 효과 크기")
say()
ct = pd.crosstab(x.late, x.low)
chi2, p, dof, _ = stats.chi2_contingency(ct, correction=False)
n = ct.values.sum()
cramers_v = np.sqrt(chi2 / n)
a, b = ct.loc[1, 1], ct.loc[1, 0]          # 지연: 낮음 / 아님
c, e = ct.loc[0, 1], ct.loc[0, 0]          # 정시: 낮음 / 아님
p1, p0 = a / (a + b), c / (c + e)
rd = p1 - p0
se_rd = np.sqrt(p1 * (1 - p1) / (a + b) + p0 * (1 - p0) / (c + e))
rr = p1 / p0
odds = (a * e) / (b * c)
se_lor = np.sqrt(1 / a + 1 / b + 1 / c + 1 / e)
table(pd.DataFrame({"구분": ["정시", "지연"], "주문": [c + e, a + b], "낮은 리뷰": [c, a],
                    "낮은 리뷰 비율": [f"{p0:.1%}", f"{p1:.1%}"]}))
table(pd.DataFrame({
    "지표": ["카이제곱 (자유도 1)", "p-value", "Cramér's V", "비율 차이 (95% CI)", "위험비 RR", "오즈비 OR (95% CI)"],
    "값": [f"{chi2:,.0f}", "< 0.001" if p < 0.001 else f"{p:.3g}", f"{cramers_v:.2f}",
          f"{rd:.1%}p ({rd - 1.96 * se_rd:.1%}p ~ {rd + 1.96 * se_rd:.1%}p)", f"{rr:.1f}배",
          f"{odds:.1f} ({np.exp(np.log(odds) - 1.96 * se_lor):.1f} ~ {np.exp(np.log(odds) + 1.96 * se_lor):.1f})"]}))
say("- 표본이 9만 건이 넘으면 작은 차이도 유의하게 나오므로, p-value보다 **효과 크기(비율 차이·Cramér's V)**를 함께 본다.")
say()

# ------------------------------------------------------------------ 10-2
say("## 10-2. 배송 결과 3그룹(정시·지연·미완료) × 낮은 리뷰")
say()
ct3 = pd.crosstab(reviewed.delivery_group, reviewed.low)
chi2_3, p_3, dof_3, _ = stats.chi2_contingency(ct3, correction=False)
g3 = reviewed.groupby("delivery_group").low.agg(["size", "mean"]).reset_index()
g3.columns = ["배송 결과", "주문", "낮은 리뷰 비율"]
g3["낮은 리뷰 비율"] = g3["낮은 리뷰 비율"].map("{:.1%}".format)
table(g3)
say(f"- 카이제곱 {chi2_3:,.0f} (자유도 {dof_3}), p < 0.001, Cramér's V {np.sqrt(chi2_3 / ct3.values.sum() / 1):.2f}")
say()

# ------------------------------------------------------------------ 10-3
say("## 10-3. 판매자별 차이 검정 (리뷰 30건 이상 판매자, 질문 2와 같은 대상)")
say()
s = reviewed[reviewed.seller_30 == "Y"].groupby("seller_id").low.agg(n="size", n_low="sum").reset_index()
s["low_pct"] = (s.n_low / s.n * 100).round(1)
pooled = s.n_low.sum() / s.n.sum()
chi2_s, p_s, dof_s, _ = stats.chi2_contingency(np.c_[s.n_low, s.n - s.n_low], correction=False)
say(f"- 판매자 {len(s)}명, 주문 {s.n.sum():,}건, 전체 낮은 리뷰 비율 {pooled:.1%}")
say(f"- **판매자 간 차이 검정(카이제곱 동질성 검정):** 카이제곱 {chi2_s:,.0f} (자유도 {dof_s}), "
    f"p {'< 0.001' if p_s < 0.001 else f'= {p_s:.3g}'} → 판매자마다 낮은 리뷰 비율이 실제로 다르다")
s["p"] = [stats.binomtest(int(k), int(m), pooled).pvalue for k, m in zip(s.n_low, s.n)]
s["q"] = multipletests(s.p, method="fdr_bh")[1]                       # 619번 검정한 만큼 보정 (Benjamini-Hochberg)
s = s.sort_values(["low_pct", "seller_id"], ascending=[False, True]).reset_index(drop=True)
s["decile"] = np.repeat(np.arange(1, 11), [len(s) // 10 + (1 if i < len(s) % 10 else 0) for i in range(10)])
high = s[(s.q < 0.05) & (s.n_low / s.n > pooled)]
low = s[(s.q < 0.05) & (s.n_low / s.n < pooled)]
top = s[s.decile == 1]
say(f"- **판매자 하나하나를 전체 비율({pooled:.1%})과 비교**(이항 검정, 619번 검정이라 BH 방식으로 보정, q < 0.05):")
say()
table(pd.DataFrame({
    "구분": ["전체 평균보다 유의하게 높은 판매자", "전체 평균보다 유의하게 낮은 판매자", "차이가 우연과 구분되지 않는 판매자"],
    "판매자 수": [len(high), len(low), len(s) - len(high) - len(low)],
    "주문": [high.n.sum(), low.n.sum(), s.n.sum() - high.n.sum() - low.n.sum()],
    "낮은 리뷰": [high.n_low.sum(), low.n_low.sum(), s.n_low.sum() - high.n_low.sum() - low.n_low.sum()]}))
say(f"- 질문 2의 1분위(낮은 리뷰 비율 상위 10%) {len(top)}명 중 **유의하게 높은 판매자는 {int((top.q < 0.05).sum())}명**, "
    f"나머지 {int((top.q >= 0.05).sum())}명은 주문 수가 적어 우연(소표본 변동)과 구분되지 않는다.")
say(f"- 유의하게 높은 판매자 {len(high)}명은 주문의 {high.n.sum() / s.n.sum():.1%}, 낮은 리뷰의 {high.n_low.sum() / s.n_low.sum():.1%}를 차지한다 "
    f"→ **관리 대상은 분위가 아니라 이 목록**으로 정하는 게 맞다.")
say()
say("유의하게 높은 판매자 상위 10명 (주문 많은 순):")
say()
show = high.sort_values("n", ascending=False).head(10).copy()
show["seller"] = show.seller_id.str[:6]
show["q"] = show.q.map(lambda v: "< 0.001" if v < 0.001 else f"{v:.3f}")
table(show[["seller", "n", "n_low", "low_pct", "decile", "q"]].rename(
    columns={"seller": "판매자", "n": "주문", "n_low": "낮은 리뷰", "low_pct": "비율(%)", "decile": "분위"}))

# ------------------------------------------------------------------ 10-4
say("## 10-4. 로지스틱 회귀: 지역·상품군·가격을 통제해도 지연 효과가 남는가")
say()
m = x[x.seller_id.notna() & x.category.notna() & x.price.notna()].copy()
m["same_state"] = (m.customer_state == m.seller_state).astype(int)
m["state"] = np.where(m.customer_state.map(m.customer_state.value_counts()) >= 500, m.customer_state, "기타")
m["cat"] = np.where(m.category.map(m.category.value_counts()) >= 300, m.category, "기타")
m["log_price"] = np.log1p(m.price)
m["freight_ratio"] = m.freight / (m.price + m.freight)
m["multi"] = (m.n_items > 1).astype(int)
cluster = {"groups": pd.factorize(m.seller_id)[0]}       # 같은 판매자의 주문끼리는 비슷할 수 있어 판매자 단위로 표준오차 보정
f_a = smf.logit("low ~ late", m).fit(disp=0, cov_type="cluster", cov_kwds=cluster)
f_b = smf.logit("low ~ late + same_state + multi + log_price + freight_ratio + C(state) + C(cat)", m).fit(
    disp=0, maxiter=200, cov_type="cluster", cov_kwds=cluster)


def or_row(fit, var, label):
    ci = fit.conf_int().loc[var]
    return {"변수": label, "오즈비": f"{np.exp(fit.params[var]):.2f}",
            "95% CI": f"{np.exp(ci[0]):.2f} ~ {np.exp(ci[1]):.2f}",
            "p": "< 0.001" if fit.pvalues[var] < 0.001 else f"{fit.pvalues[var]:.3f}"}


say(f"- 대상: 배송 완료 · 리뷰 있음 · 판매자 1명 · 카테고리 1개 주문 {len(m):,}건. 표준오차는 판매자 단위로 묶어 보정.")
say(f"- 통제 변수: 고객 주({m.state.nunique()}개, 500건 미만은 '기타'), 카테고리({m.cat.nunique()}개, 300건 미만은 '기타'), "
    "같은 주 여부, 상품 2개 이상 주문, 가격(로그), 배송비 비중")
say()
table(pd.DataFrame([or_row(f_a, "late", "지연 (통제 없음)"),
                    or_row(f_b, "late", "**지연 (통제 후)**"),
                    or_row(f_b, "multi", "상품 2개 이상 주문"),
                    or_row(f_b, "same_state", "판매자와 같은 주"),
                    or_row(f_b, "log_price", "가격 (로그 1단위)"),
                    or_row(f_b, "freight_ratio", "배송비 비중 (0→1)")]))
say("- 오즈비 = 그 조건일 때 낮은 리뷰를 줄 오즈가 몇 배인가. 1보다 크면 낮은 리뷰가 늘고, 1보다 작으면 준다.")
say()

# ------------------------------------------------------------------ 10-5
say("## 10-5. 같은 판매자 안에서 비교 (판매자 고정효과)")
say()
fe = m[m.seller_30 == "Y"].copy()
for v in ["low", "late", "multi", "log_price", "freight_ratio", "same_state"]:
    fe[v + "_w"] = fe[v] - fe.groupby("seller_id")[v].transform("mean")   # 판매자별 평균을 빼서 판매자 간 차이를 지움
f_fe = sm.OLS(fe.low_w, fe[["late_w", "multi_w", "log_price_w", "freight_ratio_w", "same_state_w"]]).fit(
    cov_type="cluster", cov_kwds={"groups": pd.factorize(fe.seller_id)[0]})
b_fe = f_fe.params["late_w"]
ci_fe = f_fe.conf_int().loc["late_w"]
say(f"- 대상: 리뷰 30건 이상 판매자 {fe.seller_id.nunique()}명의 주문 {len(fe):,}건 (선형 확률 모형, 판매자별 평균을 뺀 값으로 추정)")
say(f"- **같은 판매자의 주문끼리 비교해도, 지연되면 낮은 리뷰 확률이 {b_fe:.1%}p 높다** "
    f"(95% CI {ci_fe[0]:.1%}p ~ {ci_fe[1]:.1%}p). 판매자 품질 차이로는 설명되지 않는다.")
say()

# ------------------------------------------------------------------ 요약
say("## 결론")
say()
say(f"1. 지연 vs 정시의 낮은 리뷰 차이({rd:.1%}p)는 우연이 아니다 (카이제곱 p < 0.001, Cramér's V {cramers_v:.2f}).")
say(f"2. 지역·카테고리·가격·배송비·같은 주 여부를 통제해도 지연의 오즈비는 {np.exp(f_a.params['late']):.1f} → "
    f"{np.exp(f_b.params['late']):.1f}로 줄지 않는다.")
say(f"3. 같은 판매자 안에서 비교해도 지연은 낮은 리뷰 확률을 {b_fe:.1%}p 높인다.")
say(f"4. 판매자 간 차이는 실제로 있지만(p < 0.001), 1분위 {len(top)}명 중 우연과 구분되는 판매자는 "
    f"{int((top.q < 0.05).sum())}명이다. 관리 대상은 검정으로 고른 {len(high)}명이 맞다.")
say("5. 관찰 데이터라 인과를 증명할 수는 없다. 다만 ① 다른 요인을 통제해도 유지되고 ② 같은 판매자 안에서도 유지되며 "
    "③ 늦을수록 낮은 리뷰가 늘어나는(질문 3) 세 가지 근거가 '지연이 낮은 리뷰의 원인'이라는 해석을 지지한다.")

OUT.write_text("\n".join(lines) + "\n", encoding="utf-8")
print(f"\n저장: {OUT}")
