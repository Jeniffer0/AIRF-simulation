"""AIRF supplementary checks (Python). Reproduces the data-based checks quoted in Sections 2.3 and 4.4
and the deductible/premium and Pareto-severity sensitivities. Not part of the R simulation.
Usage: python AIRF_supplementary_checks.py data/IRA_Kenya_Annual_Statistics_2024.xlsx
Requires: numpy, scipy, openpyxl.
Also prints the goodness-of-fit diagnostics quoted in Section 2.3 (Anderson-Darling, bootstrap KS, AIC).
"""
import sys, warnings
import numpy as np, openpyxl
from scipy import stats
from scipy.stats import norm
warnings.filterwarnings("ignore")
LAM = 0.35   # baseline Poisson rate: 7 events / 20 years (R2 baseline, includes Xplico)
path = sys.argv[1] if len(sys.argv) > 1 else "data/IRA_Kenya_Annual_Statistics_2024.xlsx"
EXCL = {"TOTAL","INSURERS","REINSURERS","CONTINENTAL REINSURANCE","EAST AFRICA REINSURANCE",
        "WAICA REINSURANCE KENYA LIMITED","GHANA REINSURANCE COMPANY","KENYA REINSURANCE CORPORATION"}
wb = openpyxl.load_workbook(path, data_only=True)
icl = []
for s in ["APPENDIX 6 I","APPENDIX 6 II","APPENDIX 6 III","APPENDIX 6 IV"]:
    rows = [list(r) for r in wb[s].iter_rows(values_only=True)]
    names = rows[3][1:]
    k = [i for i, r in enumerate(rows) if r[1] and "Insurance Contract Liabil" in str(r[1])][0]
    for n, v in zip(names, rows[k][1:]):
        if n and isinstance(v, (int, float)) and v > 0 and str(n).strip().upper() not in EXCL:
            icl.append(v / 1000)
v = np.sort(np.array(icl)); l = np.log(v); mu, sd = l.mean(), l.std(ddof=1)
print("n, mean, CV:", len(v), round(v.mean(), 1), round(v.std(ddof=1) / v.mean(), 3))
print("Shapiro-Wilk p:", round(stats.shapiro(l).pvalue, 3))
s = v[::-1]
for k in (8, 10):
    print("Hill alpha k=%d: %.2f" % (k, 1 / np.mean(np.log(s[:k] / s[k]))))
u = s[10]; ex = s[:10]; a = 10 / np.sum(np.log(ex / u))
cdfc = lambda x: (norm.cdf((np.log(x)-mu)/sd) - norm.cdf((np.log(u)-mu)/sd)) / (1 - norm.cdf((np.log(u)-mu)/sd))
print("top-10 tail KS p: Pareto %.2f, lognormal %.2f" % (stats.kstest(ex, lambda x: 1-(u/x)**a).pvalue, stats.kstest(ex, cdfc).pvalue))
# Observed versus fitted-lognormal counts above the empirical 90th and 95th percentiles (Section 4.4)
for q in (0.90, 0.95):
    t = np.quantile(v, q)
    print("Above empirical %d%%ile: observed %d, fitted lognormal predicts %.1f" % (round(q*100), (v > t).sum(), len(v) * (1 - norm.cdf((np.log(t) - mu) / sd))))
# Poisson frequency
from scipy.stats import gamma
print("Jeffreys posterior mean %.3f, 95%% CI %s" % (7.5/20, np.round(gamma.ppf([.025, .975], 7.5, scale=1/20), 3)))
# Deductible vs loaded premium (analytic, lognormal, occurrence XL with 10D layer)
L, G, sg, m, mean = 325., 65000., 1.0857, 7.0116, 2000.
lev = lambda d: mean*norm.cdf((m+sg**2-np.log(d))/sg) - d*norm.cdf((m+sg**2-np.log(d))/sg - sg)
for kk in (1, 1.5, 2, 3, 4, 5):
    D = kk*L; EY = LAM*(lev(D)-lev(11*D))
    print("D=%.1fL  E[Y]=%.1f  loaded rate=%.3f%% of GEP" % (kk, EY, EY/G*1.13*100))
# Pareto severity sensitivity (8 independent members, 1,000,000 years)
rng = np.random.default_rng(2026); D = 487.5; cap = 10*D; N = 1_000_000
def run(sampler):
    global rng
    rng = np.random.default_rng(2026)
    n = rng.poisson(LAM*8, N); x = sampler(n.sum())
    y = np.minimum(np.maximum(x-D, 0), cap)
    pool = np.bincount(np.repeat(np.arange(N), n), weights=y, minlength=N)/130
    return round(pool.mean(), 2), np.round(np.quantile(pool, [.995, .9975]), 1)
