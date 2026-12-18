# ------------------------------------------------------------------------------
# ŠABLONA PART 3: Fama-French (Final_Test_Part3_DatasetA/B.xlsx)
# A = "Portfolios Formed on Residual Variance" (frenchdata, 1. tabulka = value
#     weighted, měsíčně): Lo 20 .. Hi 20 (kvintily), Lo 10, Dec 2 .. Dec 9, Hi 10.
#     Jsou to CELKOVÉ výnosy (ne nadvýnosy) -> odečti RF.
# B = Fama/French 5 Factors (2x3) + Mom: Mkt_RF, SMB, HML, RMW, CMA, RF, Mom.
# Obojí měsíčně 1963-07 až 2026-10 (760 měsíců), UŽ V DESETINNÝCH ČÍSLECH
# (nedělit 100!), datum = 1. den měsíce.
# Poskládáno z L04_S01 (faktory, kumulace, dekády, faktor z decilů ř. 183-205)
# a L04_S02 (regrese, faktorový model mju a Sigma, Fama-MacBeth).
# ------------------------------------------------------------------------------

library(MASS)
library(pracma)
library(tidyverse)
library(readxl)
library(broom)

# ============================== NASTAVENÍ =====================================
fA       <- "Final_Test_Part3_DatasetA.xlsx"
fB       <- "Final_Test_Part3_DatasetB.xlsx"
sYear    <- 1999                 # poslední rok in-sample
cFactors <- c("Mkt_RF","SMB","HML","RMW","CMA","Mom")   # faktory v modelu
cPorts   <- c("Lo_10", paste0("Dec_", 2:9), "Hi_10")    # testovaná portfolia
yBreak   <- 2000                 # rok pro srovnání "před / po"
# ==============================================================================

# ------------------------------------------------------------------------------
# 1) NAČTENÍ, SPOJENÍ, KONTROLA
# ------------------------------------------------------------------------------
A <- read_xlsx(fA) %>% mutate(date = as.Date(date))
B <- read_xlsx(fB) %>% mutate(date = as.Date(date))
names(A) <- gsub(" ", "_", names(A))         # "Lo 10" -> "Lo_10" (jinak `backticky`)
summary(B)                                    # hodnoty kolem 0.01 = desetinná čísla

# Faktor z krajních decilů (L04_S01 ř. 199): low minus high residual variance
A <- A %>% mutate(resvar = Lo_10 - Hi_10)

df <- A %>% inner_join(B, by = "date")
stopifnot(nrow(df) == nrow(A), !any(is.na(df)))
range(df$date)

# ------------------------------------------------------------------------------
# 2) KUMULATIVNÍ VÝNOSY, ROČNÍ STATISTIKY, DEKÁDY (L04_S01)
# ------------------------------------------------------------------------------
# Faktory jsou long-short výnosy; Mkt_RF + RF = výnos trhu
lf <- df %>% mutate(Mkt = Mkt_RF + RF) %>%
  select(date, all_of(c(cFactors, "resvar", "Lo_10", "Hi_10", "Mkt"))) %>%
  gather(factor, return, -date) %>%
  group_by(factor) %>% mutate(cumret = cumprod(1 + return)) %>% ungroup()

print(lf %>% ggplot(aes(date, cumret, color = factor)) + geom_line() +
        scale_y_continuous(labels = scales::percent, trans = "log10") +
        labs(title = "Cumulative returns (log scale)", x = "", y = ""))

stats <- function(d) d %>% group_by(factor) %>%
  summarize(mju_pa = mean(return) * 12, sigma_pa = sd(return) * sqrt(12),
            sharpe_pa = mean(return) / sd(return) * sqrt(12),
            t_mean = mean(return) / (sd(return) / sqrt(n())), .groups = "drop")
cat("\n--- celé období ---\n"); print(stats(lf))
cat("\n--- před", yBreak, "---\n"); print(stats(filter(lf, year(date) <  yBreak)))
cat("\n--- od",   yBreak, "---\n"); print(stats(filter(lf, year(date) >= yBreak)))

