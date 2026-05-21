# Build a sample broker-style transaction list (one row per lot/position) used
# as the bundled `sample_transactions` dataset and as the example import file
# inst/extdata/sample_transactions.csv.
#
# Each row is one position: bought on `buy_date` at `buy_price`, optionally sold
# on `sell_date` at `sell_price` (empty sell_* = still held). Buy/sell prices are
# REAL historical adjusted closes taken from `sample_prices`, so realised P&L is
# consistent with the actual price history. The lots tell a deliberate story over
# 2024-2026 (AI rotation, crypto exposure, profit taking, gold->silver rotation)
# so the portfolio's composition and exposure change over time.
#
# Run after data-raw/sample_data.R (this script reads the saved sample_prices).

library(dplyr)
library(tibble)

load("data/sample_prices.rda")
load("data/sample_assets.rda")

# Adjusted close for `tk` on the latest trading day on or before `on_date`.
# Snapping backwards means weekend/holiday transaction dates still resolve.
price_on <- function(tk, on_date) {
  on_date <- as.Date(on_date)
  px <- sample_prices[sample_prices$ticker == tk & sample_prices$date <= on_date, ]
  if (nrow(px) == 0L) {
    stop("No price for ", tk, " on or before ", on_date, call. = FALSE)
  }
  px <- px[order(px$date), ]
  px$adjusted[nrow(px)]
}

# Hand-crafted lot specification: ticker, quantity, entry and (optional) exit.
# NA sell_date marks a position still open at the end of the sample.
lot_specs <- tribble(
  ~ticker,   ~quantity, ~buy_date,    ~sell_date,
  # 2024 Q1 - diversified starting portfolio
  "AAPL",      60,      "2024-01-03", "2025-03-17",
  "MSFT",      25,      "2024-01-03", NA,
  "JPM",       40,      "2024-01-16", "2024-07-15",
  "GLD",       30,      "2024-02-01", "2025-06-02",
  # 2024 Q2 - rotate into AI names
  "NVDA",     200,      "2024-04-01", "2025-01-06",  # take profit early 2025
  "NVDA",     100,      "2024-04-01", NA,            # keep a core position
  "GOOGL",     50,      "2024-05-15", NA,
  # 2024 H2 - add crypto exposure
  "BTC-USD",    0.30,   "2024-08-01", NA,
  "SOL-USD",   40,      "2024-09-03", "2025-07-01",
  # 2025 - shift exposure across sectors and assets
  "AMZN",      45,      "2025-02-03", NA,
  "XOM",       70,      "2025-03-03", NA,
  "JNJ",       35,      "2025-03-03", NA,
  "BTC-USD",    0.20,   "2025-05-01", NA,            # add to crypto
  "SLV",      150,      "2025-06-02", NA             # rotate gold -> silver
)

sample_transactions <- lot_specs |>
  rowwise() |>
  mutate(
    buy_date   = as.Date(buy_date),
    sell_date  = as.Date(sell_date),
    buy_price  = round(price_on(ticker, buy_date), 2),
    sell_price = if (is.na(sell_date)) NA_real_ else round(price_on(ticker, sell_date), 2)
  ) |>
  ungroup() |>
  left_join(select(sample_assets, ticker, asset_class), by = "ticker") |>
  transmute(ticker, asset_class, quantity, buy_date, buy_price, sell_date, sell_price) |>
  arrange(buy_date, ticker)

# Bundled dataset for examples/tests.
usethis::use_data(sample_transactions, overwrite = TRUE)

# Example import file mirroring a broker statement (empty cells for open lots).
dir.create("inst/extdata", recursive = TRUE, showWarnings = FALSE)
write.csv(sample_transactions, "inst/extdata/sample_transactions.csv",
          row.names = FALSE, na = "")

# Quick sanity summary.
closed <- sample_transactions[!is.na(sample_transactions$sell_date), ]
realised_pnl <- sum((closed$sell_price - closed$buy_price) * closed$quantity)
cat("Lots:", nrow(sample_transactions),
    "| open:", sum(is.na(sample_transactions$sell_date)),
    "| closed:", nrow(closed), "\n")
cat("Total realised P&L (USD):", round(realised_pnl, 2), "\n")
print(as.data.frame(sample_transactions))
