# -----------------------------------------------------------------------
# FAMA-FRENCH MODEL
# -----------------------------------------------------------------------

# Set working directory
setwd("E:/Users/Ficura/Documents/R/Case_Studies_Lectures_2024")

# Load libraries
library(e1071)
library(MASS)
library(glmnet)
library(tidyverse)
library(readxl)
library(writexl)
library(tidyquant)
library(broom)
library(pracma)
library(frenchdata)

# -----------------------------------------------------------------------
# FAMA-FRENCH LIBRARY DATA DOWNLOAD
# -----------------------------------------------------------------------

# French library datasets
data_sets <- get_french_data_list()
print(data_sets)
#View(data_sets$files_list)

# Load factors (daily)
ff_5_factors <- download_french_data("Fama/French 5 Factors (2x3)")
mom_factors <- download_french_data("Momentum Factor (Mom)")
strev_factors <- download_french_data("Short-Term Reversal Factor (ST Rev)")
ltrev_factors <- download_french_data("Long-Term Reversal Factor (LT Rev)")

# Extract factors
factors_ff5 <- ff_5_factors$subsets$data[[1]]
factors_mom <- mom_factors$subsets$data[[1]]
factors_strev <- strev_factors$subsets$data[[1]]
factors_ltrev <- ltrev_factors$subsets$data[[1]]

# Join factors from different datasets
factors <- factors_ff5 %>%
  left_join(factors_mom,by="date") %>%
  left_join(factors_strev,by="date") %>%
  left_join(factors_ltrev,by="date")

# Convert returns to percent
as_percent = function(x) {x/100}
factors2 <- factors %>%
  mutate_at(vars(-date),as_percent)

# Convert date to date format
# Note: We artificially use the first day although the observation is EOM
factors2 <- factors2 %>%
  mutate(date = as.Date(paste0(as.character(date), '01'), format='%Y%m%d'),
         year = year(date),
         month = month(date)) %>%
  relocate(year,.after=date) %>%
  relocate(month,.after=year)

# Rename the Mkt-RF factor
factors2 <- factors2 %>%
  rename(Mkt_RF = c("Mkt-RF"))

# -----------------------------------------------------------------------
# DOWNLOAD STOCK DATA
# -----------------------------------------------------------------------

# Get DJIA components
info <- tq_index("DOW")

# Remove erronous row
info <- filter(info, company != "US DOLLAR")

# Settings:
tStart <- "2000-01-01"
tEnd   <- today()

# Load DJIA stock prices (+ include info about each stock)
prices <- info %>% tq_get(get = "stock.prices", from = tStart, to = tEnd)

#info <- read_excel('SP100_Tickers.xlsx')
#tickers <- info$Symbol
#prices <- tq_get(tickers,
#                 from = tStart,
#                 to = tEnd,
#                 get = "stock.prices")

# Remove stocks that were not available since the first day of the sample
minDate <- min(prices$date)
prices2 <- prices %>%
  group_by(symbol) %>%
  mutate(mindate = min(date)) %>%
  filter(mindate==minDate)

# Calculate number of remaining stocks
length(unique(prices2$symbol))

# Compute daily log-returns
prices2 <- prices2 %>%
  group_by(symbol) %>%
  mutate(logprice = log(adjusted),
         return = logprice - lag(logprice),
         return = ifelse(is.na(return),0,return))

# Convert to monthly frequency and transform to simple returns
prices3 <- prices2 %>%
  mutate(year = year(date),
         month = month(date)) %>%
  group_by(symbol,year,month) %>%
  summarize(date = max(date),
            return = sum(return)) %>%
  ungroup() %>%
  mutate(return = exp(return)-1)

# -----------------------------------------------------------------------
# JOIN FACTORS TO THE STOCK DATASET
# -----------------------------------------------------------------------

# Select in-sample
sYear <- 2018

# Temporary factor dataset
temp <- factors2 %>%
  select(-date)

# Join the datasets
prices4 <- prices3 %>%
  left_join(temp,by=c("year","month"))