print("Lognormal:", run(lambda t: rng.lognormal(m, sg, t)))
a = 2.4; xm = 2000*(a-1)/a
print("Pareto 2.4:", run(lambda t: xm*(1-rng.random(t))**(-1/a)))

# Severity CV sensitivity (same mean 2,000; D = 487.5; 10D layer; 8 independent members; 1,000,000 years)
for cv in (0.64, 0.78, 1.0, 1.5, 2.0):
    sg2 = np.sqrt(np.log(1+cv**2)); m2 = np.log(2000) - sg2**2/2
    print("CV %.2f:" % cv, run(lambda t: rng.lognormal(m2, sg2, t)))


# Frequency sensitivity: excluding Invesco (lambda 0.25), six-event register (0.30) and March 2026 with Xplico (0.4706)
def freq_sensitivity():
    import numpy as np
    r = np.random.default_rng(2026)
    D = 487.5
    N = 2_000_000
    for lam in (0.25, 0.30, 0.4706):
        n = r.poisson(lam * 8, N)
        x = r.lognormal(7.0116, 1.0857, n.sum())
        y = np.minimum(np.maximum(x - D, 0), 10 * D)
        p = np.bincount(np.repeat(np.arange(N), n), weights=y, minlength=N) / 130
        print(lam, round(p.mean(), 1), np.quantile(p, [0.995, 0.9975]).round(1))


# Goodness-of-fit diagnostics for the 33 ICL values (Section 2.3): lognormal shape checks and competing fits
def gof_diagnostics(v):
    l = np.log(v); n = len(v); mu_, sd_ = l.mean(), l.std(ddof=1)
    # Anderson-Darling statistic on the logs (normality, estimated parameters); 5% critical value from scipy
    ad = stats.anderson(l, dist="norm")
    print("Anderson-Darling A2 = %.2f; 5%% critical value = %.2f" % (ad.statistic, ad.critical_values[2]))
    # Kolmogorov-Smirnov with estimated parameters: parametric bootstrap p-value (2,000 replicates, seed 2026)
    ks_obs = stats.kstest(l, lambda x: norm.cdf(x, mu_, sd_)).statistic
    g = np.random.default_rng(2026); cnt = 0; B = 2000
    for _ in range(B):
        z = g.normal(mu_, sd_, n)
        cnt += stats.kstest(z, lambda x, m=z.mean(), d=z.std(ddof=1): norm.cdf(x, m, d)).statistic >= ks_obs
    print("KS (estimated parameters, bootstrap) p = %.2f" % (cnt / B))
    # AIC on the original ICL scale, location fixed at zero
    ll = stats.lognorm.logpdf(v, *stats.lognorm.fit(v, floc=0)).sum()
    lg = stats.gamma.logpdf(v, *stats.gamma.fit(v, floc=0)).sum()
    lw = stats.weibull_min.logpdf(v, *stats.weibull_min.fit(v, floc=0)).sum()
    print("AIC: lognormal %.1f, gamma %.1f, Weibull %.1f" % (4 - 2 * ll, 4 - 2 * lg, 4 - 2 * lw))

gof_diagnostics(v)

# Table 4: deterministic illustration of the stressed regional scenario (Section 6.2)
def table7():
    GEP_KE = 221251.669                    # Kenya insurance revenue 2025, KSh m (Section 3.2)
    D_KE = 1.5 * 0.005 * GEP_KE            # Kenya deductible, KSh m
    D_UG = 1.5 * 0.005 * 65000.0           # stylised member deductible, KSh m
    X = 2500.0                             # stressed loss per event, KSh m
    rec = lambda D: min(max(X - D, 0.0), 10 * D)
    ke, ug = rec(D_KE), rec(D_UG)
    tot = 2 * ke + 1 * ug                  # two Kenyan general insurers (March 2026) and one Ugandan member
    print("Table 4: Kenya D=%.1f recovery/event=%.1f total(2)=%.1f; Uganda D=%.1f recovery=%.1f; pool total=%.1f KSh m"
          % (D_KE, ke, 2 * ke, D_UG, ug, tot))
    print("Gross loss KSh %.0fm = USD %.1fm; recovery USD %.1fm; remaining base USD %.1fm"
          % (3 * X, 3 * X / 130, tot / 130, 200 - tot / 130))

table7()

