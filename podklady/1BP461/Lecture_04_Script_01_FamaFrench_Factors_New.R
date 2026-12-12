# -----------------------------------------------------------------------
# FAMA-FRENCH FACTORS
# -----------------------------------------------------------------------

# Set working directory
#setwd("~/R/Case_Studies_Lectures")

# Load tidyquant
library(tidyverse)
library(quantmod)
library(tidyquant)
library(frenchdata)

# -----------------------------------------------------------------------
# FAMA-FRENCH LIBRARY DATA DOWNLOAD
# -----------------------------------------------------------------------

# French library datasets
data_sets <- get_french_data_list()
print(data_sets)
View(data_sets$files_list)

# Frequency (1=Daily, 2=Monthly)
iFreq <- 2

# Load factors (daily)
if (iFreq==1) {
  ff_5_factors <- download_french_data("Fama/French 5 Factors (2x3) [Daily]")
  mom_factors <- download_french_data("Momentum Factor (Mom) [Daily]")
  strev_factors <- download_french_data("Short-Term Reversal Factor (ST Rev) [Daily]")
  ltrev_factors <- download_french_data("Long-Term Reversal Factor (LT Rev) [Daily]")
  cType <- "daily rebalancing"
} else if (iFreq==2) {
  ff_5_factors <- download_french_data("Fama/French 5 Factors (2x3)")
  mom_factors <- download_french_data("Momentum Factor (Mom)")
  strev_factors <- download_french_data("Short-Term Reversal Factor (ST Rev)")
  ltrev_factors <- download_french_data("Long-Term Reversal Factor (LT Rev)")
  cType <- "monthly rebalancing"
}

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
if (iFreq == 1) {
  factors2 <- factors2 %>%
    mutate(date = as.Date(as.character(date), "%Y%m%d")) 
} else if (iFreq == 2) {
  factors2 <- factors2 %>%
    mutate(date = as.Date(paste0(as.character(factors$date), '01'), format='%Y%m%d'))
}

# Convert compound returns to log-returns
as_logreturns = function(x) {log(1+x)}
factors3 <- factors2 %>%
  mutate_at(vars(-date),as_logreturns)

# -----------------------------------------------------------------------
# ILLUSTRATION - FACTOR CUMULATIVE COMPOUND RETURNS
# -----------------------------------------------------------------------

# Convert to long format
lfactors <- factors2 %>%
  gather(factor,return,-date)

# Compute cumulative factor returns in long format
lfactors <- lfactors %>%
  group_by(factor) %>%
  mutate(cumret = cumprod(1+return))

# Data range
tStart <- min(lfactors$date)
tEnd <- max(lfactors$date)

# Cumulative returns
c01 <- lfactors %>%
  group_by(factor) %>%
  ggplot(aes(x = date, y = cumret, color = factor)) +
  geom_line(size = 1) +
  labs(title = paste0("Cumulative Factor Returns (",cType,")"),
       subtitle = paste0("In the period from ",tStart," to ",tEnd),
       x = "", y = "Cumulative return") +
  scale_y_continuous(labels = scales::percent)
print(c01)

# Cumulative returns
c02 <- lfactors %>%
  group_by(factor) %>%
  ggplot(aes(x = date, y = cumret, color = factor)) +
  geom_line(size = 1) +
  labs(title = paste0("Cumulative Factor Returns (",cType,")"),
       subtitle = paste0("In the period from ",tStart," to ",tEnd),
       x = "", y = "Cumulative return") +
  scale_y_continuous(labels = scales::percent,trans='log10')
print(c02)

# Cumulative returns (before 2000)
yStart <- 2000
c03 <- lfactors %>%
  filter(year(date)<yStart) %>%
  group_by(factor) %>%
  mutate(cumret = cumsum(return)) %>%
  ggplot(aes(x = date, y = cumret, color = factor)) +
  geom_line(size = 1) +
  labs(title = paste0("Cumulative Factor Returns (",cType,")"),
       subtitle = paste0("In the period from ",tStart," to ",yStart),
       x = "", y = "Cumulative return") +
  scale_y_continuous(labels = scales::percent)
print(c03)

# Cumulative returns (after 2000)
yStart <- 2000
c04 <- lfactors %>%
  filter(year(date)>=yStart) %>%
  group_by(factor) %>%
  mutate(cumret = cumsum(return)) %>%
  ggplot(aes(x = date, y = cumret, color = factor)) +
  geom_line(size = 1) +
  labs(title = paste0("Cumulative Factor Logarithmic Returns (",cType,")"),
       subtitle = paste0("In the period from ",yStart," to ",tEnd),
       x = "", y = "Cumulative return") +
  scale_y_continuous(labels = scales::percent)
