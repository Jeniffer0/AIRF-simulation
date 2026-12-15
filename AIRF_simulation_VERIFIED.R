# =============================================================================
# AIRF Monte Carlo Simulation - OCCURRENCE EXCESS-OF-LOSS MODEL (v2)
# Paper: Actuarial Design of a Continental Insurer Resolution Facility for
#        Africa (AIRF): A Compound Poisson Excess-of-Loss Model
# Manuscript: EUAJ-D-26-00062-R2
# Author: Jeniffer Nasike Atetwe
# jeniffernasike@gmail.com
# =============================================================================
# DATA SOURCE: IRA Kenya Annual Insurance Industry Statistics 2023, 2024 & 2025
#   https://www.ira.go.ke/index.php/publications/statistics
#   Files: IRA_Kenya_Annual_Statistics_2023.xlsx
#          IRA_Kenya_Annual_Statistics_2024.xlsx
#          IRA_Kenya_Annual_Statistics_2025.xlsx
# =============================================================================
#
# CHANGES FROM v1 (R2 revision - AIRF_simulation_VERIFIED.R):
#   1. Corrected common-shock simulation: shared Poisson intensity is q*lambda
#      (not lambda*rho*n as in v1). Marginal country frequency is preserved at lambda.
#   2. Added VaR(99.5%) convergence comparison (200k vs 500k iterations).
#   3. Corrected capital sufficiency to use <= (not strict <).
#   4. Fixed ICL extraction function: "COMPANY" removed from exclusion list;
#      reinsurers identified by exact name anchoring.
#   5. 2023 death-claim count reconciled with Appendix 45 raw data.
#   6. Sensitivity scenarios now all use 500k iterations.
#   7. Removed unsubstantiated "policy-calibrated" print statement.
#
# CHANGES IN v2 (Option A - occurrence XL, deductible consistency, coverage cap):
#   8.  Contractual structure corrected to occurrence excess-of-loss.
#       Each Poisson event N_i represents the statutory management episode of
#       one insurer in country i (one "activation event" per Appendix A.6).
#       X_ij is the cumulative eligible resolution loss from that episode.
#       The deductible D and cap 10*D apply separately to each activation event:
#         Y_ij = min( max(X_ij - D, 0),  10*D )
#         Y_i  = sum_j Y_ij   (annual aggregate recovery for member i)
#       Previously the model applied max(S_i - D, 0) to the annual aggregate
#       S_i = sum_j X_ij - an aggregate stop-loss structure inconsistent with
#       Appendix A.6's per-activation-event cap.
#   9.  Deductible corrected from KSh 1,500m (Kenya-specific) to KSh 487.5m,
#       consistent with the stylised pool-average GEP of KSh 65,000m:
#         L_pool = 0.5% x 65,000 = 325m
#         D      = 1.5 x 325    = 487.5m
#       Previously D=1,500m was Kenya's actual deductible (derived from Kenya's
#       GEP of KSh 201,422m); applying it to stylised members with GEP of
#       KSh 65,000m was inconsistent.
#  10.  D=1.0xL sensitivity row corrected: D_s = 325m = 1.0 x L_pool.
#       Previously D_s=1,000m was anchored to Kenya's actual levy income.
#
# VARIABLE GLOSSARY (occurrence XL model):
#   X_ij   : cumulative eligible resolution loss, insurer j in country i (KSh m)
#   N_i    : number of insurer statutory management episodes in country i in year t
#            (Poisson(lambda), one per activation event)
#   D      : per-activation-event deductible = 1.5 * L_pool (KSh m)
#   L_pool : stylised pool-average annual levy income = 0.5% * GEP_pool (KSh m)
#   Y_ij   : AIRF recovery from activation event j in country i
#            = min( max(X_ij - D, 0),  10*D )
#   Y_i    : annual aggregate AIRF recovery for member i = sum_j Y_ij
#   Y_pool : annual pool liability = sum_i Y_i  (KSh m, then converted to USD)
# =============================================================================

# ── SECTION 0: Raw data extraction (optional verification) ───────────────────
# Run this block to verify calibration inputs from raw Excel files.
# Requires: readxl  (install.packages("readxl"))