dec <- lf %>% mutate(decade = floor(year(date) / 10) * 10) %>%
  group_by(factor, decade) %>%
  summarize(return = exp(sum(log(1 + return))) - 1, .groups = "drop")
print(dec %>% filter(factor %in% c(cFactors, "resvar")) %>%
        ggplot(aes(as.character(decade), return, fill = factor)) +
        geom_col(position = "dodge") + scale_y_continuous(labels = scales::percent) +
        labs(title = "Factor returns by decade", x = "decade", y = ""))

# Průměrný výnos a volatilita decilů: je vidět anomálie nízké volatility?
long_p <- df %>% select(date, RF, all_of(cPorts)) %>%
  gather(portfolio, return, -date, -RF) %>%
  mutate(portfolio = factor(portfolio, levels = cPorts), exc = return - RF)
print(long_p %>% group_by(portfolio) %>%
        summarize(mju_pa = mean(return) * 12, sigma_pa = sd(return) * sqrt(12),
                  sharpe_pa = mean(exc) / sd(exc) * sqrt(12)))

# ------------------------------------------------------------------------------
# 3) ČASOVÉ REGRESE: CAPM a FF5+Mom pro každé portfolio
# ------------------------------------------------------------------------------
run_reg <- function(d, factors) {
  form <- as.formula(paste("exc ~", paste(factors, collapse = " + ")))
  d %>% nest(data = -portfolio) %>%
    mutate(fit = map(data, ~ lm(form, data = .x)),
           tidied = map(fit, tidy),
           r2 = map_dbl(fit, ~ summary(.x)$r.squared)) %>%
    select(portfolio, tidied, r2) %>% unnest(tidied)
}
regdata <- long_p %>% left_join(B %>% select(date, all_of(cFactors)), by = "date")

# Long-short resvar jako "portfolio" (už je to rozdíl dvou výnosů -> RF neodečítat)
regdata <- bind_rows(regdata,
                     df %>% transmute(date, portfolio = "resvar", exc = resvar) %>%
                       left_join(B %>% select(date, all_of(cFactors)), by = "date"))

fitCAPM <- run_reg(regdata, "Mkt_RF")
fitFF   <- run_reg(regdata, cFactors)

tab <- function(fit) fit %>%
  select(portfolio, term, estimate, statistic, r2) %>%
  mutate(term = ifelse(term == "(Intercept)", "alpha", term)) %>%
  pivot_wider(names_from = term, values_from = c(estimate, statistic)) %>%
  mutate(alpha_pa = estimate_alpha * 12)
cat("\n--- CAPM ---\n");    print(tab(fitCAPM), width = 200)
cat("\n--- FF5+Mom ---\n"); print(tab(fitFF),   width = 200)

# Alfy podle decilu: CAPM vs FF5+Mom
alphas <- bind_rows(fitCAPM %>% mutate(model = "CAPM"), fitFF %>% mutate(model = "FF5+Mom")) %>%
  filter(term == "(Intercept)", portfolio != "resvar") %>%
  mutate(portfolio = factor(portfolio, levels = cPorts))
print(alphas %>% ggplot(aes(portfolio, estimate * 12, fill = model)) +
        geom_col(position = "dodge") + scale_y_continuous(labels = scales::percent) +
        labs(title = "Alpha p.a. by residual-variance decile", x = "", y = "alpha p.a."))

# Stejné regrese jen na in-sample / out-sample (stabilita alf)
cat("\n--- FF5+Mom in-sample ---\n")
print(tab(run_reg(filter(regdata, year(date) <= sYear), cFactors)) %>%
        select(portfolio, alpha_pa, statistic_alpha, r2))
cat("\n--- FF5+Mom out-sample ---\n")
print(tab(run_reg(filter(regdata, year(date) >  sYear), cFactors)) %>%
        select(portfolio, alpha_pa, statistic_alpha, r2))

