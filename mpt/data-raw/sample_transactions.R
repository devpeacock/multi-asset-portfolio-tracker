# Build a sample broker-style transaction list (one row per lot/position) used
# as the bundled `sample_transactions` dataset and as inst/extdata/sample_transactions.csv.
#
# Rather than hand-crafting a few lots, we SIMULATE a rotating trading history
# over 2024-2025: at recurring event dates we close some positions and open new
# ones, always drawing new buys from names not currently held (so the portfolio
# rotates through the ~30-asset universe instead of churning a few). At most 12
# distinct tickers are held at once. Buy/sell prices are real historical closes
# from `sample_prices`, so realised/unrealised P&L is consistent with the data.
# Reproducible via set.seed(). Run after data-raw/sample_data.R.

library(dplyr)
library(tibble)

load("data/sample_prices.rda")
load("data/sample_assets.rda")

# Adjusted close for `tk` on the latest trading day on or before `on_date`.
price_on <- function(tk, on_date) {
  px <- sample_prices[sample_prices$ticker == tk & sample_prices$date <= on_date, ]
  if (nrow(px) == 0L) stop("No price for ", tk, " before ", on_date, call. = FALSE)
  px$adjusted[which.max(px$date)]
}

# Position size: ~$6k-14k per lot, rounded sensibly for the price scale.
lot_qty <- function(price) {
  q <- runif(1, 6000, 14000) / price
  if (q < 1) round(q, 4) else if (q < 10) round(q, 2) else round(q)
}

set.seed(20240601)

pool <- sample_assets$ticker
max_concurrent <- 12L
target_lots <- 100L

all_dates  <- sort(unique(sample_prices$date))
window     <- all_dates[all_dates >= as.Date("2024-01-02") &
                          all_dates <= as.Date("2025-12-15")]
event_days <- window[seq(1L, length(window), by = 5L)]  # ~ every week

open_lots <- list()   # each: list(ticker, qty, buy_date, buy_price)
records   <- list()   # finished rows
created   <- 0L

open_tickers <- function() vapply(open_lots, function(l) l$ticker, character(1))

for (k in seq_along(event_days)) {
  if (created >= target_lots) break
  d <- event_days[k]

  # --- close some open positions (realised lots) ---
  if (length(open_lots) > 0L) {
    n_sell <- min(sample(0:3, 1, prob = c(0.35, 0.40, 0.20, 0.05)), length(open_lots))
    if (n_sell > 0L) {
      for (i in sort(sample(seq_along(open_lots), n_sell), decreasing = TRUE)) {
        lot <- open_lots[[i]]
        records[[length(records) + 1L]] <- data.frame(
          ticker = lot$ticker, quantity = lot$qty,
          buy_date = lot$buy_date, buy_price = lot$buy_price,
          sell_date = d, sell_price = round(price_on(lot$ticker, d), 2),
          stringsAsFactors = FALSE
        )
        open_lots[[i]] <- NULL
      }
    }
  }

  # --- open new positions, rotating to names not currently held ---
  n_buy <- sample(1:3, 1, prob = c(0.5, 0.35, 0.15))
  for (b in seq_len(n_buy)) {
    if (created >= target_lots) break
    if (length(open_tickers()) >= max_concurrent) break
    candidates <- setdiff(pool, open_tickers())
    if (length(candidates) == 0L) break
    tk <- sample(candidates, 1)
    bp <- round(price_on(tk, d), 2)
    open_lots[[length(open_lots) + 1L]] <- list(
      ticker = tk, qty = lot_qty(bp), buy_date = d, buy_price = bp
    )
    created <- created + 1L
  }
}

# Positions still open at the end of the sample.
for (lot in open_lots) {
  records[[length(records) + 1L]] <- data.frame(
    ticker = lot$ticker, quantity = lot$qty,
    buy_date = lot$buy_date, buy_price = lot$buy_price,
    sell_date = as.Date(NA), sell_price = NA_real_, stringsAsFactors = FALSE
  )
}

sample_transactions <- bind_rows(records) |>
  left_join(select(sample_assets, ticker, asset_class), by = "ticker") |>
  transmute(ticker, asset_class, quantity, buy_date, buy_price, sell_date, sell_price) |>
  arrange(buy_date, ticker)

usethis::use_data(sample_transactions, overwrite = TRUE)

dir.create("inst/extdata", recursive = TRUE, showWarnings = FALSE)
write.csv(sample_transactions, "inst/extdata/sample_transactions.csv",
          row.names = FALSE, na = "")

# Sanity summary.
closed <- sample_transactions[!is.na(sample_transactions$sell_date), ]
cat("Lots:", nrow(sample_transactions),
    "| open:", sum(is.na(sample_transactions$sell_date)),
    "| closed:", nrow(closed),
    "| distinct tickers used:", length(unique(sample_transactions$ticker)), "\n")
cat("Realised P&L (USD):",
    round(sum((closed$sell_price - closed$buy_price) * closed$quantity), 0), "\n")
