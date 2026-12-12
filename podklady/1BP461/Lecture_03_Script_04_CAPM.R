# -----------------------------------------------------------------------
# PREDICTING EXPECTED RETURNS WITH CAPM
# -----------------------------------------------------------------------

# LOAD TIDYQUANT PACKAGES
library(e1071)
library(MASS)
library(glmnet)
library(tidyverse)
library(readxl)
library(writexl)
library(tidyquant)
library(broom)
library(pracma)

# -----------------------------------------------------------------------
# LOAD DATA DJIA STOCKS
# -----------------------------------------------------------------------

# Select asset:
iAsset <- 2 # 1 = Current DJIA stocks, 2 = DJIA stocks at end of 2023, 3 = Sector ETFs

# Settings:
tStart <- "2010-01-01"
tEnd   <- today()

# Load data
if (iAsset == 1) {
  
  # Get DJIA components
  info <- tq_index("DOW")
  
  # Remove erronous row
  info <- filter(info, company != "US DOLLAR")
  
  # Load DJIA stock prices (+ include info about each stock)
  prices <- info %>% tq_get(get = "stock.prices", from = tStart, to = tEnd)
  
} else if (iAsset == 2) {
  
  # DJIA components in 2023
  info <- read_xlsx("DJIA_Info_2023.xlsx") # Import from Excel
  
  # Remove WBA which does not exist anymore (Yahoo Finance does not have the data)
  info <- filter(info, symbol != "WBA")
  
  # Load DJIA stock prices (+ include info about each stock)
  prices <- info %>% tq_get(get = "stock.prices", from = tStart, to = tEnd)
  
} else if (iAsset == 3) {
  
  # Sector ETFs
  symbols = c("XLB","XLY","XLP","XLE","XLF","XLV","XLI","XLK","XLU")
  
  # Load Sector ETF prices (+ include info about each stock)
  prices <- tq_get(symbols, get = "stock.prices", from = tStart, to = tEnd)
  
}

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

# Download SPY (market benchmark)
index <- tq_get("SPY",get = "stock.prices", from = tStart, to = tEnd)

# Index daily log-returns
index <- index %>%
  group_by(symbol) %>%
  mutate(logprice = log(adjusted),
         return = logprice - lag(logprice),
         return = ifelse(is.na(return),0,return))

# Select stock index returns
temp <- index %>%
  ungroup() %>%
  mutate(mreturn = return) %>%
  select(date,mreturn)

# Join index returns to the price data
prices3 <- prices2 %>%
  left_join(temp,by="date")

# Convert to monthly frequency
prices4 <- prices3 %>%
  mutate(year = year(date),
         month = month(date)) %>%
  group_by(symbol,year,month) %>%
  summarize(date = max(date),
            return = sum(return),
            mreturn = sum(mreturn)) %>%
  ungroup() %>%
  mutate(return = exp(return)-1,
         mreturn = exp(mreturn)-1)

# Extract simple returns
ret <- prices4 %>%
  select(date,symbol,return,mreturn)

# Convert returns to a wide structure
wret <- ret %>%
  spread(symbol,return)

# Remove rows with missing observations
wret <- wret[complete.cases(wret),]

# -----------------------------------------------------------------------
# ESTIMATE EXPECTED RETURNS
# -----------------------------------------------------------------------

# In-sample cut-off
sYear <- 2015

# Select in-sample and out-sample returns
wretIn <- filter(wret, year(date) <= sYear)
wretOut <- filter(wret, year(date) > sYear)

# Convert simple returns into matrices
XF <- as.matrix(wret[,3:ncol(wret)])
X <- as.matrix(wretIn[,3:ncol(wretIn)])

# Compute correlation and covariance matrix
R <- cor(X)   # Correlation matrix
S <- cov(X)   # Covariance matrix

# Set expected market return and risk-free rate
mjuM <- 0.1/12 # Expected market return
rf <- 0.02/12  # Risk-free return

# Compute CAPM regressions (on in-sample)
fit <- ret %>%
  filter(year(date) <= sYear) %>%
  select(symbol,date,return,mreturn) %>%
  mutate(return = return-rf,
         mreturn = mreturn-rf) %>%
  nest(data = -symbol) %>% 
  mutate(
    fit = map(data, ~ lm(return ~ mreturn, data = .x)),
    tidied = map(fit, tidy)
  )

# Extract results
fit <- fit %>% 
  select(symbol,tidied) %>% 
  unnest(tidied)

# Save CAPM betas
CAPM <- fit %>%
  select(symbol,term,estimate) %>%
  spread(term,estimate)
names(CAPM) <- c("symbol","alpha","beta")

# Compute CAPM expected returns
CAPM <- CAPM %>%
  mutate(mju =  rf + (mjuM - rf)*beta)

# Extract CAPM betas
betas <- CAPM$beta
names(betas) <- CAPM$symbol
betas

# Extract daily expected returns
M_CAPM <- CAPM$mju
names(M_CAPM) <- CAPM$symbol
M_CAPM

# -----------------------------------------------------------------------
# COMPARE CAPM EXPECTED RETURNS VS. OBSERVED RETURNS
# -----------------------------------------------------------------------

# Historical returns (p.a.) (in-sample)
CAPM$mjuH <- colMeans(X)

# Regression of historical returns on CAPM expected returns (in-sample)
check1 <- lm(mjuH ~ mju, data = CAPM)
summary(check1)

# Add regression forecasts to the CAPM table (in-sample)
CAPM$fit1 <- coef(check1)[1] + coef(check1)[2]*CAPM$mju

