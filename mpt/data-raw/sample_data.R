# Build the bundled sample datasets used for the offline demo and examples:
#   - sample_prices : tidy daily adjusted-close prices for a ~30-asset universe
#   - sample_assets : metadata (name, asset class) for those assets
#
# Prices are REAL historical data fetched once from Yahoo Finance via quantmod,
# aligned to a common US-equity trading calendar, and bundled so the dashboard
# works offline and reproducibly. The universe is intentionally broad (a pool of
# recognisable names across tech/AI, financials, energy, healthcare, consumer,
# commodities and crypto) so the example transaction history can rotate through
# different assets over time rather than churn a handful. Re-run to refresh.

library(quantmod)
library(dplyr)
library(tibble)
library(purrr)

from_date <- as.Date("2020-01-01")
to_date   <- as.Date("2026-01-01")

# ~30-asset pool: 25 equities across sectors, 2 commodities, 3 cryptocurrencies.
sample_assets <- tribble(
  ~ticker,   ~name,                       ~asset_class,
  "NVDA",    "NVIDIA Corporation",        "equity",
  "MSFT",    "Microsoft Corporation",     "equity",
  "GOOGL",   "Alphabet Inc.",             "equity",
  "AMD",     "Advanced Micro Devices",    "equity",
  "PLTR",    "Palantir Technologies",     "equity",
  "META",    "Meta Platforms",            "equity",
  "AAPL",    "Apple Inc.",                "equity",
  "AMZN",    "Amazon.com, Inc.",          "equity",
  "TSLA",    "Tesla, Inc.",               "equity",
  "NFLX",    "Netflix, Inc.",             "equity",
  "AVGO",    "Broadcom Inc.",             "equity",
  "CRM",     "Salesforce, Inc.",          "equity",
  "ADBE",    "Adobe Inc.",                "equity",
  "JPM",     "JPMorgan Chase & Co.",      "equity",
  "GS",      "Goldman Sachs Group",       "equity",
  "V",       "Visa Inc.",                 "equity",
  "MA",      "Mastercard Incorporated",   "equity",
  "XOM",     "Exxon Mobil Corporation",   "equity",
  "CVX",     "Chevron Corporation",       "equity",
  "JNJ",     "Johnson & Johnson",         "equity",
  "LLY",     "Eli Lilly and Company",     "equity",
  "UNH",     "UnitedHealth Group",        "equity",
  "KO",      "Coca-Cola Company",         "equity",
  "WMT",     "Walmart Inc.",              "equity",
  "COST",    "Costco Wholesale",          "equity",
  "GLD",     "SPDR Gold Shares",          "commodity",
  "SLV",     "iShares Silver Trust",      "commodity",
  "BTC-USD", "Bitcoin USD",               "crypto",
  "ETH-USD", "Ethereum USD",              "crypto",
  "SOL-USD", "Solana USD",                "crypto"
)

# Fetch adjusted close for one ticker as a tidy tibble (NULL on failure).
fetch_adjusted <- function(ticker) {
  message("Fetching ", ticker, " ...")
  raw <- tryCatch(
    getSymbols(ticker, src = "yahoo", from = from_date, to = to_date,
               auto.assign = FALSE),
    error = function(e) {
      message("  FAILED: ", conditionMessage(e))
      NULL
    }
  )
  if (is.null(raw)) return(NULL)
  adj <- Ad(raw)
  Sys.sleep(0.2)
  tibble(
    date     = as.Date(zoo::index(adj)),
    ticker   = ticker,
    adjusted = as.numeric(adj[, 1])
  )
}

prices_long <- map(sample_assets$ticker, fetch_adjusted) |> bind_rows()

# Drop any ticker that failed to fetch and keep metadata in sync.
fetched <- unique(prices_long$ticker)
dropped <- setdiff(sample_assets$ticker, fetched)
if (length(dropped) > 0) message("Dropped (no data): ", paste(dropped, collapse = ", "))
sample_assets <- sample_assets[sample_assets$ticker %in% fetched, ]

# Align to the common US-equity trading calendar. Crypto trades on weekends and
# holidays too, but portfolio valuation needs a single shared date index, so we
# keep only the dates on which the equities trade. Assets that listed later
# (e.g. PLTR from 2020-09) simply carry a shorter history.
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

cat("Assets:", nrow(sample_assets), "| price rows:", nrow(sample_prices), "\n")
