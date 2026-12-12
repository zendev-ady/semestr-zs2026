# ------------------------------------------------------------------------------
# ŠABLONA: optimalizace portfolia s rozdělením in-sample / out-sample
# Poskládáno z Lecture_03_Script_01/02 a Lecture_04_Script_02 (M. Fičura).
# Měníš jen blok NASTAVENÍ. Zbytek je učitelův kód, jen přeskládaný,
# aby šel spustit odshora dolů bez úprav (bloky if (FALSE) jsou zapnuté).
# ------------------------------------------------------------------------------

# POZOR na pořadí: MASS a pracma PŘED tidyverse, jinak MASS::select přebije
# dplyr::select a select() hodí "unused arguments" (učitel je načítá stejně).
library(MASS)      # ginv
library(pracma)    # fmincon
library(tidyverse)
library(tidyquant)

# ============================== NASTAVENÍ =====================================
symbols <- c("SPY","EFA","LQD","HYG","VNQ","REM","GLD","TLT")
tStart  <- "1990-01-01"      # od kdy stahovat (skript pak najde společný start)
tEnd    <- "2026-10-31"      # do kdy
inEnd   <- "2023-12-31"      # poslední den in-sample (out-sample začíná potom)
rf      <- 0.03/12           # bezriziková sazba MĚSÍČNĚ (roční / 12)
wmaxD   <- 0.5               # horní mez vah pro omezenou tangency (1 = long-only)
# ==============================================================================

# 1) Stažení cen (Lecture_03_Script_02 ř. 36–47)
data <- tq_get(symbols, get = "stock.prices", from = tStart, to = tEnd)

startDate <- data %>%
  group_by(symbol) %>%
  summarize(date = min(date))
tStart <- max(startDate$date)          # společný začátek = nejmladší ETF
data2 <- data %>%
  filter(date >= tStart)

# 2) Denní log výnosy (ř. 50–57)
data2 <- data2 %>%
  group_by(symbol) %>%
  mutate(logprice = log(adjusted),
         return = logprice - lag(logprice, 1),
         return = ifelse(is.na(return), 0, return),
         returnS = exp(return) - 1,
         cumreturn = cumprod(1 + returnS),
         drawdown = (cumreturn / cummax(cumreturn)) - 1)

# 3) Měsíční výnosy: log se SČÍTAJÍ, pak převod na prosté (ř. 84–92)
mdata <- data2 %>%
  mutate(year = year(date),
         month = month(date)) %>%
  group_by(symbol, year, month) %>%
  summarize(date = max(date),
            return = sum(return),
            .groups = "drop") %>%
  mutate(returnS = exp(return) - 1)

# 4) Široká tabulka (řádky = měsíce, sloupce = ETF) a matice (ř. 114–124)
mreturns <- mdata %>%
  select(symbol, date, returnS) %>%
  spread(symbol, returnS) %>%
  select(date, all_of(symbols))

mreturnsIn  <- mreturns %>% filter(date <= as.Date(inEnd))
mreturnsOut <- mreturns %>% filter(date >  as.Date(inEnd))

ret    <- as.matrix(select(mreturns,   all_of(symbols)))   # celé období
retIn  <- as.matrix(select(mreturnsIn, all_of(symbols)))   # jen in-sample

# 5) Parametry JEN z in-sample (ř. 150–154)
mju    <- colMeans(retIn)
covmat <- cov(retIn)
sigma  <- diag(covmat)^(1/2)

# 6) Analytická portfolia (ř. 159–168)
n    <- length(mju)
w_ew <- rep(1/n, n)                                                   # A equal-weight
w_mv <- as.vector(ginv(covmat) %*% rep(1, n)) /
        sum(ginv(covmat) %*% rep(1, n))                               # B min-variance
w_ta <- as.vector(ginv(covmat) %*% (mju - rf)) /
        sum(ginv(covmat) %*% (mju - rf))                              # C tangency

# 7) Numerická tangency s omezením vah (ř. 177–203)
mysharpe <- function(w, mju, covmat, rf) {
  mw <- as.vector(t(w) %*% mju)
  sw <- as.vector((t(w) %*% covmat %*% w)^(1/2))
  (mw - rf) / sw
}
objective <- function(w) -mysharpe(w, mju, covmat, rf)

wmin <- numeric(n)                 # dolní mez 0  -> žádné shorty
wmax <- rep(wmaxD, n)              # horní mez    -> max. váha jednoho aktiva
Aeq  <- t(rep(1, n))               # součet vah = 1
beq  <- 1
opt  <- fmincon(w_ew, objective, Aeq = Aeq, beq = beq, lb = wmin, ub = wmax)
w_tc <- opt$par                                                       # D constrained

# 8) Tabulka vah
c_port <- c("A_Equal_Weight","B_Min_Variance","C_Tangency","D_Tangency_Constr")
W <- rbind(w_ew, w_mv, w_ta, w_tc)
colnames(W) <- symbols
rownames(W) <- c_port
print(round(W, 4))

# 9) Výnosy portfolií na celém období: matice výnosů %*% váhy (ř. 308–318)
mreturns_port <- as_tibble(ret %*% t(W))
names(mreturns_port) <- c_port
mreturns_port$date <- mreturns$date

mreturns_long <- mreturns_port %>%
  gather(strategy, returnS, -date)

# 10) Souhrn in-sample vs. out-sample (ř. 380–386)
summ <- function(df) {
  df %>%
    group_by(strategy) %>%
    summarize(mju = mean(returnS),
              sigma = sd(returnS),
              .groups = "drop") %>%
    mutate(sharpe = (mju - rf) / sigma,
           sharpe_pa = sharpe * sqrt(12),
           mju_pa = mju * 12,
           sigma_pa = sigma * sqrt(12))
}
cat("\n--- IN-SAMPLE ---\n");  print(summ(filter(mreturns_long, date <= as.Date(inEnd))))
cat("\n--- OUT-SAMPLE ---\n"); print(summ(filter(mreturns_long, date >  as.Date(inEnd))))

# 11) Graf kumulativních výnosů out-sample (ř. 362–373)
gOut <- mreturns_long %>%
  filter(date > as.Date(inEnd)) %>%
  group_by(strategy) %>%
  mutate(cumreturn = cumprod(1 + returnS)) %>%
  ggplot(aes(x = date, y = cumreturn, color = strategy)) +
  geom_line(size = 1) +
  labs(title = "Portfolios - Out-sample cumulative returns") +
  scale_y_continuous(labels = scales::percent)
print(gOut)