# Event register (Table 1 of the paper): the seven Kenyan statutory-management episodes, 2005 to 2024.
# Single source for the table and for the frequency calculation below. Compiled from Gazette notices, court
# records and PCF, IRA and press notices. Columns: no., insurer, approx. date, year, evidence, formal liquidation.
EVENTS = [
    (1, "United Insurance Co. Ltd", "July 2005", 2005,
     "Moratorium declaration of 15 July 2005 as reproduced in Kenya Law (2019) para 23; PCF notice and press; Gazette appointment notice not inspected; 2006 Insurance Annual Report pp. 91-92 lists United as under statutory management", "Subsequent"),
    (2, "Standard Assurance Kenya Ltd", "March 2009", 2009,
     "Kenya Gazette Notices 5233 (22 May 2009) and 3148 (27 March 2009); extensions 3418 to 3421", "Subsequent"),
    (3, "Blue Shield Insurance Co. Ltd", "September 2011", 2011,
     "Kenya Gazette Notice 11934 (23 September 2011); statutory management 16 September 2011", "Subsequent"),
    (4, "Concord Insurance Co. Ltd", "6 February 2013", 2013,
     "Kenya High Court records quoting Gazette Notice 2194 (15 February 2013)", "Subsequent"),
    (5, "Resolution Insurance Co. Ltd", "April 2022", 2022,
     "PCF public notice of 5 April 2022; Gazette Notice 569 for the liquidator", "January 2024"),
    (6, "Xplico Insurance", "December 2023", 2023,
     "IRA statement of 8 December 2023 as reproduced by PCF; Njaaga (2023)", "Not established"),
    (7, "Invesco Assurance", "August 2024", 2024,
     "IRA public notice, 14 August 2024 (earlier liquidation steps in 2023)", "Not completed within window"),
]

def frequency_register():
    from scipy.stats import chi2
    print("Table 1: event register")
    for no, name, date, yr, ev, liq in EVENTS:
        print("  %d | %s | %s | %s | liquidation: %s" % (no, name, date, ev, liq))
    years = [e[3] for e in EVENTS]
    T = 20                                   # window 2005 to 2024
    counts = np.array([sum(1 for y in years if y == yr) for yr in range(2005, 2025)])
    k = counts.sum(); lam = k / T
    lo, hi = chi2.ppf(0.025, 2 * k) / (2 * T), chi2.ppf(0.975, 2 * k + 2) / (2 * T)
    disp = (T - 1) * counts.var(ddof=1) / counts.mean()
    p2 = 2 * min(chi2.cdf(disp, T - 1), chi2.sf(disp, T - 1))
    print("Register: %d events, %d years with an event, max per year %d" % (k, (counts > 0).sum(), counts.max()))
    print("lambda = %.2f; exact 95%% CI [%.3f, %.3f]; dispersion %.1f on %d df, two-sided p = %.2f; P(N<=1) = %.1f%%"
          % (lam, lo, hi, disp, T - 1, p2, 100 * np.exp(-lam) * (1 + lam)))

frequency_register()

