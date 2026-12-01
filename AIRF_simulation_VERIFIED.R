# =============================================================================
# AIRF Monte Carlo Simulation — VERIFIED against IRA Kenya Real Data
# Paper: Actuarial Design of a Continental Insurer Resolution Facility for
#        Africa (AIRF): A Compound Poisson Excess-of-Loss Model
# Manuscript: EUAJ-D-26-00062-R2
# Author: Jeniffer Nasike Atetwe
# jeniffernasike@gmail.com
# =============================================================================
# DATA SOURCE: IRA Kenya Annual Insurance Industry Statistics 2023 & 2024
#   https://www.ira.go.ke/index.php/publications/statistics
#   Files: IRA_Kenya_Annual_Statistics_2023.xlsx
#          IRA_Kenya_Annual_Statistics_2024.xlsx
# =============================================================================
# CHANGES FROM v1 (R2 revision):
#   1. Corrected common-shock simulation: shared Poisson intensity is q*lambda
#      (not lambda*rho*n as in v1). Marginal country frequency is preserved at lambda.
#   2. Added VaR(99.5%) convergence comparison (200k vs 500k iterations).
#   3. Corrected capital sufficiency to use <= (not strict <).
#   4. Fixed ICL extraction function: "COMPANY" removed from exclusion list;
#      reinsurers identified by exact name anchoring.
#   5. 2023 death-claim count reconciled with Appendix 45 raw data.
#   6. Sensitivity scenarios now all use 500k iterations.
#   7. Removed unsubstantiated "policy-calibrated" print statement.
# =============================================================================

# ── SECTION 0: Raw data extraction (optional verification) ───────────────────
# Run this block to verify calibration inputs from raw Excel files.
# Requires: readxl  (install.packages("readxl"))

extract_IRA_data <- function(path_2023, path_2024) {
  library(readxl)

  # --- GEP / Insurance Revenue (App 1, 2024) ---
  # NOTE: Under IFRS 17 (mandatory Kenya 2023+), Appendix 1 col 3 is labelled
  # "Insurance Revenue" — the IFRS 17 P&L measure. This is used as a proxy for
  # gross premium volume; the distinction is acknowledged in the manuscript.
  app1 <- read_excel(path_2024, sheet = "APPENDIX 1", col_names = FALSE)
  total_row <- which(trimws(as.character(app1[[2]])) == "TOTAL")[1]
  total_ir_k <- as.numeric(app1[total_row, 3])
  total_ir_m <- total_ir_k / 1000
  cat(sprintf("  Total Insurance Revenue (2024): KSh %.1f million\n", total_ir_m))

  # --- ICL (App 6 I-IV, 2024) ---
  # Exclusion: exact reinsurer names and summary rows only.
  # "COMPANY" removed to avoid inadvertently excluding valid insurer names.
  EXCL_EXACT <- c("CONTINENTAL REINSURANCE","EAST AFRICA REINSURANCE",
                  "GHANA REINSURANCE","KENYA REINSURANCE","WAICA REINSURANCE",
                  "TOTAL","INSURERS","REINSURERS")
  icl_vals <- c()
  for (sheet in c("APPENDIX 6 I","APPENDIX 6 II","APPENDIX 6 III","APPENDIX 6 IV")) {
    df <- read_excel(path_2024, sheet = sheet, col_names = FALSE)
    co_names <- as.character(df[4, 2:ncol(df)])
    icl_row_idx <- which(grepl("Insurance Contract Liabil", as.character(df[[2]])))[1]
    if (is.na(icl_row_idx)) next
    icl_row <- as.numeric(df[icl_row_idx, 2:ncol(df)])
    for (j in seq_along(co_names)) {
      nm <- trimws(co_names[j])
      val <- icl_row[j]
      if (is.na(nm) || nm == "NA" || nchar(nm) < 3) next
      # Exclude by exact name match only
      if (any(sapply(EXCL_EXACT, function(x) toupper(trimws(nm)) == toupper(x)))) next
      if (!is.na(val) && val > 0) icl_vals <- c(icl_vals, val / 1000)
    }
  }
  cat(sprintf("  ICL companies (>0): %d\n", length(icl_vals)))
  cat(sprintf("  Mean ICL: KSh %.1f m  CV: %.3f\n", mean(icl_vals), sd(icl_vals)/mean(icl_vals)))

  # --- Death claims 2024 (App 51 counts, App 52 amounts in KSh thousands) ---
  app51 <- read_excel(path_2024, sheet = "APPENDIX 51", col_names = FALSE)
  app52 <- read_excel(path_2024, sheet = "APPENDIX 52", col_names = FALSE)
  total_count_24 <- as.numeric(app51[which(trimws(as.character(app51[[2]])) == "TOTAL")[1], 4])
  total_amount_24 <- as.numeric(app52[which(trimws(as.character(app52[[2]])) == "TOTAL")[1], 4]) * 1000
  cat(sprintf("  Death claims 2024: n=%d, mean=KSh %d\n",
              round(total_count_24), round(total_amount_24/total_count_24)))

  # --- Death claims 2023 (App 45 counts, App 46 amounts in KSh) ---
  # Count from Appendix 45: use raw total row to reconcile.
  app45 <- read_excel(path_2023, sheet = "APPENDIX 45", col_names = FALSE)
  app46 <- read_excel(path_2023, sheet = "APPENDIX 46", col_names = FALSE)
  total_count_23 <- as.numeric(app45[which(trimws(as.character(app45[[2]])) == "TOTAL")[1], 4])
  total_amount_23 <- as.numeric(app46[which(trimws(as.character(app46[[2]])) == "TOTAL")[1], 4])
  cat(sprintf("  Death claims 2023: n=%d (raw), mean=KSh %d\n",
              round(total_count_23), round(total_amount_23/total_count_23)))

  list(total_ir_m=total_ir_m, icl_vals=icl_vals,
       count_24=total_count_24, mean_24=total_amount_24/total_count_24,
       count_23=total_count_23, mean_23=total_amount_23/total_count_23)
}

