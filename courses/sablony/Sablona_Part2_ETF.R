# ------------------------------------------------------------------------------
# ŠABLONA PART 2: 7 ETF (Final_Test_Part2_Dataset.xlsx)
# SPY, IWM (akcie USA), EEM (rozvíjející se trhy), VNQ (nemovitosti),
# TLT (dlouhé státní dluhopisy), LQD (firemní dluhopisy), GLD (zlato).
# Denně, 2005-01-03 až 2026-11-30, 5512 dní na ETF, bez NA.
# Poskládáno z L03_S01/02 (optimalizace, frontier, CML), L03_S04 (CAPM)
# a slidů 03 s. 71-77 (CAPM mju a Sigma pro optimalizaci).
# ------------------------------------------------------------------------------

library(MASS)       # ginv  (PŘED tidyverse)
library(pracma)     # fmincon
library(tidyverse)
library(readxl)
library(broom)

# ============================== NASTAVENÍ =====================================
fData   <- "Final_Test_Part2_Dataset.xlsx"
symbols <- c("SPY","IWM","EEM","VNQ","TLT","LQD","GLD")   # pořadí / výběr ETF
mkt     <- "SPY"            # trh pro CAPM
inEnd   <- "2019-12-31"     # poslední den in-sample
rf      <- 0.03/12          # měsíčně
mjuM    <- 0.10/12          # očekávaný výnos trhu měsíčně (CAPM)
wminD   <- 0                # dolní mez vah (0 = bez shortů)
wmaxD   <- 0.5              # horní mez vah
# ==============================================================================

# ------------------------------------------------------------------------------
# 1) DATA, VÝNOSY, DRAWDOWN
# ------------------------------------------------------------------------------
data <- read_xlsx(fData) %>% mutate(date = as.Date(date)) %>%
  filter(symbol %in% symbols)
data %>% group_by(symbol) %>% summarize(n = n(), from = min(date), to = max(date))

tStart <- max((data %>% group_by(symbol) %>% summarize(d = min(date)))$d)  # společný start
data2 <- data %>%
  filter(date >= tStart) %>%
  group_by(symbol) %>%
  arrange(date, .by_group = TRUE) %>%
  mutate(logprice  = log(adjusted),
         return    = logprice - lag(logprice),
         return    = ifelse(is.na(return), 0, return),
         returnS   = exp(return) - 1,
         cumreturn = cumprod(1 + returnS),
         drawdown  = cumreturn / cummax(cumreturn) - 1) %>%
  ungroup()

# Souhrn z denních dat
print(data2 %>% group_by(symbol) %>%
        summarize(mju_pa = mean(return) * 252, sigma_pa = sd(return) * sqrt(252),
                  sharpe_pa = (mean(return) - rf * 12 / 252) / sd(return) * sqrt(252),
                  maxDD = min(drawdown), total = last(cumreturn) - 1) %>%
        arrange(desc(sharpe_pa)))

print(data2 %>% ggplot(aes(x = date, y = cumreturn, color = symbol)) +
        geom_line() + scale_y_continuous(labels = scales::percent, trans = "log10") +
        labs(title = "Cumulative returns (log scale)", x = "", y = ""))
print(data2 %>% ggplot(aes(x = date, y = drawdown, color = symbol)) +
        geom_line() + scale_y_continuous(labels = scales::percent) +
        labs(title = "Drawdowns", x = "", y = ""))

# Korelace denních výnosů
wd <- data2 %>% select(date, symbol, return) %>% spread(symbol, return)
print(round(cor(as.matrix(wd[, symbols])), 2))

# Měsíční prosté výnosy
mdata <- data2 %>%
  mutate(year = year(date), month = month(date)) %>%
  group_by(symbol, year, month) %>%
  summarize(date = max(date), return = sum(return), .groups = "drop") %>%
  mutate(returnS = exp(return) - 1)
