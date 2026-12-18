# ------------------------------------------------------------------------------
# ŠABLONA PART 1: 30 akcií DJIA (Final_Test_Part1_Dataset.xlsx)
# Data = info %>% tq_get() z tq_index("DOW"): symbol, company, sector, weight,
#        date, open ... adjusted. 30 akcií x 1989 dní, 2019-01-02 až 2026-11-30.
# Poskládáno z L03_S02 (optimalizace), L03_S04 (CAPM, BaB), L05_S01 (VaR).
# Měníš jen blok NASTAVENÍ. Části 2-5 jsou nezávislé: spouštěj jen tu, kterou
# zadání chce (Ctrl+Enter po blocích).
# ------------------------------------------------------------------------------

# MASS a pracma PŘED tidyverse (jinak MASS::select přebije dplyr::select)
library(MASS)       # ginv
library(pracma)     # fmincon
library(tidyverse)
library(readxl)
library(broom)      # tidy() pro regrese

# ============================== NASTAVENÍ =====================================
fData   <- "Final_Test_Part1_Dataset.xlsx"
fMarket <- "Final_Test_Part4_Dataset.xlsx"  # SPY jako trh pro CAPM (Part4 nebo Part2)
inEnd   <- "2023-12-31"   # poslední den in-sample
rf      <- 0.03/12        # bezriziková sazba MĚSÍČNĚ (roční / 12)
mjuM    <- 0.10/12        # očekávaný výnos trhu MĚSÍČNĚ (CAPM)
wmaxD   <- 0.10           # horní mez vah v omezené optimalizaci (n*wmax >= 1!)
nquant  <- 5              # počet kvantilů bety pro BaB
p       <- c(0.90, 0.95, 0.99, 0.999)   # hladiny VaR
# ==============================================================================

# ------------------------------------------------------------------------------
# 1) NAČTENÍ A KONTROLA DAT
# ------------------------------------------------------------------------------
prices <- read_xlsx(fData) %>% mutate(date = as.Date(date))   # dttm -> Date!
info   <- prices %>% distinct(symbol, company, sector, weight)  # 1 řádek na akcii
print(info, n = 30)
prices %>% count(symbol) %>% summarize(n_stocks = n(), min_n = min(n), max_n = max(n))
range(prices$date)

# Společný start (L05_S01): vyhodit akcie, které nemají data od prvního dne
minDate <- min(prices$date)
prices <- prices %>%
  group_by(symbol) %>%
  mutate(mindate = min(date)) %>%
  filter(mindate == minDate) %>%
  select(symbol, date, adjusted)

# Denní log výnosy (první den = 0 jako ve skriptech)
prices <- prices %>%
  group_by(symbol) %>%
  arrange(date, .by_group = TRUE) %>%
  mutate(logprice = log(adjusted),
         return = logprice - lag(logprice),
         return = ifelse(is.na(return), 0, return)) %>%
  ungroup()

# Měsíční prosté výnosy: log se SČÍTAJÍ, pak exp()-1
mdata <- prices %>%
  mutate(year = year(date), month = month(date)) %>%
  group_by(symbol, year, month) %>%
  summarize(date = max(date), return = sum(return), .groups = "drop") %>%
  mutate(returnS = exp(return) - 1)

symbols <- sort(unique(mdata$symbol))
mreturns <- mdata %>%
  select(date, symbol, returnS) %>%
  spread(symbol, returnS) %>%
  select(date, all_of(symbols))
mreturns <- mreturns[complete.cases(mreturns), ]

# Popisná statistika akcií (p.a.) + podle sektoru
stock_stats <- mdata %>%
  group_by(symbol) %>%
  summarize(mju_pa = mean(returnS) * 12,
            sigma_pa = sd(returnS) * sqrt(12),
            sharpe_pa = (mean(returnS) - rf) / sd(returnS) * sqrt(12)) %>%
  left_join(info, by = "symbol") %>%
  arrange(desc(sharpe_pa))
print(stock_stats, n = 30)
# Pozn.: sloupec sector je v datech všude "-" (tq_index ho nevyplnil), weight =
# váha akcie v ETF DIA (cenově vážený index): váhy indexu -> w_idx níže.
w_idx <- setNames(info$weight / sum(info$weight), info$symbol)

# ------------------------------------------------------------------------------
# 2) OPTIMALIZACE PORTFOLIA, IN-SAMPLE / OUT-SAMPLE (L03_S02, Sablona_01)
# ------------------------------------------------------------------------------
ret   <- as.matrix(select(mreturns, all_of(symbols)))
retIn <- as.matrix(select(filter(mreturns, date <= as.Date(inEnd)), all_of(symbols)))
cat("In-sample měsíců:", nrow(retIn), " celkem:", nrow(ret), "\n")

mju    <- colMeans(retIn)
covmat <- cov(retIn)
sigma  <- diag(covmat)^(1/2)
n      <- length(mju)

w_ew <- rep(1/n, n)                                                     # A
w_rp <- (1/sigma) / sum(1/sigma)                                        # risk parity
w_mv <- as.vector(ginv(covmat) %*% rep(1, n)) / sum(ginv(covmat) %*% rep(1, n))  # B
w_ta <- as.vector(ginv(covmat) %*% (mju - rf)) / sum(ginv(covmat) %*% (mju - rf)) # C