# Fill the missing values
prices4 <- prices4 %>%
  fill(.direction = c("down"))

# Convert to wide format
wprices <- prices4 %>%
  spread(symbol,return)

# Select in-sample
wpricesIn <- filter(wprices, year(date) <= sYear)

# -----------------------------------------------------------------------
# CALCULATE VECTOR OF EXPECTED RETURNS - FACTOR MODEL
# -----------------------------------------------------------------------

# Select factor names
cFactors <- variable.names(factors2)
cFactors <- cFactors[cFactors!="RF"]
cFactors <- cFactors[cFactors!="date"]
cFactors <- cFactors[cFactors!="month"]
cFactors <- cFactors[cFactors!="year"]
cFactors <- cFactors[cFactors!="ST_Rev"]
cFactors <- cFactors[cFactors!="LT_Rev"]
cFactors

# Write regression formula
form <- paste0("exc_return ~ ")
i <- 1
for (cf in cFactors) {
  if (i==1) {
    form <- paste0(form, cf)  
    i <- 0
  } else {
    form <- paste0(form, " + ", cf) 
  }
}
print(form)

# Estimate factor models
fit <- prices4 %>%
  group_by(symbol) %>%
  filter(year(date) <= sYear) %>%
  mutate(exc_return = return - RF) %>%
  select(all_of(c("symbol","date","exc_return",cFactors))) %>%
  nest(data = -symbol) %>% 
  mutate(
    fit = map(data, ~ lm(as.formula(form), data = .x)),
    tidied = map(fit, tidy)
  )

# Extract results
fit <- fit %>% 
  select(symbol,tidied) %>% 
  unnest(tidied)

# Convert into a wide format
coefs <- fit %>%
  select(symbol,term,estimate) %>%
  spread(term, estimate) %>%
  select(all_of(c("symbol","(Intercept)",cFactors)))

# Compute in-sample factor returns (use whole history until sYear)
freturns<- wpricesIn %>%
  select(all_of(cFactors))

# Compute historical factor returns (use whole history until sYear)
freturnsHist <- factors2 %>%
  select(all_of(cFactors))

# Convert to matrix
FX <- as.matrix(freturns)
FXA <- as.matrix(freturnsHist)

# Historical factor returns
FM <- colMeans(FXA)
FM

# Factor sensitivities in matrix form
phi <- as.matrix(coefs[,-1])
row.names(phi) <- coefs$symbol

# Vector of expected returns
rf <- 0.01/12
M_Model <- as.vector(phi  %*% c(1,FM))
M_Model <- rf + as.vector(phi[,-1]  %*% FM)
M_Model <- phi[,1] + as.vector(phi[,-1]  %*% FM) # Keeping the alphas
names(M_Model) <- coefs$symbol
M_Model

# -----------------------------------------------------------------------
# CALCULATE THE COVARIANCE MATRIX OF RETURNS
# -----------------------------------------------------------------------

# Compute factor correlation and covariance matrix
RF <- cor(FXA) # Correlation matrix of factor returns
SF <- cov(FXA) # Covariance matrix of factor returns
RF

# Select stock symbols in the correct order
symbols <- rownames(phi)
symbols

# Convert stock returns into a matrix
XF <- as.matrix(select(wprices,all_of(symbols)))
X <- as.matrix(select(wpricesIn,all_of(symbols)))
colnames(X)

# Covariance matrix of returns (for illustration)
R <- cor(X)
S <- cov(X)

# Compute correlation and covariance matrix of residuals
X_Pred <- (cbind(1,FX) %*% t(phi))
X_Res <- X - X_Pred
RR <- cor(X_Res)   # Correlation matrix of residuals
SR <- cov(X_Res)   # Covariance matrix of residuals

# Compare correlation matrix of returns vs. residuals
R[1:7,1:7]
RR[1:7,1:7]

# Compute covariance matrix of stock returns
S_Model <- phi[,-1] %*% SF %*% t(phi[,-1]) + diag(diag(SR))