mreturns <- mdata %>% select(date, symbol, returnS) %>% spread(symbol, returnS) %>%
  select(date, all_of(symbols))
ret   <- as.matrix(mreturns[, symbols])
isIn  <- mreturns$date <= as.Date(inEnd)
retIn <- ret[isIn, ]
cat("In-sample měsíců:", sum(isIn), " out-sample:", sum(!isIn), "\n")

# ------------------------------------------------------------------------------
# 2) OPTIMALIZACE A-D (+ long-only min-var), IN / OUT-SAMPLE
# ------------------------------------------------------------------------------
mysharpe <- function(w, mju, covmat, rf) {
  (as.vector(t(w) %*% mju) - rf) / as.vector(sqrt(t(w) %*% covmat %*% w))
}
optimize_all <- function(mju, covmat) {
  n <- length(mju); ew <- rep(1/n, n); Aeq <- t(rep(1, n))
  W <- rbind(
    A_EW         = ew,
    B_MinVar     = as.vector(ginv(covmat) %*% rep(1, n)) / sum(ginv(covmat) %*% rep(1, n)),
    C_Tangency   = as.vector(ginv(covmat) %*% (mju - rf)) / sum(ginv(covmat) %*% (mju - rf)),
    D_TangConstr = fmincon(ew, function(w) -mysharpe(w, mju, covmat, rf), Aeq = Aeq, beq = 1,
                           lb = rep(wminD, n), ub = rep(wmaxD, n))$par,
    E_MinVarLong = fmincon(ew, function(w) as.vector(t(w) %*% covmat %*% w), Aeq = Aeq, beq = 1,
                           lb = numeric(n), ub = rep(1, n))$par)
  colnames(W) <- names(mju)
  W
}
summ <- function(df) {
  df %>% group_by(strategy) %>%
    summarize(mju_pa = mean(returnS) * 12, sigma_pa = sd(returnS) * sqrt(12),
              sharpe_pa = (mean(returnS) - rf) / sd(returnS) * sqrt(12),
              maxDD = min(cumprod(1 + returnS) / cummax(cumprod(1 + returnS)) - 1),
              .groups = "drop") %>% arrange(desc(sharpe_pa))
}
evaluate <- function(W, label) {
  port <- as_tibble(ret %*% t(W)); port$date <- mreturns$date
  pl <- port %>% gather(strategy, returnS, -date)
  cat("\n=====", label, "=====\n"); print(round(W, 3))
  cat("--- IN-SAMPLE ---\n");  print(summ(filter(pl, date <= as.Date(inEnd))))
  cat("--- OUT-SAMPLE ---\n"); print(summ(filter(pl, date >  as.Date(inEnd))))
  print(pl %>% filter(date > as.Date(inEnd)) %>% group_by(strategy) %>%
          mutate(cumreturn = cumprod(1 + returnS)) %>%
          ggplot(aes(x = date, y = cumreturn, color = strategy)) + geom_line(linewidth = 1) +
          labs(title = paste("Out-of-sample cumulative returns -", label), x = "", y = "") +
          scale_y_continuous(labels = scales::percent))
  invisible(pl)
}

mju    <- colMeans(retIn)          # historické odhady JEN z in-sample
covmat <- cov(retIn)
W_hist <- optimize_all(mju, covmat)
pl_hist <- evaluate(W_hist, "historical mju and Sigma")

# Efficient frontier a CML (L03_S02 ř. 259-305), z in-sample odhadů
V1 <- rep(1, length(mju))
front <- map_dfr(1 * (1.1^(0:150)), function(lambda) {
  v <- (2*lambda - (V1 %*% ginv(covmat) %*% mju)) / (V1 %*% ginv(covmat) %*% V1)
  w <- (1/(2*lambda)) * ginv(covmat) %*% (mju + as.numeric(v) * V1)
  tibble(sigma = sqrt(as.vector(t(w) %*% covmat %*% w)), mju = as.vector(t(w) %*% mju))
})
wT  <- W_hist["C_Tangency", ]
mT  <- sum(wT * mju); sT <- sqrt(as.vector(t(wT) %*% covmat %*% wT))
cml <- tibble(sigma = seq(0, max(front$sigma), length.out = 50)) %>%
  mutate(mju = rf + sigma * (mT - rf) / sT)