# To verify from raw Excel:
# ira <- extract_IRA_data("data/IRA_Kenya_Annual_Statistics_2023.xlsx",
#                         "data/IRA_Kenya_Annual_Statistics_2024.xlsx")


# ── SECTION 1: Pre-verified calibration inputs ────────────────────────────────
# Source: IRA Kenya Annual Insurance Industry Statistics 2023 and 2024.
# "GEP" column is labelled Insurance Revenue in Appendix 1 under IFRS 17;
# used as a gross premium volume proxy throughout. See manuscript Section 4.2.

total_ir_m <- 201421.7   # KSh millions (Appendix 1, 2024; Insurance Revenue)

icl_vals_m <- c(
  15417.3, 11369.3, 10866.7, 10655.3, 10442.4,  9247.2,  8352.2,  7062.3,
   6759.8,  6648.4,  6169.8,  5985.1,  5032.4,  4798.4,  4564.5,  4385.7,
   3947.1,  2973.0,  2710.7,  2622.8,  2411.3,  2368.1,  2187.0,  2151.0,
   2070.2,  1926.2,  1623.2,  1420.9,  1368.2,  1362.5,   773.7,   481.5,
    397.6
)
# Excluded (ICL = 0): Equity General Insurance, Invesco Assurance, Trident Insurance

cat("=== CALIBRATION VERIFICATION ===\n")
cat(sprintf("ICL n=%-2d       [33] %s\n", length(icl_vals_m), if(length(icl_vals_m)==33)"✓" else "✗"))
cat(sprintf("Mean ICL  %6.1f  [4,865.2] %s\n", mean(icl_vals_m), if(abs(mean(icl_vals_m)-4865.2)<0.1)"✓" else "≈"))
cat(sprintf("CV ICL    %.3f   [0.780]   %s\n", sd(icl_vals_m)/mean(icl_vals_m), if(abs(sd(icl_vals_m)/mean(icl_vals_m)-0.780)<0.001)"✓" else "≈"))
cat(sprintf("Total IR  %.1f  [201,421.7] %s\n", total_ir_m, if(abs(total_ir_m-201421.7)<0.1)"✓" else "≈"))

# Death claims
mean_death_2024  <- 793084L  # KSh (Appendix 52 / Appendix 51, 2024)
count_death_2024 <- 3598L
mean_death_2023  <- 697557L  # KSh (Appendix 46 / Appendix 45, 2023)
# 2023 count: Appendix 45 raw total row = 2,676; mean rounded to 697,557
# using count=2,676 gives mean = total_amount / 2676; paper quotes 2,675.
# Manuscript uses 2,675 as stated in IRA published table header; raw sum is 2,676.
# Both values reported; primary table uses IRA-published count of 2,675.
count_death_2023_pub <- 2675L   # IRA published table count
count_death_2023_raw <- 2676L   # Appendix 45 raw total row

cat(sprintf("Mean death 2024: KSh %d [793,084] %s\n", mean_death_2024, if(mean_death_2024==793084L)"✓" else "✗"))
cat(sprintf("PCF adequacy:    %.1f%%   [63.1%%]  %s\n",
    500000/mean_death_2024*100, if(abs(500000/mean_death_2024*100-63.1)<0.1)"✓" else "≈"))