print(c04)

# Cumulative logarithmic returns by year
yfactors <- lfactors %>%
  mutate(year = year(date)) %>%
  mutate(return = log(1+return)) %>%
  group_by(factor,year) %>%
  summarize(return = sum(return)) %>%
  mutate(return = exp(return)-1)

# Cumulative logarithmic returns by decade
dfactors <- lfactors %>%
  mutate(year = year(date),
         decade = floor(year/10)*10) %>%
  mutate(return = log(1+return)) %>%
  group_by(factor,decade) %>%
  summarize(return = sum(return)) %>%
  mutate(return = exp(return)-1)

# Plot annual returns
c04 <- dfactors %>%
  ggplot(aes(x = as.character(decade), y = return, fill = factor)) + 
  geom_bar(stat="identity", position = "dodge") +
  labs(title = paste0("Factor Returns by decade (",cType,")"),
       subtitle = paste0("In the period from ",tStart," to ",tEnd),
       x = "decade", y = "Cumulative return") +
  scale_y_continuous(labels = scales::percent)
print(c04)

# Save charts:

# Save the prices:
gFolder <- "FamaFrench"
dir.create(gFolder)
ggsave(paste0(gFolder,"/c00.png"),c01,
       height = 5, width = 9, units = "in", dpi = 900)
ggsave(paste0(gFolder,"/c01.png"),c01,
       height = 5, width = 6, units = "in", dpi = 450)
ggsave(paste0(gFolder,"/c02.png"),c02,
       height = 5, width = 6, units = "in", dpi = 450)
ggsave(paste0(gFolder,"/c03.png"),c03,
       height = 5, width = 6, units = "in", dpi = 450)
ggsave(paste0(gFolder,"/c04.png"),c04,
       height = 5, width = 7, units = "in", dpi = 450)

# ADDITIONAL FACTORS
accruals <- download_french_data("Portfolios Formed on Accruals")
market_beta <- download_french_data("Portfolios Formed on Market Beta")
share_issues <- download_french_data("Portfolios Formed on Net Share Issues")
variance <- download_french_data("Portfolios Formed on Variance")
res_variance <- download_french_data("Portfolios Formed on Residual Variance")

# Extract factors
factors_accr <- accruals$subsets$data[[1]]
factors_beta <- market_beta$subsets$data[[1]]
factors_issue <- share_issues$subsets$data[[1]]
factors_var <- variance$subsets$data[[1]]
factors_resvar <- res_variance$subsets$data[[1]]

# Construct factors based on top and bottom deciles
factors_accr$accr <- factors_accr[["Lo 10"]] - factors_accr[["Hi 10"]]
factors_beta$beta <- factors_beta[["Lo 10"]] - factors_beta[["Hi 10"]]
factors_issue$issue <- factors_issue[["Lo 10"]] - factors_issue[["Hi 10"]]
factors_var$var <- factors_var[["Lo 10"]] - factors_var[["Hi 10"]]
factors_resvar$resvar <- factors_resvar[["Lo 10"]] - factors_resvar[["Hi 10"]]

# Join factors from different datasets
factors <- factors_ff5 %>%
  left_join(factors_mom,by="date") %>%
  left_join(factors_strev,by="date") %>%
  left_join(factors_ltrev,by="date") %>%
  left_join(select(factors_accr,c("date","accr"))) %>%
  left_join(select(factors_beta,c("date","beta"))) %>%
  left_join(select(factors_issue,c("date","issue"))) %>%
  left_join(select(factors_var,c("date","var"))) %>%
  left_join(select(factors_resvar,c("date","resvar")))

# Convert returns to percent
as_percent = function(x) {x/100}
factors2 <- factors %>%
  mutate_at(vars(-date),as_percent)

# Convert date to date format
if (iFreq == 1) {
  factors2 <- factors2 %>%
    mutate(date = as.Date(as.character(date), "%Y%m%d")) 
} else if (iFreq == 2) {
  factors2 <- factors2 %>%
    mutate(date = as.Date(paste0(as.character(factors$date), '01'), format='%Y%m%d'))
}

# Convert compound returns to log-returns
as_logreturns = function(x) {log(1+x)}
factors3 <- factors2 %>%
  mutate_at(vars(-date),as_logreturns)