extract_IRA_data <- function(path_2023, path_2024) {
  library(readxl)

  # --- GEP / Insurance Revenue (App 1, 2024) ---
  # NOTE: Under IFRS 17 (mandatory Kenya 2023+), Appendix 1 col 3 is labelled
  # "Insurance Revenue" - the IFRS 17 P&L measure. This is used as a proxy for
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
# 2023 count: the Appendix 45 total row is fractional (2,675.64). The mean of
# KSh 697,557 is the Appendix 46 total divided by this unrounded count; the
# manuscript table shows the count rounded to 2,676.
count_death_2023_pub <- 2675L   # truncated display of 2,675.64 (not used in the mean)
count_death_2023_raw <- 2676L   # 2,675.64 rounded (Appendix 45 total row)

cat(sprintf("Mean death 2024: KSh %d [793,084] %s\n", mean_death_2024, if(mean_death_2024==793084L)"✓" else "✗"))
cat(sprintf("PCF adequacy:    %.1f%%   [63.1%%]  %s\n",
    500000/mean_death_2024*100, if(abs(500000/mean_death_2024*100-63.1)<0.1)"✓" else "≈"))

# 2025 data (IRA Kenya 2025, Appendix 1 insurers' total; Appendices 51 and 52, death column; general insurance only)
total_ir_2025_m  <- 221251.7   # KSh millions (Appendix 1, 2025; Insurance Revenue, insurers only)
mean_death_2025  <- 856629L    # KSh (Appendix 52 / Appendix 51, 2025)
count_death_2025 <- 2714L      # IRA reports 2,714.37 (fractional counts)
cat(sprintf("Total IR 2025: KSh %.1f million [221,251.7]\n", total_ir_2025_m))
cat(sprintf("Mean death 2025: KSh %d [856,629] %s\n", mean_death_2025, if(mean_death_2025==856629L)"✓" else "✗"))
cat(sprintf("PCF adequacy (KSh 500,000 cap vs 2025 mean claim): %.1f%%  [58.4%%]  %s\n",
    500000/mean_death_2025*100, if(abs(500000/mean_death_2025*100-58.4)<0.1)"✓" else "≈"))


# ── SECTION 2: Model parameters ───────────────────────────────────────────────
# Severity: X_ij ~ Lognormal(mu_ln, sigma_ln)
# X_ij = cumulative eligible resolution loss from activation event j in country i.
# Calibrated to Kenya ICL distribution (Risk Object B; see manuscript Section 4.3).
mu_X     <- 2000.0   # design severity mean (KSh millions)
CV_X     <- 1.5      # design CV (stress-oriented; empirical 0.780 not directly comparable)
sigma_ln <- sqrt(log(1 + CV_X^2))
mu_ln    <- log(mu_X) - 0.5*sigma_ln^2

# Frequency: N_i ~ Poisson(lambda)
# N_i = number of activation events (insurer statutory management episodes) in
# country i during one simulated year. Each episode is an independent Poisson draw.
lambda   <- 0.35     # Poisson rate: 7 events / 20 years (2005-2024, Kenya-anchored)
                   # Seven insurer statutory-management episodes: Standard Assurance, United,
                   # Blue Shield, Concord, Resolution, Xplico (Dec 2023) and Invesco (2024).
                   # The earlier six-event register (lambda = 0.30) is run as a sensitivity.
                   # 7 / 20 = 0.35 per year. See manuscript Section 4.3 and Tables 2 and 3.

# Deductible and cap (occurrence XL structure; Appendix A.6):
# D     = per-activation-event deductible = 1.5 * L_pool
# L_pool = 0.5% * GEP_pool = 0.005 * 65,000 = 325m
# D     = 1.5 * 325 = 487.5m
# Cap   = 10 * D = 4,875m  per activation event (Appendix A.6)
GEP_pool <- 65000.0  # pool-average Insurance Revenue proxy (KSh millions)
L_pool   <- 0.005 * GEP_pool   # = 325m: modelled levy income per stylised member
D        <- 1.5 * L_pool       # = 487.5m: per-activation-event deductible
Cap_mult <- 10.0               # coverage limit multiplier per Appendix A.6

n        <- 8        # stylised founding member countries
USD_rate <- 130.0    # KSh per USD (fixed reporting conversion assumption, not a spot rate)

cat(sprintf("\nLognormal parameters:\n  sigma_ln = %.4f  [1.086]\n  mu_ln    = %.4f  [7.012]\n",
    sigma_ln, mu_ln))
cat(sprintf("Deductible D = %.1f m  (= 1.5 x L_pool = 1.5 x %.1f)\n", D, L_pool))
cat(sprintf("Coverage cap = %.1f m  (= %.0f x D) per activation event\n", Cap_mult*D, Cap_mult))


# ── SECTION 3: Simulation functions ──────────────────────────────────────────

# OCCURRENCE EXCESS-OF-LOSS: single-country annual aggregate recovery Y_i
#
# For each simulated year:
#   Draw N_i ~ Poisson(lam_i): number of activation events in country i.
#   For each event j = 1..N_i, draw X_ij ~ Lognormal(mu_ln, sigma_ln):
#     cumulative eligible resolution loss from that statutory management episode.
#   Apply deductible and cap PER EVENT (Appendix A.6: "per activation event"):
#     Y_ij = min( max(X_ij - D, 0),  cap_mult * D )
#   Annual aggregate recovery for country i:
#     Y_i = sum_j Y_ij
#
# This is an occurrence XL structure, NOT an aggregate stop-loss.
# It is consistent with Appendix A.6's per-activation-event coverage limit.
sim_Yi <- function(n_sims, lam_i, mu_ln, sigma_ln, D, cap_mult = 10) {
  sapply(rpois(n_sims, lam_i), function(k) {
    if (k == 0L) return(0)
    # Draw k event-level resolution losses (one per activation event)
    event_losses <- rlnorm(k, mu_ln, sigma_ln)
    # Apply deductible and cap separately to each activation event
    recoveries <- pmin(pmax(event_losses - D, 0), cap_mult * D)
    sum(recoveries)
  })
}

# Pool simulation with CORRECT common-shock model (occurrence XL)
# Z_0 ~ Pois(q * lambda): one draw shared across ALL countries each sim year.
# Z_i ~ Pois((1-q) * lambda): idiosyncratic per country.
# N_i = Z_i + Z_0  =>  E[N_i] = lambda (marginal intensity preserved).
# Common shock shares FREQUENCY only; each country draws independent severities.
# Recovery cap applied per activation event within each country (occurrence XL).
sim_pool_q <- function(n_sims, lam, q, mu_ln, sigma_ln, D, n_co, cap_mult = 10) {
  lam_shared <- q * lam
  lam_indiv  <- (1 - q) * lam
  Z0      <- rpois(n_sims, lam_shared)                        # shared shock events
  Z_indiv <- matrix(rpois(n_sims * n_co, lam_indiv), nrow = n_co)  # (n_co x n_sims)

  pool <- numeric(n_sims)
  for (i in seq_len(n_co)) {
    N_i <- Z0 + Z_indiv[i, ]
    pool <- pool + sapply(N_i, function(k) {
      if (k == 0L) return(0)
      event_losses <- rlnorm(k, mu_ln, sigma_ln)
      recoveries   <- pmin(pmax(event_losses - D, 0), cap_mult * D)
      sum(recoveries)
    })
  }
  pool
}


# ── SECTION 4: Baseline results ───────────────────────────────────────────────
cat("\n=== BASELINE MONTE CARLO (seed=2026, N=500,000) ===\n")
cat("Model: occurrence XL; D=487.5m; cap=10D=4,875m per activation event\n\n")

N_sim <- 500000
set.seed(2026)
Y_single <- sim_Yi(N_sim, lambda, mu_ln, sigma_ln, D, cap_mult = Cap_mult)

set.seed(2026)
Y_pool <- sim_pool_q(N_sim, lambda, q = 0, mu_ln, sigma_ln, D, n, cap_mult = Cap_mult)

E_Yi    <- mean(Y_single)
E_pool  <- mean(Y_pool) / USD_rate
SD_pool <- sd(Y_pool) / USD_rate
VaR_995  <- quantile(Y_pool, 0.995) / USD_rate
VaR_9975 <- quantile(Y_pool, 0.9975) / USD_rate
cap_suff <- mean(Y_pool / USD_rate <= 200) * 100

cat(sprintf("E[Y(i)]       = KSh %.1f m\n", E_Yi))
cat(sprintf("E[Y_pool]     = USD %.2f m\n", E_pool))
cat(sprintf("SD[Y_pool]    = USD %.2f m\n", SD_pool))
cat(sprintf("VaR(99.5%%)   = USD %.1f m\n", VaR_995))
cat(sprintf("VaR(99.75%%)  = USD %.1f m\n", VaR_9975))
cat(sprintf("Cap suff <=   = %.2f%%\n", cap_suff))


# ── SECTION 5: Premium derivation ─────────────────────────────────────────────
# Pure risk rate = E[Y_i] / GEP_pool, where E[Y_i] is the expected annual
# aggregate occurrence XL recovery for one stylised member.
# Premium denominator is pool-average GEP (KSh 65,000m); see Section 4.8.2.
cat("\n=== PREMIUM ===\n")
pure_rate   <- E_Yi / GEP_pool * 100          # as % of stylised GEP
loaded_rate <- pure_rate * 1.13               # 13% loading
premium_KSh <- loaded_rate / 100 * GEP_pool  # KSh millions
premium_USD <- premium_KSh / USD_rate * 1e6  # USD per year per member
cat(sprintf("Pure rate = %.3f%%  Loaded = %.3f%%  Premium = USD %s/year\n",
    pure_rate, loaded_rate, format(round(premium_USD), big.mark = ",")))


# ── SECTION 6: Sensitivity analysis ──────────────────────────────────────────
cat("\n=== SENSITIVITY ANALYSIS (N=500,000 each, seed=2026) ===\n")
cat("All scenarios use occurrence XL structure with per-event D and cap.\n\n")

# D=1.0xL sensitivity uses D_s = 1.0 * L_pool = 325m (corrected from 1,000m,
# which was Kenya's actual levy income, inconsistent with stylised GEP).

run_scen <- function(label, lam_s, mu_X_s, CV_s, D_s, n_s, q_s,
                     seed = 2026, N = 500000, cap_mult = Cap_mult) {
  sig_s <- sqrt(log(1 + CV_s^2))
  mln_s <- log(mu_X_s) - 0.5 * sig_s^2
  set.seed(seed)
  Yp      <- sim_pool_q(N, lam_s, q_s, mln_s, sig_s, D_s, n_s, cap_mult = cap_mult)
  var_995 <- quantile(Yp, 0.995) / USD_rate
  sol     <- mean(Yp / USD_rate <= 200) * 100
  flag    <- if (sol >= 99.5) "ABOVE" else "BELOW"
  cat(sprintf("  %-55s VaR=%5.0fm  Suff=%.1f%%  [%s]\n",
              label, var_995, sol, flag))
  invisible(list(var = var_995, suff = sol))
}
run_scen("lambda=0.10 (low instability)",                       0.10,   mu_X, CV_X, D,       n, 0)
run_scen("lambda=0.35 (baseline, seven events, q=0)",          lambda, mu_X, CV_X, D,       n, 0)
run_scen("lambda=0.30 (six-event register, q=0)",              0.30,   mu_X, CV_X, D,       n, 0)
run_scen("lambda=0.50 (crisis, doubled)",                       0.50,   mu_X, CV_X, D,       n, 0)
run_scen("Mean=3,000m (haircut sensitivity)",                    lambda, 3000, CV_X, D,       n, 0)
run_scen("CV=2.0 (heavier tail)",                               lambda, mu_X, 2.0,  D,       n, 0)
run_scen("D=1.0xL (reduced deductible; D=L_pool=325m)",         lambda, mu_X, CV_X, L_pool,  n, 0)
run_scen("q=0.20 (moderate common-shock)",                      lambda, mu_X, CV_X, D,       n, 0.20)
run_scen("q=0.40 (strong common-shock)",                        lambda, mu_X, CV_X, D,       n, 0.40)


# ── SECTION 7: Simulation-size sensitivity check ──────────────────────────────
# Compares VaR estimates at 200,000 and 500,000 iterations.
# Because sim_pool_q's random-number layout changes with N, this is a
# simulation-size sensitivity check, not a formal convergence proof.
cat("\n=== SIMULATION-SIZE SENSITIVITY CHECK ===\n")

set.seed(2026); Yp200 <- sim_pool_q(200000, lambda, 0, mu_ln, sigma_ln, D, n, cap_mult = Cap_mult)
set.seed(2026); Yp500 <- sim_pool_q(500000, lambda, 0, mu_ln, sigma_ln, D, n, cap_mult = Cap_mult)

v995_200  <- quantile(Yp200, 0.995)  / USD_rate
v995_500  <- quantile(Yp500, 0.995)  / USD_rate
v9975_200 <- quantile(Yp200, 0.9975) / USD_rate
v9975_500 <- quantile(Yp500, 0.9975) / USD_rate

cat(sprintf("VaR(99.5%%)  200k=%.1fm  500k=%.1fm  rel_err=%.2f%%\n",
    v995_200, v995_500, abs(v995_500 - v995_200) / v995_500 * 100))
cat(sprintf("VaR(99.75%%) 200k=%.1fm  500k=%.1fm  rel_err=%.2f%%\n",
    v9975_200, v9975_500, abs(v9975_500 - v9975_200) / v9975_500 * 100))


# ── SECTION 8: Diversification (Equations 6-7) ───────────────────────────────
# Theoretical CV formula (Equation 7) uses rho = pairwise loss correlation.
# Monte Carlo sensitivity uses q = common-shock intensity (Section 4.7).
# These are related constructions but are not interchangeable.
cat("\n=== DIVERSIFICATION ===\n")
CV_s <- sd(Y_single) / mean(Y_single)
cat(sprintf("CV(Y_single) = %.4f\n", CV_s))
for (n_t in c(4, 8, 12)) {
  cat(sprintf("  n=%2d, rho=0: CV_pool = %.4f (%.1f%% of single)\n",
      n_t, CV_s / sqrt(n_t), CV_s / sqrt(n_t) / CV_s * 100))
}
for (rho in c(0.20, 0.40)) {
  cv_p <- CV_s * sqrt((1 + (n - 1) * rho) / n)
  cat(sprintf("  n=%d, rho=%.2f: CV_pool = %.4f (%.1f%% of single)\n",
      n, rho, cv_p, cv_p / CV_s * 100))
}


# ── SECTION 9: Tail statistics (10 million simulated years) ──────────────────
# 500,000 iterations give too few tail observations to resolve exceedance
# probabilities below about 0.01%, so ES and exceedance probabilities in
# Table A3 of the paper come from this vectorised 10-million-year run.
# Same model as sim_pool_q (common-shock Poisson, occurrence XL), faster code.
tail_run <- function(label, lam_s, mu_X_s, CV_s, D_s, n_s, q_s,
                     Nsim = 1e7, batch = 1e6, seed = 2026, cap_mult = Cap_mult) {
  sig_s <- sqrt(log(1 + CV_s^2)); mln_s <- log(mu_X_s) - 0.5 * sig_s^2
  set.seed(seed)
  pool <- numeric(Nsim)
  for (b in seq_len(Nsim / batch)) {
    Z0  <- rpois(batch, q_s * lam_s)
    Ni  <- matrix(rpois(batch * n_s, (1 - q_s) * lam_s), nrow = batch) + Z0
    cnt <- rowSums(Ni)
    K   <- sum(cnt)
    pb  <- numeric(batch)
    if (K > 0) {
      yrs <- rep.int(seq_len(batch), cnt)
      rec <- pmin(pmax(rlnorm(K, mln_s, sig_s) - D_s, 0), cap_mult * D_s)
      rs  <- rowsum(rec, yrs, reorder = FALSE)
      pb[as.integer(rownames(rs))] <- rs[, 1]
    }
    pool[((b - 1) * batch + 1):(b * batch)] <- pb / USD_rate
  }
  v   <- quantile(pool, 0.995)
  ex  <- mean(pool > 200)
  cat(sprintf("  %-42s mean=%6.2f VaR99.5=%6.1f ES99.5=%6.1f exceed200=%.4f%%\n",
              label, mean(pool), v, mean(pool[pool >= v]), ex * 100))
  invisible(pool)
}
cat("\n=== TAIL STATISTICS (10,000,000 simulated years) ===\n")
tail_run("lambda=0.10",                      0.10,   mu_X, CV_X, D,      n, 0)
tail_run("lambda=0.110 [diagnostic, not in Table A3: lower 95% limit of the superseded six-event register]", 0.110, mu_X, CV_X, D,      n, 0)
tail_run("lambda=0.141 (lower 95% CI, seven events)", 0.141, mu_X, CV_X, D,    n, 0)
tail_run("lambda=0.15 [diagnostic, not in Table A3: p=0.50 thinning]",    0.15,   mu_X, CV_X, D,      n, 0)
tail_run("lambda=0.225 [diagnostic, not in Table A3: p=0.75 thinning]",   0.225,  mu_X, CV_X, D,      n, 0)
tail_run("lambda=0.35 (baseline, seven events)", lambda, mu_X, CV_X, D,     n, 0)
tail_run("lambda=0.30 (six-event register)",  0.30,   mu_X, CV_X, D,      n, 0)
tail_run("lambda=0.4235 (March 2026, general insurers only, 7+2 events)", 0.4235, mu_X, CV_X, D,    n, 0)
tail_run("lambda=0.4706 (March 2026 incl. one life insurer, 7+3 events; outside general-insurance scope)", 0.4706, mu_X, CV_X, D,    n, 0)
tail_run("lambda=0.50",                      0.50,   mu_X, CV_X, D,      n, 0)
tail_run("lambda=0.653 [diagnostic, not in Table A3: upper 95% limit of the superseded six-event register]",      0.653,  mu_X, CV_X, D,      n, 0)
tail_run("Mean=1,500m",                      lambda, 1500, CV_X, D,      n, 0)
tail_run("Mean=3,000m",                      lambda, 3000, CV_X, D,      n, 0)
tail_run("CV=1.0",                           lambda, mu_X, 1.0,  D,      n, 0)
tail_run("CV=1.2",                           lambda, mu_X, 1.2,  D,      n, 0)
tail_run("CV=2.0",                           lambda, mu_X, 2.0,  D,      n, 0)
tail_run("D=1.0xL",                          lambda, mu_X, CV_X, L_pool, n, 0)
tail_run("q=0.20",                           lambda, mu_X, CV_X, D,      n, 0.20)
tail_run("q=0.40",                           lambda, mu_X, CV_X, D,      n, 0.40)
tail_run("lambda=0.653, q=0.20 [diagnostic, not in Table A3: six-event upper limit]",             0.653,  mu_X, CV_X, D,      n, 0.20)
tail_run("lambda=0.653, q=0.40 [diagnostic, not in Table A3: six-event upper limit]",             0.653,  mu_X, CV_X, D,      n, 0.40)
tail_run("lambda=0.721 (upper 95% CI, seven events)", 0.721, mu_X, CV_X, D,    n, 0)
tail_run("lambda=0.721, q=0.20",             0.721,  mu_X, CV_X, D,      n, 0.20)
tail_run("lambda=0.721, q=0.40",             0.721,  mu_X, CV_X, D,      n, 0.40)

# ── SECTION 10: March 2026 scenario (two general-insurer failures; one life insurer is outside scope) and Kenya premium ─
cat("\n=== MARCH 2026 SCENARIO (Kenya, two general insurers, D = 1.5 x 0.5% x 2025 insurance revenue) ===\n")
GEP_K <- 221251.669                                # Kenya insurance revenue 2025 (Appendix 1), KSh m
D_K   <- 1.5 * GEP_K * 0.005                       # 1,659.388
lev   <- function(d) exp(mu_ln + sigma_ln^2 / 2) * (1 - pnorm((log(d) - mu_ln - sigma_ln^2) / sigma_ln)) -
                     d * (1 - pnorm((log(d) - mu_ln) / sigma_ln))   # E[(X-d)+]
ev_event <- lev(D_K) - lev(11 * D_K)
cat(sprintf("Plug-in: 2 x (2000 - D) = %.1f m KSh = USD %.2f m\n",
            2 * (2000 - D_K), 2 * (2000 - D_K) / USD_rate))
cat(sprintf("Expected per event = %.1f; two events = %.0f m KSh = USD %.1f m\n",
            ev_event, 2 * ev_event, 2 * ev_event / USD_rate))
set.seed(2026)
rec3 <- replicate(4e6, sum(pmin(pmax(rlnorm(2, mu_ln, sigma_ln) - D_K, 0), 10 * D_K))) / USD_rate
cat(sprintf("MC (4m trials): median=%.1f p95=%.1f p99=%.1f USD m; P(zero)=%.1f%%\n",
            median(rec3), quantile(rec3, 0.95), quantile(rec3, 0.99), mean(rec3 == 0) * 100))
cat("\n=== KENYA-SCALE LOADED PREMIUM ===\n")
prem_rate <- (E_Yi / (GEP_pool)) * 1.13
cat(sprintf("Loaded rate = %.4f%%; Kenya premium = KSh %.2f m = USD %.0f\n",
            prem_rate * 100, prem_rate * GEP_K, prem_rate * GEP_K / USD_rate * 1e6))

cat("\n=== SIMULATION COMPLETE ===\n")
cat("Model: occurrence XL (v2); D=487.5m; cap=10D=4,875m per activation event\n")
cat("All results reproducible: set.seed(2026), R >= 4.3\n")
cat("Source: IRA Kenya Annual Insurance Industry Statistics 2023, 2024 and 2025\n")