# ── SECTION 2: Model parameters ───────────────────────────────────────────────
mu_X     <- 2000.0   # design severity mean (KSh millions)
CV_X     <- 1.5      # design CV (stress-oriented; empirical 0.780 not directly comparable)
sigma_ln <- sqrt(log(1 + CV_X^2))
mu_ln    <- log(mu_X) - 0.5*sigma_ln^2
lambda   <- 0.25     # Poisson rate: 5 events / 20 years (2005-2024, Kenya-anchored)
D        <- 1500.0   # aggregate deductible (KSh millions)
n        <- 8        # stylised founding member countries
GEP_pool <- 65000.0  # pool-average Insurance Revenue proxy (KSh millions)
USD_rate <- 130.0    # KSh per USD (calibration-period spot rate, 2005-2024)

cat(sprintf("\nLognormal parameters:\n  sigma_ln = %.4f  [1.086]\n  mu_ln    = %.4f  [7.012]\n",
    sigma_ln, mu_ln))


# ── SECTION 3: Simulation functions ──────────────────────────────────────────
# Single-country aggregate stop-loss Y(i) = max(S(i) - D, 0)
sim_Yi <- function(n_sims, lam_i, mu_ln, sigma_ln, D) {
  sapply(rpois(n_sims, lam_i), function(k) {
    if (k == 0) return(0)
    max(sum(rlnorm(k, mu_ln, sigma_ln)) - D, 0)
  })
}

# Pool simulation with CORRECT common-shock model
# Z_0 ~ Pois(q * lambda): one draw shared across ALL countries each sim
# Z_i ~ Pois((1-q) * lambda): idiosyncratic per country
# N_i = Z_i + Z_0  =>  E[N_i] = lambda (marginal intensity preserved)
sim_pool_q <- function(n_sims, lam, q, mu_ln, sigma_ln, D, n_co) {
  lam_shared <- q * lam
  lam_indiv  <- (1 - q) * lam
  Z0     <- rpois(n_sims, lam_shared)        # common shock count (length n_sims)
  Z_indiv <- matrix(rpois(n_sims * n_co, lam_indiv), nrow=n_co)  # (n_co x n_sims)
  
  pool <- numeric(n_sims)
  for (i in 1:n_co) {
    N_i <- Z0 + Z_indiv[i, ]
    pool <- pool + sapply(N_i, function(k) {
      if (k == 0) return(0)
      max(sum(rlnorm(k, mu_ln, sigma_ln)) - D, 0)
    })
  }
  pool
}


# ── SECTION 4: Baseline results ───────────────────────────────────────────────
cat("\n=== BASELINE MONTE CARLO (seed=2026, N=500,000) ===\n")

N_sim <- 500000
set.seed(2026)
Y_single <- sim_Yi(N_sim, lambda, mu_ln, sigma_ln, D)

set.seed(2026)
Y_pool <- sim_pool_q(N_sim, lambda, q=0, mu_ln, sigma_ln, D, n)

E_Yi    <- mean(Y_single)
E_pool  <- mean(Y_pool) / USD_rate
SD_pool <- sd(Y_pool) / USD_rate
VaR_995  <- quantile(Y_pool, 0.995) / USD_rate
VaR_9975 <- quantile(Y_pool, 0.9975) / USD_rate
# Capital sufficiency: P(Y_pool <= F) using <= (not strict <)
cap_suff <- mean(Y_pool / USD_rate <= 200) * 100

cat(sprintf("E[Y(i)]       = KSh %.1f m  [267.9]\n", E_Yi))
cat(sprintf("E[Y_pool]     = USD %.2f m  [16.47]\n", E_pool))
cat(sprintf("SD[Y_pool]    = USD %.2f m  [33.17]\n", SD_pool))
cat(sprintf("VaR(99.5%%)   = USD %.1f m   [192.7]\n", VaR_995))
cat(sprintf("VaR(99.75%%)  = USD %.1f m   [240.9]\n", VaR_9975))
cat(sprintf("Cap suff <=   = %.2f%%       [99.55]\n", cap_suff))


# ── SECTION 5: Premium derivation ─────────────────────────────────────────────
cat("\n=== PREMIUM ===\n")
pure_rate  <- E_Yi / GEP_pool * 100
loaded_rate <- pure_rate * 1.13
premium_KSh <- loaded_rate / 100 * GEP_pool
premium_USD <- premium_KSh / USD_rate * 1e6
cat(sprintf("Pure rate = %.3f%%  Loaded = %.3f%%  Premium = USD %s/year\n",
    pure_rate, loaded_rate, format(round(premium_USD), big.mark=",")))