# -----------------------------------------------------------------------
# PORTFOLIO OPTIMIZATION
# -----------------------------------------------------------------------

# Select final parameters
M <- M_Model
S <- S_Model

# Rename the parameters (for consistency with the other codes)
mju <- M
covmat <- S

# ***************************************************
# PORTFOLIO A: EQUALLY WEIGHTED PORTFOLIO
# ***************************************************

# Equaly weighted portfolio weights
w_ew <- rep(1/nrow(S),nrow(S))
names(w_ew) <- names(mju)

# ***************************************************
# PORTFOLIO B: MINIMUM VARIANCE (UNCONSTRAINED)
# ***************************************************

# Unconstrained tangency portfolio weights
w_mv <- (ginv(covmat) %*% rep(1,length(mju))) / 
  sum(ginv(covmat) %*% rep(1,length(mju)))
w_mv <- as.vector(w_mv)
names(w_mv) <- names(mju)

# ***************************************************
# PORTFOLIO C: TANGENCY PORTFOLIO (UNCONSTRAINED)
# ***************************************************

# Unconstrained tangency portfolio weights
w_ta <- (ginv(covmat) %*% (as.vector(mju)-rf)) /
  sum(ginv(covmat) %*% (as.vector(mju)-rf))
w_ta <- as.vector(w_ta)
names(w_ta) <- names(mju)

# ***************************************************
# PORTFOLIO D: TANGENCY PORTFOLIO (LONG-ONLY)
# ***************************************************

# No analytical formula -> We use numerical optimization with fmincon

# Sharpe ratio function
mysharpe = function(w,mju,covmat,rf) {
  mw <- as.vector(t(w) %*% mju)
  sw <- as.vector((t(w) %*% covmat %*% w)^(1/2))
  Sharpe <- (mw-rf)/sw
  return(Sharpe)
}

# Objective function
objective = function(w) {
  obj <- -mysharpe(w,mju,covmat,rf)
  return(obj)
}

# Initial weights
w0 <- w_ew

# Weight bounds (LONG ONLY)
wmin <- numeric(length(w0))
wmax <- numeric(length(w0))+1

# Set constrains - Sum of weights equals to one
Aeq = t(rep(1,length(w0)))
beq = 1

# Run optimization
opt <- fmincon(w_ew, objective, Aeq = Aeq, beq = beq, lb = wmin, ub = wmax)
# opt <- fmincon(w_ew, objective, Aeq = Aeq, beq = beq) # Unconstrained

# Save long-only tangency portfolio weights
w_tc <- opt$par
names(w_tc) <- names(mju)

# Compare weights
w_ew
w_mv
w_ta
w_tc

# Comparison
mysharpe(w_ew,mju,covmat,rf)
mysharpe(w_mv,mju,covmat,rf)
mysharpe(w_ta,mju,covmat,rf)
mysharpe(w_tc,mju,covmat,rf)

# -----------------------------------------------------------------------
# COMPUTE PORTFOLIO RETURNS
# -----------------------------------------------------------------------

# Compute portfolio returns
# Note: Needs to be done based on simple returns (!)
R_EW <- XF %*% w_ew # Equally weighted benchmark 
R_MV <- XF %*% w_mv # Minimum variance portfolio (unconstrained)
R_TA <- XF %*% w_ta # Tangency portfolio (unconstrained)
R_TC <- XF %*% w_tc # Tangency portfolio (constrained) 

# Join into a tibble
portfolio <- tibble("date" = wprices$date, 
                    "equal_weight" = R_EW,
                    "min_variance" = R_MV,
                    "tangency" = R_TA,
                    "tangency_long" = R_TC)

# Gather
portfolio <- portfolio %>%
  gather(strategy,return,-date)

