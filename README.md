# AIRF Simulation Code

## Actuarial Design of a Continental Insurer Resolution Facility for Africa (AIRF)
### A Compound Poisson Excess-of-Loss Model

**Author:** Jeniffer Nasike Atetwe  
**Manuscript:** EUAJ-D-26-00062-R2 | *European Actuarial Journal*  
**Contact:** jeniffernasike@gmail.com

[![AIRF Simulation](https://github.com/Jeniffer0/AIRF-simulation/actions/workflows/simulate.yml/badge.svg)](https://github.com/Jeniffer0/AIRF-simulation/actions/workflows/simulate.yml)

---

## Repository structure

```
AIRF-simulation/
├── AIRF_simulation_VERIFIED.R       ← Main simulation script (R)
├── AIRF_supplementary_checks.py     ← Supplementary checks (Python)
├── README.md                        ← This file
├── data/
│   ├── IRA_Kenya_Annual_Statistics_2023.xlsx   ← Source data
│   ├── IRA_Kenya_Annual_Statistics_2024.xlsx   ← Source data
│   └── IRA_Kenya_Annual_Statistics_2025.xlsx   ← Source data (2025 update)
└── .github/
    └── workflows/
        └── simulate.yml             ← GitHub Actions (auto-runs on every commit)
```

---

## Data source

**Insurance Regulatory Authority Kenya (IRA Kenya)**  
Annual Insurance Industry Statistics 2023 & 2024  
https://www.ira.go.ke/index.php/publications/statistics

Key appendices:

| Appendix | Content | Year |
|----------|---------|------|
| Appendix 1 | Insurance revenue by company (IFRS 17; used as a GEP proxy) | 2024 |
| Appendix 6 I–IV | Balance sheets — Insurance Contract Liabilities | 2024 |
| Appendix 45 & 46 | Motor death claim counts and amounts | 2023 |
| Appendix 51 & 52 | Motor death claim counts and amounts | 2024 |

---

## Verified calibration inputs (all match paper exactly)

| Parameter | Real data value | Paper citation |
|-----------|----------------|----------------|
| Total insurance revenue (used as GEP proxy), 2024 | KSh 201,422 million ✓ | Section 3.2 |
| Total insurance revenue (GEP proxy), 2025 | KSh 221,252 million ✓ (Python) | Section 3.2 |
| ICL companies with ICL > 0 | 33 ✓ | Section 3.3 |
| Mean ICL | KSh 4,865 million ✓ | Section 3.3 |
| Empirical CV of ICL | 0.780 ✓ | Section 3.3 |
| Min ICL (Corporate Insurance) | KSh 397.6 million ✓ | Section 3.3 |
| Max ICL (GA Insurance) | KSh 15,417 million ✓ | Section 3.3 |
| Total ICL | KSh 160,552 million ✓ | Section 3.3 |
| 2025: ICL companies / mean / CV / total | 35 / KSh 5,327 million / 0.795 / KSh 186,447 million ✓ (Python) | Section 3.3 |
| Mean motor death claim 2024 | KSh 793,084 ✓ | Table 3 |
| Motor death claims settled 2024 | 3,598 ✓ | Table 3 |
| 75th percentile (company means) 2024 | KSh 1,372,424 ✓ | Table 3 |
| Mean motor death claim 2023 | KSh 697,557 ✓ | Table 3 |
| Motor death claims settled 2023 | 2,675 ✓ | Table 3 |
| Mean motor death claim 2025 | KSh 856,629 ✓ (R and Python) | Table 3 |
| Motor death claims settled 2025 | 2,714 (2,714.37 reported) ✓ | Table 3 |
| 75th percentile (company means) 2025 | KSh 1,253,228 (22 companies) ✓ (Python) | Table 3 |

---

## Key simulation results (occurrence excess-of-loss model, R2, lambda = 0.35)

| Quantity | Value | Paper |
|----------|-------|-------|
| Baseline frequency | lambda = 0.35 (7 events in 20 years) | Section 4.3 |
| E[Y(i)] per stylised member per year | KSh 432.3m (USD 3.33m) | Section 4.8 |
| E[Y_pool] (8 members) | USD 26.59m/year | Section 5 (baseline results) |
| VaR(99.5%), 500,000 iterations | USD 115.5m | Section 5 (baseline results) |
| VaR(99.75%), 500,000 iterations | USD 126.8m | Section 5 (baseline results) |
| Loaded premium rate | 0.752% of GEP | Section 4.8 |
| Annual premium per stylised member | USD 3,757,535 | Section 4.8 |
| Kenya-scale premium, 2025 revenue (KSh 221,252m) | about USD 12.79m (R: USD 12,790,166) | Section 4.8 |
| Kenya-scale premium, 2024 revenue (KSh 201,422m), for comparison | USD 11,643,832 | Section 4.8 (noted as 2024 value) |

Table A3 (frequency, severity and common-shock stress) uses 10 million simulated years and is printed by the same script. The earlier six-event register (lambda = 0.30) is run as a sensitivity.

The tail output also prints rows marked "diagnostic, not in Table A3" (lambda = 0.110 and 0.653, which are the exact 95% limits of the superseded six-event register, and lambda = 0.15 and 0.225 from thinning). They are retained for transparency and are not used in the manuscript. The current seven-event 95% limits, 0.141 and 0.721, are the ones reported in Table A3.

## What is and is not verified

- The GitHub Actions workflow runs `AIRF_simulation_VERIFIED.R` (R 4.3, seed 2026) and then `AIRF_supplementary_checks.py` on every commit and uploads both outputs. The script prints its calibration checks; it does not stop the workflow if a check fails.
- The R script uses the extracted ICL summary values as fixed inputs. `AIRF_supplementary_checks.py` reads the 2024 IRA workbook directly and reproduces the 33 ICL observations, the goodness-of-fit diagnostics of Section 2.3 (Shapiro-Wilk, Anderson-Darling, bootstrap Kolmogorov-Smirnov, AIC), the severity-CV sensitivity, and the frequency sensitivities (lambda = 0.25, 0.30 and 0.4706).
- Table 4 of the paper (deterministic stress calculation) is reproduced by AIRF_supplementary_checks.py; the R script does not produce it.
- The Python script reads the 2024 and 2025 workbooks (both in data/) and prints the 2025 insurance revenue, ICL statistics and diagnostics, motor death claim statistics, and the Kenya-scale deductible and premium (Sections 3.2, 3.3, 4.6, 5.1, 6.1).
- The March 2026 stress uses the general-insurer count only (7 + 2 = 9 events over 21.25 years, lambda = 0.4235); the life insurer KUSCCO is outside the general-insurance scope and is shown only as a footnoted upper variant (0.4706).
- The Python script also holds the seven-event register (Table 1), prints it, and reproduces the frequency estimate (0.35), its exact 95% interval (0.141 to 0.721) and the dispersion test.

---

## How to run

### Option 1 — Run locally (R required)
```r
# No packages needed — base R only
# (readxl optional, for Section 0 data verification from Excel)
source("AIRF_simulation_VERIFIED.R")
```

### Option 2 — GitHub Actions (runs automatically)
Every time you push a commit, GitHub runs the simulation automatically.  
Check the **Actions** tab to see the results.

---

## Citation

```
Atetwe, J.N. (2026). Actuarial Design of a Continental Insurer Resolution
Facility for Africa (AIRF): A Compound Poisson Excess-of-Loss Model.
European Actuarial Journal. Manuscript EUAJ-D-26-00062-R2.
```
