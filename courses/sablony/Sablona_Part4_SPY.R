# ------------------------------------------------------------------------------
# ŠABLONA PART 4: SPY denně (Final_Test_Part4_Dataset.xlsx)
# 8031 dní, 1995-01-03 až 2026-11-30, bez NA.
# Poskládáno z L05_S01 (VaR, cVaR), L05_S02 (vlastní GARCH přes optim),
# L05_S03 (DCC-GARCH, VaR prognóza) + rugarch ugarchfit pro kontrolu.
# Výnosy jsou v DESETINNÝCH číslech (0.01 = 1 %), log výnosy.
# ------------------------------------------------------------------------------

library(tidyverse)
library(readxl)
library(xts)
library(rugarch)
library(rmgarch)

# ============================== NASTAVENÍ =====================================
fData  <- "Final_Test_Part4_Dataset.xlsx"
fDCC   <- "Final_Test_Part2_Dataset.xlsx"    # více aktiv pro DCC (7 ETF od 2005)
tStart <- "1995-01-01"                       # začátek vzorku
tOut   <- as.Date("2021-12-31")              # konec in-sample pro prognózu
p      <- c(0.90, 0.95, 0.99, 0.999)
nH     <- 252                                # horizont prognózy (dny)
dccSymbols <- c("SPY","TLT","GLD")           # aktiva v DCC portfoliu
wDCC   <- rep(1/3, 3)                        # váhy DCC portfolia
# ==============================================================================

# ------------------------------------------------------------------------------
# 1) DATA A VÝNOSY
# ------------------------------------------------------------------------------
prices <- read_xlsx(fData) %>% mutate(date = as.Date(date)) %>%
  filter(date >= as.Date(tStart)) %>% arrange(date) %>%
  mutate(logprice = log(adjusted),
         return = logprice - lag(logprice),
         return = ifelse(is.na(return), 0, return))
R <- prices$return
cat("Dní:", length(R), " od", format(min(prices$date)), "do", format(max(prices$date)), "\n")
cat("mju p.a.:", round(mean(R) * 252, 4), " sigma p.a.:", round(sd(R) * sqrt(252), 4), "\n")
cat("Šikmost:", round(mean((R - mean(R))^3) / sd(R)^3, 2),
    " Špičatost:", round(mean((R - mean(R))^4) / sd(R)^4, 2), "(normální = 3)\n")
print(prices %>% arrange(return) %>% select(date, return) %>% head(10))   # nejhorší dny

# ------------------------------------------------------------------------------
# 2) NEPODMÍNĚNÝ VaR a cVaR (L05_S01): normální + historický, horizonty
# ------------------------------------------------------------------------------
sigma <- sd(R)
q <- qnorm(p)
VaR  <- sigma * q                    # relativní, kladné číslo = ztráta
cVaR <- sigma * dnorm(q) / (1 - p)
h <- c(1, 5, 22, 252)
VaR_Table  <- as.data.frame(round(outer(sqrt(h), VaR), 4))
cVaR_Table <- as.data.frame(round(outer(sqrt(h), cVaR), 4))
colnames(VaR_Table) <- colnames(cVaR_Table) <- p
rownames(VaR_Table)  <- paste0("VaR(", c("1D","1W","1M","1Y"), ")")
rownames(cVaR_Table) <- paste0("cVaR(", c("1D","1W","1M","1Y"), ")")
print(VaR_Table); print(cVaR_Table)

VaR_hist  <- -quantile(R, 1 - p)
cVaR_hist <- sapply(p, function(a) -mean(R[R <= quantile(R, 1 - a)]))
print(round(rbind(VaR_norm = VaR, VaR_hist = VaR_hist, cVaR_norm = cVaR, cVaR_hist = cVaR_hist), 4))
cat("Podíl dní se ztrátou nad normálním VaR:\n")
print(round(sapply(seq_along(p), function(i) mean(R < -VaR[i])), 4))   # čekáme 1-p

# ------------------------------------------------------------------------------
# 3) VLASTNÍ GARCH(1,1) PŘES optim (L05_S02)
#    POZOR na značení učitele: V[j] = alpha + beta*R[j-1]^2 + gamma*V[j-1]
#    alpha = konstanta (omega), beta = ARCH, gamma = GARCH, perzistence = beta+gamma
# ------------------------------------------------------------------------------
mygarch <- function(R, b) {
  alpha <- b[1]; beta <- b[2]; gamma <- b[3]; V0 <- b[4]
  n <- length(R); V <- numeric(n); V[1] <- V0
  for (j in 2:n) V[j] <- alpha + beta * (R[j-1]^2) + gamma * V[j-1]
  V
}
mygarchLL <- function(R, b) sum(log(dnorm(R, 0, sqrt(mygarch(R, b)))))
mylogit    <- function(x) 1 / (1 + exp(-x))      # parametry drží v (0,1)
myinvlogit <- function(x) log(x / (1 - x))
objective  <- function(x) {
  LL <- mygarchLL(R, mylogit(x))
  if (is.na(LL) | is.infinite(LL)) LL <- -999999
  -LL
}
beta0 <- 0.45; gamma0 <- 0.5
b0 <- c(0.04 * (1 - beta0 - gamma0), beta0, gamma0, 0.01^2)   # jako ve skriptu
optRes <- optim(myinvlogit(b0), objective, method = "Nelder-Mead",
                control = list(maxit = 5000))