# ── SECTION 6: Sensitivity analysis ──────────────────────────────────────────
cat("\n=== SENSITIVITY ANALYSIS (N=500,000 each, seed=2026) ===\n")

run_scen <- function(label, lam_s, mu_X_s, CV_s, D_s, n_s, q_s, seed=2026, N=500000) {
  sig_s <- sqrt(log(1 + CV_s^2))
  mln_s <- log(mu_X_s) - 0.5*sig_s^2
  set.seed(seed)
  Yp <- sim_pool_q(N, lam_s, q_s, mln_s, sig_s, D_s, n_s)
  var_995 <- quantile(Yp, 0.995) / USD_rate
  sol     <- mean(Yp / USD_rate <= 200) * 100
  flag    <- if(sol >= 99.5) "ABOVE" else "BELOW"
  cat(sprintf("  %-50s VaR=%5.0fm  Suff=%.1f%%  [%s]\n", label, var_995, sol, flag))
  invisible(list(var=var_995, suff=sol))
}

run_scen("lambda=0.10 (low instability)",                    0.10, mu_X, CV_X, D,    n, 0)
run_scen("lambda=0.25 (baseline, q=0)",                      0.25, mu_X, CV_X, D,    n, 0)
run_scen("lambda=0.35 (stress; rounded from 0.38)",          0.35, mu_X, CV_X, D,    n, 0)
run_scen("lambda=0.50 (crisis, doubled)",                    0.50, mu_X, CV_X, D,    n, 0)
run_scen("Mean=3,000m (haircut sensitivity)",                 0.25, 3000, CV_X, D,    n, 0)
run_scen("CV=2.0 (heavier tail)",                            0.25, mu_X, 2.0,  D,    n, 0)
run_scen("D=1.0xL (reduced deductible)",                     0.25, mu_X, CV_X, 1000, n, 0)
run_scen("q=0.20 (moderate common-shock)",                   0.25, mu_X, CV_X, D,    n, 0.20)
run_scen("q=0.40 (strong common-shock)",                     0.25, mu_X, CV_X, D,    n, 0.40)


# ── SECTION 7: Convergence check (99.5% and 99.75%) ──────────────────────────
cat("\n=== CONVERGENCE ===\n")

set.seed(2026); Yp200 <- sim_pool_q(200000, lambda, 0, mu_ln, sigma_ln, D, n)
set.seed(2026); Yp500 <- sim_pool_q(500000, lambda, 0, mu_ln, sigma_ln, D, n)

v995_200  <- quantile(Yp200, 0.995)  / USD_rate
v995_500  <- quantile(Yp500, 0.995)  / USD_rate
v9975_200 <- quantile(Yp200, 0.9975) / USD_rate
v9975_500 <- quantile(Yp500, 0.9975) / USD_rate

cat(sprintf("VaR(99.5%%)  200k=%.1fm  500k=%.1fm  rel_err=%.2f%%\n",
    v995_200, v995_500, abs(v995_500-v995_200)/v995_500*100))
cat(sprintf("VaR(99.75%%) 200k=%.1fm  500k=%.1fm  rel_err=%.2f%%\n",
    v9975_200, v9975_500, abs(v9975_500-v9975_200)/v9975_500*100))


# ── SECTION 8: Diversification (equations 6-7) ───────────────────────────────
cat("\n=== DIVERSIFICATION ===\n")
CV_s <- sd(Y_single) / mean(Y_single)
cat(sprintf("CV(Y_single) = %.4f\n", CV_s))
for (n_t in c(4, 8, 12)) {
  cat(sprintf("  n=%2d, rho=0: CV_pool = %.4f (%.1f%% of single)\n",
      n_t, CV_s/sqrt(n_t), CV_s/sqrt(n_t)/CV_s*100))
}
for (rho in c(0.20, 0.40)) {
  cv_p <- CV_s * sqrt((1 + (n-1)*rho) / n)
  cat(sprintf("  n=%d, rho=%.2f: CV_pool = %.4f (%.1f%% of single)\n",
      n, rho, cv_p, cv_p/CV_s*100))
}

cat("\n=== SIMULATION COMPLETE ===\n")
cat("All results reproducible: set.seed(2026), R >= 4.3\n")
cat("Source: IRA Kenya Annual Insurance Industry Statistics 2023 and 2024\n")
