test_that("Portfolio builds from the sample data and reports basic structure", {
  p <- Portfolio$new(sample_transactions, sample_prices, name = "Demo")
  expect_s3_class(p, "Portfolio")
  expect_equal(p$n_lots, 14L)
  expect_equal(length(p$tickers), 12L)
})

test_that("positions reflect only open lots on a date", {
  p <- Portfolio$new(sample_transactions, sample_prices)

  pos <- p$positions()
  expect_setequal(
    pos$ticker,
    c("AMZN", "BTC-USD", "GOOGL", "JNJ", "MSFT", "NVDA", "SLV", "XOM")
  )
  # BTC-USD has two open lots (0.3 + 0.2) that aggregate to 0.5.
  expect_equal(pos$quantity[pos$ticker == "BTC-USD"], 0.5)

  # Before the first purchase, nothing is held.
  expect_equal(nrow(p$positions("2023-01-01")), 0L)
})

test_that("value_series spans from the first buy to the last price date", {
  p <- Portfolio$new(sample_transactions, sample_prices)
  vs <- p$value_series()

  expect_named(vs, c("date", "value"))
  expect_equal(min(vs$date), as.Date("2024-01-03"))
  expect_equal(max(vs$date), as.Date("2025-12-31"))
  expect_true(all(vs$value > 0))

  # The first day holds only the two lots bought on 2024-01-03 (AAPL 60, MSFT 25),
  # valued at that day's adjusted close.
  on <- as.Date("2024-01-03")
  ap <- sample_prices$adjusted[sample_prices$ticker == "AAPL" & sample_prices$date == on]
  mp <- sample_prices$adjusted[sample_prices$ticker == "MSFT" & sample_prices$date == on]
  expect_equal(vs$value[vs$date == on], 60 * ap + 25 * mp)
})

test_that("weights and allocation sum to one", {
  p <- Portfolio$new(sample_transactions, sample_prices)

  expect_equal(sum(p$weights()$weight), 1)

  alloc <- p$allocation("class")
  expect_equal(sum(alloc$weight), 1)
  expect_setequal(alloc$asset_class, c("equity", "commodity", "crypto"))
})

test_that("pnl matches independently computed values", {
  p <- Portfolio$new(sample_transactions, sample_prices)
  pn <- p$pnl()

  expect_named(pn, c("ticker", "realized", "unrealized", "total"))
  # Total realised P&L of all closed lots.
  expect_equal(round(sum(pn$realized), 0), 19762)
  # A known closed lot: NVDA 200 bought at 90.31, sold at 149.38.
  expect_equal(
    round(pn$realized[pn$ticker == "NVDA"], 2),
    round(200 * (149.38 - 90.31), 2)
  )
})

test_that("construction rejects prices that do not cover the lots", {
  prices_missing <- sample_prices[sample_prices$ticker != "NVDA", ]
  expect_error(
    Portfolio$new(sample_transactions, prices_missing),
    "No price history"
  )
})

test_that("print and summary work", {
  p <- Portfolio$new(sample_transactions, sample_prices, name = "Demo")
  expect_output(print(p), "Portfolio")
  s <- summary(p)
  expect_equal(s$name, "Demo")
  expect_equal(round(s$realized_pnl, 0), 19762)
})