bn <- mylogit(optRes$par)
cat("konvergence (0 = OK):", optRes$convergence, "\n")
myres <- data.frame(alpha = bn[1], beta = bn[2], gamma = bn[3], V0 = bn[4],
                    persistence = bn[2] + bn[3],
                    LR_vol_pa = sqrt(bn[1] / (1 - bn[2] - bn[3]) * 252),
                    LL = -optRes$value)
print(signif(myres, 4))
V <- mygarch(R, bn)

# ------------------------------------------------------------------------------
# 4) TOTÉŽ PŘES rugarch (kontrola + standardní chyby)
# ------------------------------------------------------------------------------
Rx <- xts(R, order.by = prices$date)                 # rugarch chce xts / numeric
spec <- ugarchspec(variance.model = list(model = "sGARCH", garchOrder = c(1, 1)),
                   mean.model = list(armaOrder = c(0, 0), include.mean = FALSE),
                   distribution.model = "norm")
fit <- ugarchfit(spec, data = Rx, solver = "hybrid")
print(round(fit@fit$matcoef, 6))                     # omega, alpha1, beta1 + t-stat
cf <- coef(fit)
cat("perzistence alpha1+beta1:", round(cf["alpha1"] + cf["beta1"], 4),
    " dlouhodobá vol p.a.:", round(sqrt(cf["omega"] / (1 - cf["alpha1"] - cf["beta1"]) * 252), 4),
    " poločas šoku (dny):", round(log(0.5) / log(cf["alpha1"] + cf["beta1"]), 1), "\n")
# Studentovo t pro tlusté chvosty: distribution.model = "std" (pak i shape = stupně volnosti)

# ------------------------------------------------------------------------------
# 5) PODMÍNĚNÝ (DYNAMICKÝ) VaR + BACKTEST
#    sigma(fit)[t] je prognóza volatility na den t z informací do t-1
# ------------------------------------------------------------------------------
gv <- prices %>% select(date, return) %>%
  mutate(vol_my   = sqrt(V),
         vol_rug  = as.numeric(sigma(fit)),
         VaR95    = -vol_rug * qnorm(0.95),
         VaR99    = -vol_rug * qnorm(0.99),
         cVaR99   = -vol_rug * dnorm(qnorm(0.99)) / 0.01,
         VaR99c   = -sigma * qnorm(0.99),             # konstantní VaR pro srovnání
         exc99    = return < VaR99,
         exc99c   = return < VaR99c)
cat("Korelace vlastní vs rugarch vol:", round(cor(gv$vol_my, gv$vol_rug), 4), "\n")
bt <- gv %>% summarize(n = n(),
                       exc95 = mean(return < VaR95), exc99 = mean(exc99), exc99c = mean(exc99c))
print(bt)                                             # čekáme 0.05 a 0.01
print(binom.test(sum(gv$exc99), nrow(gv), 0.01))      # je počet překročení v pořádku?
# Shlukování překročení: konstantní VaR je překračován hlavně v krizích
print(gv %>% group_by(year = year(date)) %>%
        summarize(exc99 = sum(exc99), exc99c = sum(exc99c)) %>% filter(exc99c > 5))

print(gv %>% select(date, return, VaR99, VaR99c) %>% gather(series, value, -date) %>%
        ggplot(aes(date, value, color = series)) + geom_line() +
        scale_y_continuous(labels = scales::percent) +
        labs(title = "SPY returns vs. GARCH and constant 99% VaR", x = "", y = ""))
print(gv %>% transmute(date, abs_return = abs(return), GARCH_vol = vol_rug) %>%
        gather(series, value, -date) %>%
        ggplot(aes(date, value, color = series)) + geom_line() +
        labs(title = "Absolute returns vs. GARCH volatility", x = "", y = ""))

