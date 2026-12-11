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
├── AIRF_simulation_VERIFIED.R   ← Main simulation script
├── README.md                    ← This file
├── data/
│   ├── IRA_Kenya_Annual_Statistics_2023.xlsx   ← Source data
│   └── IRA_Kenya_Annual_Statistics_2024.xlsx   ← Source data
└── .github/
    └── workflows/
        └── simulate.yml         ← GitHub Actions (auto-runs on every commit)
```

---

## Data source

**Insurance Regulatory Authority Kenya (IRA Kenya)**  
Annual Insurance Industry Statistics 2023 & 2024  
https://www.ira.go.ke/index.php/publications/statistics

Key appendices:

| Appendix | Content | Year |
|----------|---------|------|
| Appendix 1 | Insurance Revenue (GEP) by company | 2024 |
| Appendix 6 I–IV | Balance sheets — Insurance Contract Liabilities | 2024 |
| Appendix 45 & 46 | Motor death claim counts and amounts | 2023 |
| Appendix 51 & 52 | Motor death claim counts and amounts | 2024 |

---

## Verified calibration inputs (all match paper exactly)

| Parameter | Real data value | Paper citation |
|-----------|----------------|----------------|
| Total GEP (insurers, 2024) | KSh 201,422 million ✓ | Section 4.5 |
| ICL companies with ICL > 0 | 33 ✓ | Section 3.3 |
| Mean ICL | KSh 4,865 million ✓ | Section 3.3 |
| Empirical CV of ICL | 0.780 ✓ | Section 3.3 |
| Min ICL (Corporate Insurance) | KSh 397.6 million ✓ | Section 3.3 |
| Max ICL (GA Insurance) | KSh 15,417 million ✓ | Section 3.3 |
| Total ICL | KSh 160,552 million ✓ | Section 3.3 |
| Mean motor death claim 2024 | KSh 793,084 ✓ | Table 4 |
| Motor death claims settled 2024 | 3,598 ✓ | Table 4 |
| 75th percentile (company means) 2024 | KSh 1,372,424 ✓ | Table 4 |
| Mean motor death claim 2023 | KSh 697,557 ✓ | Table 4 |
| Motor death claims settled 2023 | 2,675 ✓ | Table 4 |

---

## Key simulation results (occurrence excess-of-loss model, R2)

| Quantity | Value | Paper |
|----------|-------|-------|
| E[Y(i)] per stylised member per year | KSh 370.9m (USD 2.85m) | Section 5 |
| E[Y_pool] (8 members) | USD 22.79m/year | Table 4 |
| VaR(99.5%), 500,000 iterations | USD 106.5m | Table 4 |
| VaR(99.75%), 500,000 iterations | USD 116.9m | Table 4 |
| Loaded premium rate | 0.645% of GEP | Section 5 |
| Annual premium per stylised member | USD 3,223,718 | Section 5 |
| Kenya-scale premium | USD 9,989,643 | Section 5 |

Table 6 (frequency, severity and common-shock stress) uses 10 million simulated years and is printed by the same script.

## What is and is not verified

- The GitHub Actions workflow runs `AIRF_simulation_VERIFIED.R` (R 4.3, seed 2026) on every commit and uploads its output. The script prints its calibration checks; it does not stop the workflow if a check fails.
- The R script uses the extracted ICL summary values as fixed inputs. `AIRF_supplementary_checks.py` reads the 2024 IRA workbook directly and reproduces the 33 ICL observations, the severity-CV sensitivity, and the frequency sensitivities (lambda = 0.25, 0.35 and 0.4706). The workflow does not run it.
- Table 7 of the paper is a deterministic illustration and is not produced by these scripts.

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
