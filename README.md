# Superstore Smart Discounting

**When do discounts make money, and when do they lose it?**

Analysis of 9,993 Superstore order lines (2014–2017) using **BigQuery SQL** and **Tableau Public**.

**Live dashboard:** [Superstore Smart Discounting on Tableau Public](https://public.tableau.com/app/profile/shifana.thasni/viz/superstoreSmartDiscountingdashboard/Dashboard1)

---

## Business problem

Superstore gives discounts on many orders, but profit margin is only **12.5%**. The business needs to know when discounts help sales and when they eat profit.

## Questions

1. Which months are the **sweet spot** (discounts work)?
2. Which months are the **danger zone** (discounts hurt)?
3. Which category should **not** be discounted?
4. Which category **benefits most** from discounts?
5. Is Q4 driven by **discounts or demand**?
6. What is the **highest safe discount** before profit turns negative?
7. Which **region** responds best to discounts?

---

## Key numbers

| Total sales | Total profit | Profit margin | Avg discount | Loss from discounts above 20% |
|---|---|---|---|---|
| $2,296,919 | $286,409 | 12.5% | 15.6% | **−$135,364** |

---

## Findings

**1. 20% is the limit.** Discounts up to 20% keep a positive margin (+11.8% at 20%). At 30% the margin turns negative (−10.1%). Above 20%, **92% of items are sold at a loss**, compared with 14% at 11–20%.

**2. The pattern holds every month and every quarter.** In all 12 months, "up to 20%" is profitable and "above 20%" loses money.

**3. Sweet spot months: May and June.** They have higher-than-average discounts and good margins. October also looks strong, but mostly because of one year (2016).

**4. Danger zone months: April, July and November.** Discounts are high but margins are below average. April has the lowest margin (8.4%) in every year checked.

**5. Furniture is the riskiest category.** Its margin is only 5.1% with small discounts, and 55.5% of its discounted lines lose money. At sub-category level, **Tables should not be discounted at all**. They lose money even at discounts up to 20%.

**6. Office Supplies benefits most.** It keeps a 16.5% margin with discounts up to 20%, the best of the three categories.

**7. Q4 is driven by demand, not discounts.** Q4 has **49.5% more orders** than an average quarter, but its average discount is almost the same (+0.02 points). Q4 was the busiest quarter in all four years.

**8. Five sub-categories cause 86% of the deep-discount losses.** Binders, Tables, Machines, Bookcases and Appliances. Binders alone lost $38,510.

**9. East responds best to discounts. Central over-discounts.** Central gives 27.7% of its lines more than 20% off, the most of any region. West earns the most profit while giving only 3.7% of its lines more than 20% off.

---

## Recommendations

1. **Cap discounts at 20%.** Anything higher loses money in 9 out of 10 cases.
2. **Stop discounting Tables.** Review Binders, Machines and Bookcases before giving them any discount above 20%.
3. **Do not use discounts to boost Q4.** Demand is already high, so keep discounts small.
4. **Watch April, July and November.** Reduce discounts in these months.
5. **Use West as the model for Central.** Fewer deep discounts, more profit.

---

## Method

1. **Data check:** no missing values and discounts between 0% and 80%. Found and removed **1 duplicate line**, leaving 9,993 lines.
2. **Fair comparison:** used **profit margin** (profit ÷ sales), not total profit, so busy months do not look better just because they are bigger.
3. **Discount groups:** split lines into 0%, 1–20% and above 20%, plus 7 finer ranges for the threshold.
4. **Rules set before looking at results:** for example, a "sweet spot" month means above-average discount *and* above-average margin.
5. **Year check:** confirmed that month and quarter patterns repeat across 2014–2017, so one unusual year does not drive them.

**SQL used:** CTEs, window functions (`RANK`, `AVG() OVER`, `ROW_NUMBER`), `SAFE_DIVIDE`, conditional aggregation (`SUM(IF())`, `COUNTIF`).

---

## Files

| File | What it contains |
|---|---|
| `02_analysis_queries.sql` | All queries (A–G), one section per question |
| `query_results.txt` | Output of every query |
| `tableau_data/` | CSV exports used in the Tableau dashboard |

---

## Limitations

- **Sample dataset:** Superstore is a practice dataset, so the results may not match a real store.
- **Correlation, not cause:** deep discounts are often given on products that already sell poorly. Some of the loss may come from the product, not the discount itself.
- **Profit only:** the analysis does not measure whether discounts bring in new customers or repeat buyers.
- **Small groups:** some ranges have few lines (for example, 1–10% has only 94), so treat those margins with care.

---

*Author: Shifana Thasni K*