# ------------------------------------------------------------------------------
# 6) PROGNÓZA VOLATILITY A VaR NA nH DNÍ (odhad do tOut, pak srovnání)
# ------------------------------------------------------------------------------
fitIn <- ugarchfit(spec, data = Rx[index(Rx) <= tOut], solver = "hybrid")
fc <- ugarchforecast(fitIn, n.ahead = nH)
sig_f <- as.numeric(sigma(fc))                        # denní vol na 1..nH dní dopředu
VaR99_cum <- -sqrt(cumsum(sig_f^2)) * qnorm(0.99)     # kumulativní VaR (log výnos)
cat("1Y 99% VaR k", format(tOut), ": log", round(VaR99_cum[nH], 4),
    " prostý", round(exp(VaR99_cum[nH]) - 1, 4), "\n")
cat("Konstantní 1Y 99% VaR:", round(-sigma * sqrt(nH) * qnorm(0.99), 4), "\n")
out <- prices %>% filter(date > tOut) %>% slice(1:min(nH, n())) %>%
  mutate(cumret = cumsum(return), VaR99 = VaR99_cum[seq_len(n())])
print(out %>% select(date, cumret, VaR99) %>% gather(series, value, -date) %>%
        ggplot(aes(date, value, color = series)) + geom_line(linewidth = 1) +
        scale_y_continuous(labels = scales::percent) +
        labs(title = paste("Cumulative SPY return vs. GARCH 99% VaR forecast from", tOut)))

# ------------------------------------------------------------------------------
# 7) DCC-GARCH PRO PORTFOLIO VÍCE AKTIV (L05_S03)
# ------------------------------------------------------------------------------
pr <- read_xlsx(fDCC) %>% mutate(date = as.Date(date)) %>%
  filter(symbol %in% dccSymbols) %>%
  group_by(symbol) %>% arrange(date, .by_group = TRUE) %>%
  mutate(return = log(adjusted) - lag(log(adjusted)),
         return = ifelse(is.na(return), 0, return)) %>% ungroup()
wIn <- pr %>% filter(date <= tOut) %>% select(date, symbol, return) %>%
  spread(symbol, return) %>% select(date, all_of(dccSymbols))
X <- as.matrix(wIn[, dccSymbols])
data <- xts(X, order.by = wIn$date)

uspec <- multispec(replicate(ncol(data), ugarchspec(mean.model = list(armaOrder = c(0, 0)))))
multf <- multifit(uspec, data)
par <- as.data.frame(t(coef(multf))); rownames(par) <- dccSymbols
print(round(par, 6))                                  # mu, omega, alpha1, beta1 pro každé aktivum
dspec  <- dccspec(uspec = uspec, dccOrder = c(1, 1), distribution = "mvnorm")
fitDCC <- dccfit(dspec, data = data, fit = multf)
print(round(coef(fitDCC), 6))                         # [Joint]dcca1, dccb1 = dynamika korelací

# Historická podmíněná volatilita portfolia a 1denní VaR
H <- fitDCC@mfit$H                                    # pole n x n x T
SigmaH <- sapply(seq_len(dim(H)[3]), function(i) as.numeric(t(wDCC) %*% H[, , i] %*% wDCC))
dcc_hist <- tibble(date = wIn$date, PortfolioRet = as.vector(X %*% wDCC),
                   PortfolioVol = sqrt(SigmaH),
                   VaR99 = -PortfolioVol * qnorm(0.99))
cat("Překročení 1D 99% DCC VaR:", round(mean(dcc_hist$PortfolioRet < dcc_hist$VaR99), 4), "\n")

# Dynamické korelace
Rcor <- rcor(fitDCC)                                  # pole n x n x T
corr <- tibble(date = wIn$date)
for (i in 1:(length(dccSymbols) - 1)) for (j in (i + 1):length(dccSymbols))
  corr[[paste(dccSymbols[i], dccSymbols[j], sep = "-")]] <- Rcor[i, j, ]
print(summary(corr))
print(corr %>% gather(pair, rho, -date) %>% ggplot(aes(date, rho, color = pair)) +
        geom_line() + labs(title = "DCC-GARCH dynamic correlations", x = "", y = ""))

# Prognóza na nH dní a 1letý VaR
predDCC <- dccforecast(fitDCC, n.ahead = nH)
SigmaP <- sapply(1:nH, function(i) as.numeric(t(wDCC) %*% predDCC@mforecast$H[[1]][, , i] %*% wDCC))
VaR99_1Y <- sqrt(sum(SigmaP)) * qnorm(1 - 0.99)
cat("DCC 1Y 99% VaR: log", round(VaR99_1Y, 4), " prostý", round(exp(VaR99_1Y) - 1, 4), "\n")
cat("Konstantní kovariance 1Y 99% VaR:",
    round(sqrt(as.numeric(t(wDCC) %*% cov(X) %*% wDCC) * nH) * qnorm(0.01), 4), "\n")