mysharpe <- function(w, mju, covmat, rf) {
  mw <- as.vector(t(w) %*% mju)
  sw <- as.vector((t(w) %*% covmat %*% w)^(1/2))
  (mw - rf) / sw
}
Aeq <- t(rep(1, n)); beq <- 1
# D: omezená tangency (0 <= w <= wmaxD)
w_tc <- fmincon(w_ew, function(w) -mysharpe(w, mju, covmat, rf),
                Aeq = Aeq, beq = beq, lb = numeric(n), ub = rep(wmaxD, n))$par
# E: long-only minimum variance
w_mvc <- fmincon(w_ew, function(w) as.vector(t(w) %*% covmat %*% w),
                 Aeq = Aeq, beq = beq, lb = numeric(n), ub = rep(1, n))$par

w_dia <- as.vector(w_idx[symbols])                                      # váhy indexu (DIA)
W <- rbind(w_ew, w_rp, w_mv, w_ta, w_tc, w_mvc, w_dia)
c_port <- c("A_EW", "RiskParity", "B_MinVar", "C_Tangency", "D_TangConstr", "E_MinVarLong", "DJIA_weights")
colnames(W) <- symbols; rownames(W) <- c_port
print(round(t(W), 3))
cat("Součty vah:", round(rowSums(W), 4), "\n")

# Výnosy portfolií za celé období
port <- as_tibble(ret %*% t(W)); names(port) <- c_port
port$date <- mreturns$date
port_long <- port %>% gather(strategy, returnS, -date)

summ <- function(df) {
  df %>% group_by(strategy) %>%
    summarize(mju_pa = mean(returnS) * 12, sigma_pa = sd(returnS) * sqrt(12),
              sharpe_pa = (mean(returnS) - rf) / sd(returnS) * sqrt(12),
              maxDD = min(cumprod(1 + returnS) / cummax(cumprod(1 + returnS)) - 1),
              total = prod(1 + returnS) - 1, .groups = "drop") %>%
    arrange(desc(sharpe_pa))
}
cat("\n--- IN-SAMPLE ---\n");  print(summ(filter(port_long, date <= as.Date(inEnd))))
cat("\n--- OUT-SAMPLE ---\n"); print(summ(filter(port_long, date >  as.Date(inEnd))))

gOut <- port_long %>%
  filter(date > as.Date(inEnd)) %>%
  group_by(strategy) %>%
  mutate(cumreturn = cumprod(1 + returnS)) %>%
  ggplot(aes(x = date, y = cumreturn, color = strategy)) +
  geom_line(linewidth = 1) +
  labs(title = "DJIA portfolios - out-of-sample cumulative returns", x = "", y = "") +
  scale_y_continuous(labels = scales::percent)
print(gOut)

# ------------------------------------------------------------------------------
# 3) CAPM: BETY, OČEKÁVANÉ VÝNOSY, TEST (L03_S04)
# ------------------------------------------------------------------------------
market <- read_xlsx(fMarket) %>% mutate(date = as.Date(date)) %>%
  filter(symbol == "SPY") %>% arrange(date) %>%
  mutate(mreturn = log(adjusted) - lag(log(adjusted)),
         mreturn = ifelse(is.na(mreturn), 0, mreturn)) %>%
  select(date, mreturn)

ret_m <- prices %>%
  left_join(market, by = "date") %>%
  mutate(year = year(date), month = month(date)) %>%
  group_by(symbol, year, month) %>%
  summarize(date = max(date), return = sum(return), mreturn = sum(mreturn),
            .groups = "drop") %>%
  mutate(return = exp(return) - 1, mreturn = exp(mreturn) - 1) %>%
  select(date, symbol, return, mreturn)
stopifnot(!any(is.na(ret_m$mreturn)))   # SPY musí pokrýt všechna data

fit <- ret_m %>%
  filter(date <= as.Date(inEnd)) %>%
  mutate(return = return - rf, mreturn = mreturn - rf) %>%      # nadvýnosy
  nest(data = -symbol) %>%
  mutate(fit = map(data, ~ lm(return ~ mreturn, data = .x)),
         tidied = map(fit, tidy),
         r2 = map_dbl(fit, ~ summary(.x)$r.squared)) %>%
  select(symbol, tidied, r2) %>% unnest(tidied)

CAPM <- fit %>% select(symbol, term, estimate) %>% spread(term, estimate)
names(CAPM) <- c("symbol", "alpha", "beta")
CAPM <- CAPM %>%
  left_join(fit %>% filter(term == "mreturn") %>% select(symbol, t_beta = statistic, r2),
            by = "symbol") %>%
  mutate(mju = rf + (mjuM - rf) * beta,                            # SML
         mjuH = colMeans(retIn)[symbol],                           # in-sample průměr
         mjuOut = colMeans(ret[mreturns$date > as.Date(inEnd), , drop = FALSE])[symbol]) %>%
  arrange(beta)