# ------------------------------------------------------------------------------
# 4) FAKTOROVÝ MODEL mju A Sigma, TEST NA OUT-SAMPLE, OPTIMALIZACE (L04_S02)
# ------------------------------------------------------------------------------
inD  <- regdata %>% filter(portfolio != "resvar", year(date) <= sYear)
fitIn <- run_reg(inD, cFactors)
phi <- fitIn %>% select(portfolio, term, estimate) %>% spread(term, estimate) %>%
  slice(match(cPorts, portfolio))
B_  <- as.matrix(phi[, cFactors])                       # bety (řádky = portfolia)
alpha <- phi$`(Intercept)`
FIn <- as.matrix(filter(B, year(date) <= sYear)[, cFactors])
FM  <- colMeans(FIn)                                    # faktorové prémie (in-sample!)
SF  <- cov(FIn)
rfM <- mean(filter(B, year(date) <= sYear)$RF)

M_Model  <- rfM + as.vector(B_ %*% FM)                  # čistý FF model (bez alf)
M_ModelA <- rfM + alpha + as.vector(B_ %*% FM)          # s alfami (= historický průměr)
resIn <- inD %>% nest(data = -portfolio) %>%
  mutate(res = map(data, ~ residuals(lm(as.formula(paste("exc ~", paste(cFactors, collapse = "+"))),
                                        data = .x)))) %>%
  slice(match(cPorts, portfolio))
SR <- diag(sapply(resIn$res, var))
S_Model <- B_ %*% SF %*% t(B_) + SR                      # Sigma = B Sigma_F B' + D
dimnames(S_Model) <- list(cPorts, cPorts)

wide <- df %>% select(date, all_of(cPorts))
retOut <- as.matrix(filter(wide, year(date) > sYear)[, cPorts])
retIn  <- as.matrix(filter(wide, year(date) <= sYear)[, cPorts])
cmp <- tibble(portfolio = cPorts, M_Model = M_Model * 12,
              mjuIn = colMeans(retIn) * 12, mjuOut = colMeans(retOut) * 12)
print(cmp)
print(summary(lm(mjuOut ~ M_Model, data = cmp)))        # vysvětlí model out-sample průměry?

# Tangency z faktorového modelu (long-only) vs equal weight, out-sample
n <- length(cPorts); ew <- rep(1/n, n)
mysharpe <- function(w, mju, covmat, rf) (sum(w * mju) - rf) / sqrt(as.vector(t(w) %*% covmat %*% w))
w_ff <- fmincon(ew, function(w) -mysharpe(w, M_Model, S_Model, rfM),
                Aeq = t(rep(1, n)), beq = 1, lb = numeric(n), ub = rep(1, n))$par
w_hist <- fmincon(ew, function(w) -mysharpe(w, colMeans(retIn), cov(retIn), rfM),
                  Aeq = t(rep(1, n)), beq = 1, lb = numeric(n), ub = rep(1, n))$par
W <- rbind(EW = ew, Tang_FF = w_ff, Tang_Hist = w_hist); colnames(W) <- cPorts
print(round(W, 3))
rfOut <- mean(filter(B, year(date) > sYear)$RF)
pOut <- retOut %*% t(W)
print(round(rbind(mju_pa = colMeans(pOut) * 12, sigma_pa = apply(pOut, 2, sd) * sqrt(12),
                  sharpe_pa = (colMeans(pOut) - rfOut) / apply(pOut, 2, sd) * sqrt(12)), 4))

# ------------------------------------------------------------------------------
# 5) FAMA-MACBETH (průřez): jsou bety oceněné? (L04_S02 ř. 416-431, opravené)
# ------------------------------------------------------------------------------
fmb_in  <- lm(colMeans(retIn - rfM) ~ B_);  print(summary(fmb_in))
fmb_out <- lm(colMeans(retOut - rfOut) ~ B_); print(summary(fmb_out))
# Pozn.: 10 portfolií a 6 faktorů = 3 stupně volnosti, výsledek je jen ilustrační.
