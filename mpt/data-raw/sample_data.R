# Build the bundled sample datasets used for the offline demo and examples:
#   - sample_prices : tidy daily adjusted-close prices for a 12-asset basket
#   - sample_assets : metadata (name, asset class) for those 12 assets
#
# Prices are REAL historical data fetched once from Yahoo Finance via quantmod,
# aligned to a common US-equity trading calendar, and bundled so the dashboard
# works offline and reproducibly. Re-run this script to refresh the data.

library(quantmod)
library(dplyr)
library(tibble)
library(purrr)

from_date <- as.Date("2020-01-01")
to_date   <- as.Date("2026-01-01")

# 12-asset basket: 8 equities (3 AI, 2 other NASDAQ, 3 other sectors),
# 2 commodities (gold/silver via ETFs), and 2 cryptocurrencies.
sample_assets <- tribble(
  ~ticker,   ~name,                     ~asset_class,
  "NVDA",    "NVIDIA Corporation",      "equity",
  "MSFT",    "Microsoft Corporation",   "equity",
  "GOOGL",   "Alphabet Inc.",           "equity",
  "AAPL",    "Apple Inc.",              "equity",
  "AMZN",    "Amazon.com, Inc.",        "equity",
  "JPM",     "JPMorgan Chase & Co.",    "equity",
  "XOM",     "Exxon Mobil Corporation", "equity",
  "JNJ",     "Johnson & Johnson",       "equity",
  "GLD",     "SPDR Gold Shares",        "commodity",
  "SLV",     "iShares Silver Trust",    "commodity",
  "BTC-USD", "Bitcoin USD",             "crypto",
  "SOL-USD", "Solana USD",              "crypto"
)

# Fetch adjusted close for one ticker as a tidy tibble.
fetch_adjusted <- function(ticker) {
  message("Fetching ", ticker, " ...")
  raw <- getSymbols(ticker, src = "yahoo",
                    from = from_date, to = to_date, auto.assign = FALSE)
  adj <- Ad(raw)
  tibble(
    date     = as.Date(zoo::index(adj)),
    ticker   = ticker,
    adjusted = as.numeric(adj[, 1])
  )
}

prices_long <- map(sample_assets$ticker, fetch_adjusted) |> bind_rows()

# Align to the common US-equity trading calendar. Crypto trades on weekends and
# holidays too, but portfolio valuation needs a single shared date index, so we
# keep only the dates on which the equities trade. Assets that started later
# (e.g. SOL launched 2020-04) simply carry a shorter history.
equity_tickers <- sample_assets$ticker[sample_assets$asset_class == "equity"]
trading_days <- prices_long |>
  filter(ticker %in% equity_tickers) |>
  distinct(date) |>
  arrange(date) |>
  pull(date)

sample_prices <- prices_long |>
  filter(date %in% trading_days) |>
  arrange(ticker, date)

# Keep data-raw out of the package build, then write data/*.rda.
usethis::use_build_ignore("data-raw")
usethis::use_data(sample_prices, sample_assets, overwrite = TRUE)