print(CAPM %>% mutate(across(c(alpha, mju, mjuH, mjuOut), ~ .x * 12)), n = 30)  # p.a.

check1 <- lm(mjuH ~ mju, data = CAPM);   print(summary(check1))   # in-sample
check2 <- lm(mjuOut ~ mju, data = CAPM); print(summary(check2))   # out-sample

print(CAPM %>% ggplot(aes(x = reorder(symbol, beta), y = beta)) +
        geom_col() + coord_flip() + labs(title = "CAPM betas (in-sample)", x = ""))
print(CAPM %>% ggplot(aes(x = beta, y = mjuOut * 12)) + geom_point() +
        geom_smooth(method = "lm", se = FALSE) +
        labs(title = "Out-of-sample average return p.a. vs. beta"))

# ------------------------------------------------------------------------------
# 4) BETTING-AGAINST-BETA (L03_S04 ř. 257-345)
# ------------------------------------------------------------------------------
CAPMq <- CAPM %>%
  mutate(rbeta = (rank(beta) - min(rank(beta))) / max(rank(beta)),
         qbeta = ceiling((rbeta + 1e-6) * nquant))
print(CAPMq %>% group_by(qbeta) %>% summarize(n = n(), avgbeta = mean(beta),
                                              stocks = paste(symbol, collapse = " ")))
ret2 <- ret_m %>% left_join(select(CAPMq, symbol, qbeta, beta), by = "symbol")
bab <- ret2 %>% filter(qbeta == 1) %>% group_by(date) %>%
  summarize(return_long = mean(return), beta_long = mean(beta), mreturn = mean(mreturn)) %>%
  left_join(ret2 %>% filter(qbeta == nquant) %>% group_by(date) %>%
              summarize(return_short = mean(return), beta_short = mean(beta)), by = "date") %>%
  mutate(weight_short = beta_long / (beta_short - beta_long),
         weight_long  = 1 + weight_short,
         bab_return   = weight_long * return_long - weight_short * return_short,
         bab_beta     = weight_long * beta_long - weight_short * beta_short,   # = 0
         ew_strat     = 0.5 * bab_return + 0.5 * mreturn)
bab_long <- bab %>% select(date, mreturn, bab_return, ew_strat) %>%
  gather(strategy, returnS, -date)
cat("\n--- BaB IN-SAMPLE ---\n");  print(summ(filter(bab_long, date <= as.Date(inEnd))))
cat("\n--- BaB OUT-SAMPLE ---\n"); print(summ(filter(bab_long, date >  as.Date(inEnd))))
print(bab_long %>% filter(date > as.Date(inEnd)) %>% group_by(strategy) %>%
        mutate(cumreturn = cumprod(1 + returnS)) %>%
        ggplot(aes(x = date, y = cumreturn, color = strategy)) + geom_line(linewidth = 1) +
        labs(title = "BaB - out-of-sample cumulative returns"))

# ------------------------------------------------------------------------------
# 5) VaR A cVaR PORTFOLIA (L05_S01): denní log výnosy, normální rozdělení
# ------------------------------------------------------------------------------
wprices <- prices %>% select(date, symbol, return) %>% spread(symbol, return)
X <- as.matrix(wprices[, symbols])
S <- cov(X)
w <- rep(1/ncol(X), ncol(X))           # <- váhy portfolia (EW; nebo w_tc, w_mv...)
sigmaD <- as.vector(sqrt(t(w) %*% S %*% w))
q <- qnorm(p)
VaR  <- sigmaD * q                      # relativní VaR (kladné číslo = ztráta)
cVaR <- sigmaD * dnorm(q) / (1 - p)
h <- c(1, 5, 22, 252)                   # den, týden, měsíc, rok
VaR_Table  <- as.data.frame(round(outer(sqrt(h), VaR), 4))
cVaR_Table <- as.data.frame(round(outer(sqrt(h), cVaR), 4))
colnames(VaR_Table) <- colnames(cVaR_Table) <- p
rownames(VaR_Table)  <- c("VaR(1D)", "VaR(1W)", "VaR(1M)", "VaR(1Y)")
rownames(cVaR_Table) <- c("cVaR(1D)", "cVaR(1W)", "cVaR(1M)", "cVaR(1Y)")
print(VaR_Table); print(cVaR_Table)

# Historický VaR (bez předpokladu normality) pro srovnání
rp <- as.vector(X %*% w)
VaR_hist  <- -quantile(rp, 1 - p)
cVaR_hist <- sapply(p, function(a) -mean(rp[rp <= quantile(rp, 1 - a)]))
print(round(rbind(VaR_norm = VaR, VaR_hist = VaR_hist,
                  cVaR_norm = cVaR, cVaR_hist = cVaR_hist), 4))
cat("Šikmost:", round(mean((rp - mean(rp))^3) / sd(rp)^3, 2),
    " Špičatost:", round(mean((rp - mean(rp))^4) / sd(rp)^4, 2), "(normální = 3)\n")
# Kolikrát denní ztráta překročila VaR (normální 99 % -> čekáme 1 % dní)
cat("Překročení 99% VaR:", mean(rp < -VaR[p == 0.99]), "\n")