# Plot the relationship between historical returns and CAPM expected returns (out-sample)
c91 <- CAPM %>%
  ggplot() +
  geom_point(aes(x = mju, y = mjuH), size = 2) +
  geom_line(aes(x = mju, y = fit1), size = 1, color="red") +
  labs(title = "Historical returns (p.a.) vs. CAPM forecasts (In-Sample)",
       subtitle = paste0("In the period from ",year(tStart)," to ",sYear),
       x = "CAPM mju", y = "return p.a.") +
  scale_y_continuous(labels = scales::percent) +
  scale_x_continuous(labels = scales::percent)
print(c91)

# Plot the relationship between historical returns and CAPM betas (out-sample)
c91 <- CAPM %>%
  ggplot() +
  geom_point(aes(x = beta, y = mjuH), size = 2) +
  geom_line(aes(x = beta, y = fit1), size = 1, color="red") +
  labs(title = "Historical returns (p.a.) vs. CAPM betas (In-Sample)",
       subtitle = paste0("In the period from ",year(tStart)," to ",sYear),
       x = "CAPM beta", y = "return p.a.") +
  scale_y_continuous(labels = scales::percent)
print(c91)

# Extract out-sample returns
XOut <- XF[(nrow(X)+1):nrow(XF),]

# Historical returns (p.a.) (out-sample)
CAPM$mjuOut <- colMeans(XOut)

# Regression of historical returns on CAPM expected returns (out-sample)
check2 <- lm(mjuOut ~ mju, data = CAPM)
summary(check2)

# Add regression forecasts to the CAPM table (out-sample)
CAPM$fit2 <- coef(check2)[1] + coef(check2)[2]*CAPM$mju

# Plot the relationship between historical returns and CAPM expected returns (out-sample)
c92 <- CAPM %>%
  ggplot() +
  geom_point(aes(x = mju, y = mjuOut), size = 2) +
  geom_line(aes(x = mju, y = fit2), size = 1, color="red") +
  labs(title = "Historical returns (p.a.) vs. CAPM forecasts (Out-Sample)",
       subtitle = paste0("In the period from ",sYear+1," to ",year(tEnd)),
       x = "CAPM mju", y = "return p.a.") +
  scale_y_continuous(labels = scales::percent) +
  scale_x_continuous(labels = scales::percent)
print(c92)

# Plot the relationship between historical returns and CAPM betas (out-sample)
c92 <- CAPM %>%
  ggplot() +
  geom_point(aes(x = beta, y = mjuOut), size = 2) +
  geom_line(aes(x = beta, y = fit2), size = 1, color="red") +
  labs(title = "Historical returns (p.a.) vs. CAPM betas (Out-Sample)",
       subtitle = paste0("In the period from ",year(tStart)," to ",sYear),
       x = "CAPM beta", y = "return p.a.") +
  scale_y_continuous(labels = scales::percent)
print(c92)

# -----------------------------------------------------------------------
# BaB STRATEGY (UNLEVERAGED) - BASED ON LONG-TERM HISTORICAL BETAS
# -----------------------------------------------------------------------

# Number of quantiles
nquant <- 5

# Remove Mag-7
if (FALSE) {
  CAPM <- CAPM %>%
    filter(symbol != "NVDA") %>%
    filter(symbol != "AAPL") %>%
    filter(symbol != "AMZN") %>%
    filter(symbol != "MSFT") 
}

# Compute beta ranks and quantiles
CAPM <- CAPM %>%
  ungroup() %>%
  mutate(rbeta = (rank(beta)-min(rank(beta)))/max(rank(beta)),
         qbeta = ceiling((rbeta+(1/1000000))*nquant))

# Compute average betas per quintile
CAPM <- CAPM %>%
  group_by(qbeta) %>%
  mutate(avgbeta = mean(beta),
         nstocks = n())

# Select only beta quantile and average beta
temp <- CAPM %>%
  ungroup() %>%
  select(symbol,qbeta,beta)

# Join to the main dataset
ret2 <- ret %>%
  left_join(temp, by = "symbol")

# Construct long BaB portfolio (+ add market return)
bab_long <- ret2 %>%
  filter(qbeta==1) %>%
  group_by(date) %>%
  summarize(return_long = mean(return),
            beta_long = mean(beta),
            mreturn = mean(mreturn))

# Construct short BaB portfolio
bab_short <- ret2 %>%
  filter(qbeta==nquant) %>%
  group_by(date) %>%
  summarize(return_short = mean(return),
            beta_short = mean(beta))

# Join BaB portfolios
bab <- bab_long %>%
  left_join(bab_short,by="date")

# Compute BaB returns
bab <- bab %>%
  mutate(weight_short = beta_long/(beta_short-beta_long),
         weight_long = 1+weight_short,
         bab_return = weight_long*return_long-weight_short*return_short,
         bab_beta = weight_long*beta_long-weight_short*beta_short,
         ew_strat = 0.5*bab_return + 0.5*mreturn)

# Plot on chart - In-sample
c01 <- bab %>%
  filter(year(date)<=sYear) %>%
  select(date,mreturn,bab_return,ew_strat) %>%
  gather(strategy,return,-date) %>%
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
c02 <- bab %>%
  filter(year(date)>sYear) %>%
  select(date,mreturn,bab_return,ew_strat) %>%
  gather(strategy,return,-date) %>%
  group_by(strategy) %>%
  mutate(cumreturn = cumprod(1+return)) %>%
  ggplot(aes(x = date, y = cumreturn, color = strategy)) +
  geom_line(size = 1) +
  labs(title = "Cumulative Returns (Out-Sample)",
       subtitle = paste0("In the period from ",sYear+1," to ",year(tEnd)),
       x = "", y = "Cumulative returns") +
  scale_y_continuous(labels = scales::percent)
print(c02)