# Plot on chart - In-sample
c01 <- portfolio %>%
  filter(year(date)<=sYear) %>%
  group_by(strategy) %>%
  mutate(cumreturn = cumprod(1+return)) %>%
  ggplot(aes(x = date, y = cumreturn, color = strategy)) +
  geom_line(size = 1) +
  labs(title = "Cumulative Returns (In-Sample)",
       subtitle = paste0("In the period from ",year(tStart)," to ",sYear),
       x = "", y = "Cumulative returns") +
  scale_y_continuous(labels = scales::percent,trans='log10')
print(c01)

# Plot on chart - Out-sample
c02 <-portfolio %>%
  filter(year(date)>sYear) %>%
  group_by(strategy) %>%
  mutate(cumreturn = cumprod(1+return)) %>%
  ggplot(aes(x = date, y = cumreturn, color = strategy)) +
  geom_line(size = 1) +
  labs(title = "Cumulative Returns (Out-Sample)",
       subtitle = paste0("In the period from ",sYear+1," to ",year(tEnd)),
       x = "", y = "Cumulative returns") +
  scale_y_continuous(labels = scales::percent)
print(c02)

# Compute realized Sharpe ratios
results_summary <- portfolio %>%
  filter(year(date)>sYear) %>%
  group_by(strategy) %>%
  summarize(mju = mean(return),
            sigma = sd(return)) %>%
  mutate(sharpe = (mju-rf)/sigma,
         sharpe_pa = sharpe*sqrt(12))
results_summary

# Save the prices:
gFolder <- "Portfolio_FFModel"
dir.create(gFolder)
ggsave(paste0(gFolder,"/c011.png"),c01,
       height = 5, width = 6, units = "in", dpi = 450)
ggsave(paste0(gFolder,"/c022.png"),c02,
       height = 5, width = 6, units = "in", dpi = 450)

# -----------------------------------------------------------------------
# FAMA-MACBETH REGRESSION - OLD VERSION (!)
# -----------------------------------------------------------------------

if (FALSE) {
 
  # Fama-Macbeth regression (in-sample)
  MHIn <- colMeans(X)*252
  check1 <- lm(MHIn ~ phi[,-1])
  summary(check1)
  
  # Out-sample stock returns
  wpricesOut <- wprices %>%
    filter(year(date) > sYear)
  XOut <- as.matrix(wpricesOut[,11:ncol(wpricesOut)])
  MHOut <- colMeans(XOut)*252
  check2 <- lm(MHOut ~ phi[,-1])
  summary(check2) 
  
}

# -----------------------------------------------------------------------
# COMPUTE VaR AND cVaR
# -----------------------------------------------------------------------

# Portfolio weights
w <- w_tc

# Portfolio mean return
mw <- as.vector(t(w) %*% mju)

# Portfolio volatility
sw <- as.vector((t(w) %*% covmat %*% w)^(1/2))

# Confidence levels
p <- c(0.90,0.95,0.99,0.999)

# Standard normal quantiles
q <- qnorm(p)

# Daily VaR (relative to target)
VaR <- sw*q

# Dailty cVaR (relative to target)
cVaR <- sw*dnorm(q)/(1-p)

# Print result
VaR_Monthly <- as.data.frame(rbind(round(VaR,4),round(cVaR,4))) 
colnames(VaR_Monthly) <- p
rownames(VaR_Monthly) <- c("VaR","cVaR")
print(VaR_Monthly)

# Convert to annual
VaR1Y <- VaR*sqrt(12)
cVaR1Y <- cVaR*sqrt(12)

# VaR table for all horizons and confidence levels
VaR_Table <- as.data.frame(round(rbind(VaR,VaR1Y),4))
colnames(VaR_Table) <- p
rownames(VaR_Table) <- c("VaR(1M)","VaR(1Y)")

# cVaR table for all horizons and confidence levels
cVaR_Table <- as.data.frame(round(rbind(cVaR,cVaR1Y),4))
colnames(cVaR_Table) <- p
rownames(cVaR_Table) <- c("cVaR(1M)","cVaR(1Y)")

# Print results
print(VaR_Table)
print(cVaR_Table)