assets <- tibble(symbol = symbols, sigma = sqrt(diag(covmat)), mju = mju)
print(ggplot() +
        geom_line(data = front, aes(sigma * sqrt(12), mju * 12), linewidth = 1) +
        geom_line(data = cml, aes(sigma * sqrt(12), mju * 12), linetype = 2, color = "red") +
        geom_point(data = assets, aes(sigma * sqrt(12), mju * 12)) +
        geom_text(data = assets, aes(sigma * sqrt(12), mju * 12, label = symbol), vjust = -0.6) +
        labs(title = "Efficient frontier and CML (in-sample, p.a.)", x = "sigma", y = "mju"))
cat("Tangency Sharpe p.a. (= sklon CML):", round((mT - rf) / sT * sqrt(12), 3), "\n")

# ------------------------------------------------------------------------------
# 3) CAPM: BETY ETF VŮČI SPY, SML, TEST
# ------------------------------------------------------------------------------
ret_m <- mdata %>% select(date, symbol, return = returnS) %>%
  left_join(mdata %>% filter(symbol == mkt) %>% select(date, mreturn = returnS), by = "date")

fit <- ret_m %>% filter(date <= as.Date(inEnd), symbol != mkt) %>%
  mutate(return = return - rf, mreturn = mreturn - rf) %>%
  nest(data = -symbol) %>%
  mutate(fit = map(data, ~ lm(return ~ mreturn, data = .x)),
         tidied = map(fit, tidy),
         r2 = map_dbl(fit, ~ summary(.x)$r.squared)) %>%
  select(symbol, tidied, r2) %>% unnest(tidied)
print(fit)   # estimate, std.error, statistic (t), p.value pro alfa i betu

CAPM <- fit %>% select(symbol, term, estimate) %>% spread(term, estimate)
names(CAPM) <- c("symbol", "alpha", "beta")
CAPM <- bind_rows(CAPM, tibble(symbol = mkt, alpha = 0, beta = 1)) %>%
  mutate(mju    = rf + (mjuM - rf) * beta,
         mjuH   = colMeans(retIn)[symbol],
         mjuOut = colMeans(ret[!isIn, ])[symbol]) %>%
  arrange(beta)
print(CAPM %>% mutate(across(c(alpha, mju, mjuH, mjuOut), ~ .x * 12)))   # p.a.
print(summary(lm(mjuH ~ mju, data = CAPM)))
print(summary(lm(mjuOut ~ mju, data = CAPM)))

# ------------------------------------------------------------------------------
# 4) OPTIMALIZACE S CAPM mju A Sigma (varianta B, slidy 03 s. 71-77)
# ------------------------------------------------------------------------------
CAPM <- CAPM %>% slice(match(symbols, symbol))          # stejné pořadí jako symbols!
betas  <- setNames(CAPM$beta, CAPM$symbol)
M_CAPM <- setNames(CAPM$mju,  CAPM$symbol)
mIn    <- retIn[, mkt]
res    <- sapply(symbols, function(s) retIn[, s] - rf - CAPM$alpha[CAPM$symbol == s] -
                   betas[s] * (mIn - rf))               # rezidua CAPM regrese
S_CAPM <- var(mIn) * (betas %*% t(betas)) + diag(apply(res, 2, var))
dimnames(S_CAPM) <- list(symbols, symbols)
W_capm <- optimize_all(M_CAPM, S_CAPM)
pl_capm <- evaluate(W_capm, "CAPM mju and Sigma")