# ---------------------------------------------------------------------------------------------
# Year-by-year IRA data checks (Sections 3.2, 3.3, 4.6, 5.1): insurance revenue (GEP proxy),
# insurance contract liabilities (ICL), motor death claims, and the same ICL diagnostics for each year.
import os
def year_checks(path, label, claim_sheets=("APPENDIX 51", "APPENDIX 52")):
    wb_y = openpyxl.load_workbook(path, data_only=True)
    num = lambda x: float(x) if isinstance(x, (int, float)) else None
    norm = lambda t: " ".join(str(t).upper().split())
    r1 = [list(r) for r in wb_y["APPENDIX 1"].iter_rows(values_only=True)]
    ins, gep = [], None
    for r in r1[4:]:
        if r[1] is None: continue
        k = str(r[1]).strip()
        if k == "INSURERS": continue
        if k == "TOTAL": gep = num(r[2]) / 1000; break      # insurers' total, KSh m (excludes reinsurers)
        ins.append(norm(k))
    icl_all = {}
    for sh in ["APPENDIX 6 I", "APPENDIX 6 II", "APPENDIX 6 III", "APPENDIX 6 IV"]:
        rr = [list(r) for r in wb_y[sh].iter_rows(values_only=True)]
        k0 = [i for i, r in enumerate(rr) if r[1] and "insurance contract liabil" in str(r[1]).lower()][0]
        for j in range(2, len(rr[3])):
            if rr[3][j] and norm(rr[3][j]) != "TOTAL": icl_all[norm(rr[3][j])] = num(rr[k0][j])
    pos = {k: icl_all[k] / 1000 for k in ins if icl_all.get(k) and icl_all[k] > 0}
    zero = [k for k in ins if icl_all.get(k) is not None and icl_all[k] <= 0]
    a = np.array(list(pos.values())); lg = np.log(a); m_, s_ = lg.mean(), lg.std(ddof=1)
    print("[%s] Insurance revenue (insurers, GEP proxy): KSh %.1f m; Kenya D = 1.5 x 0.5%% x revenue = KSh %.1f m"
          % (label, gep, 1.5 * 0.005 * gep))
    print("[%s] ICL: n=%d (zero ICL excluded: %s); mean KSh %.1f m; CV %.3f; total KSh %.0f m; min %s %.1f; max %s %.1f"
          % (label, len(a), ", ".join(zero), a.mean(), a.std(ddof=1) / a.mean(), a.sum(),
             min(pos, key=pos.get), min(a), max(pos, key=pos.get), max(a)))
    srt = np.sort(a)[::-1]
    hill = [1 / np.mean(np.log(srt[:kk] / srt[kk])) for kk in (8, 10)]
    tails = [((a > np.quantile(a, q)).sum(), len(a) * (1 - norm_cdf((np.log(np.quantile(a, q)) - m_) / s_))) for q in (.90, .95)]
    print("[%s] ICL diagnostics: Shapiro-Wilk p on logs %.3f; Hill alpha k=8,10: %.2f, %.2f; tail counts above 90th/95th pct: "
          "observed %d vs fitted %.1f; %d vs %.1f" % (label, stats.shapiro(lg).pvalue, hill[0], hill[1],
          tails[0][0], tails[0][1], tails[1][0], tails[1][1]))
    big = a[a > 100]
    print("[%s] Shapiro-Wilk p on logs excluding ICL below KSh 100m (%d of %d insurers): %.3f; mean %.1f; CV %.3f"
          % (label, len(big), len(a), stats.shapiro(np.log(big)).pvalue, big.mean(), big.std(ddof=1) / big.mean()))
    out = []
    for sh in claim_sheets:
        rr = [list(r) for r in wb_y[sh].iter_rows(values_only=True)]
        h = [i for i, r in enumerate(rr[:8]) if r[1] and str(r[1]).strip() == "Company"][0]
        col = [j for j, x in enumerate(rr[h]) if x and str(x).strip().lower() == "death"][0]
        out.append({norm(r[1]): num(r[col]) for r in rr[h + 1:] if r[1] and norm(r[1]) not in ("TOTAL", "INSURERS", "REINSURERS", "GRAND TOTAL") and not str(r[1]).startswith("*")})
    c, m = out
    n_c = sum(v for v in c.values() if v); tot = sum(v for v in m.values() if v) * 1000
    ok = [k for k in c if c[k] and m.get(k) and c[k] > 0 and m[k] > 0]
    p75 = np.percentile([m[k] * 1000 / c[k] for k in ok], 75)
    print("[%s] Motor death claims: count %.2f; payments KSh %.0f; mean KSh %.0f; 75th pct of company means KSh %.0f (%d companies)"
          % (label, n_c, tot, tot / n_c, p75, len(ok)))
    for cap in (250000, 500000):
        print("[%s]   cap KSh %d: %.1f%% of mean claim, %.1f%% of 75th percentile" % (label, cap, 100 * cap / (tot / n_c), 100 * cap / p75))
    return gep

norm_cdf = norm.cdf
_dir = os.path.dirname(os.path.abspath(path))
_gep = {}
for _yr in ("2024", "2025"):
    _f = os.path.join(_dir, "IRA_Kenya_Annual_Statistics_%s.xlsx" % _yr)
    if os.path.exists(_f):
        _gep[_yr] = year_checks(_f, _yr)
if "2025" in _gep:
    # Kenya-denominated Section 6.1 / Table 4 quantities on 2025 insurance revenue (deterministic)
    mu_k, sg_k = 7.0116, 1.0857
    levk = lambda d: 2000 * norm.cdf((mu_k + sg_k**2 - np.log(d)) / sg_k) - d * norm.cdf((mu_k + sg_k**2 - np.log(d)) / sg_k - sg_k)
    for yr in ("2024", "2025"):
        D_k = 1.5 * 0.005 * _gep[yr]
        ev = levk(D_k) - levk(11 * D_k)
        prem_usd = 3757535 * _gep[yr] / 65000.0  # loaded premium scales with revenue: USD 3,757,535 per KSh 65,000m (Step 5 of Section 4.8.2)
        ke_rec = min(max(2500 - D_k, 0), 10 * D_k)
        pb = norm.cdf((np.log(D_k) - mu_k) / sg_k)
        print("[%s] Kenya D=%.1f; plug-in recovery/event=%.1f (x2 = USD %.2fm); expected recovery/event (lognormal, capped)=%.1f; x2=%.0f (USD %.1fm); "
              "P(both losses below D)=%.1f%%; Table 4 Kenya recovery/event=%.1f, x2=%.1f; Kenya-scale premium USD %.0f"
              % (yr, D_k, min(max(2000 - D_k, 0), 10 * D_k), 2 * min(max(2000 - D_k, 0), 10 * D_k) / 130, ev, 2 * ev, 2 * ev / 130,
                 100 * pb ** 2, ke_rec, 2 * ke_rec, prem_usd))

if __name__ == "__main__":
    freq_sensitivity()
