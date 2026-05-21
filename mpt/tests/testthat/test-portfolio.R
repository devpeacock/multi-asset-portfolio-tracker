test_that("Portfolio builds from the sample data and reports basic structure", {
  p <- Portfolio$new(sample_transactions, sample_prices, name = "Demo")
  expect_s3_class(p, "Portfolio")
  expect_equal(p$n_lots, nrow(sample_transactions))
  expect_equal(length(p$tickers), length(unique(sample_transactions$ticker)))
})

test_that("positions reflect only open lots and respect the concurrency cap", {
  p <- Portfolio$new(sample_transactions, sample_prices)

  # Before the first purchase nothing is held.
  expect_equal(nrow(p$positions(min(sample_transactions$buy_date) - 1)), 0L)

  # At the end, positions are exactly the still-open lots' tickers.
  open_now <- unique(sample_transactions$ticker[is.na(sample_transactions$sell_date)])
  expect_setequal(p$positions()$ticker, open_now)
  expect_true(all(p$positions()$quantity > 0))

  # The example never holds more than 12 distinct tickers at once.
  dts <- sort(unique(sample_prices$date))
  dts <- dts[dts >= min(sample_transactions$buy_date)]
  max_concurrent <- max(vapply(dts, function(d) nrow(p$positions(d)), integer(1)))
  expect_lte(max_concurrent, 12L)
})

test_that("value_series spans the active window and ends at the current value", {
  p <- Portfolio$new(sample_transactions, sample_prices)
  vs <- p$value_series()

  expect_named(vs, c("date", "value"))
  expect_equal(min(vs$date), min(sample_transactions$buy_date))
  expect_equal(max(vs$date), max(sample_prices$date))
  expect_true(all(vs$value > 0))
  # The last point of the value series equals the current portfolio value.
  expect_equal(vs$value[which.max(vs$date)], p$value())
})

test_that("weights and allocation sum to one", {
  p <- Portfolio$new(sample_transactions, sample_prices)

  expect_equal(sum(p$weights()$weight), 1)

  alloc <- p$allocation("class")
  expect_equal(sum(alloc$weight), 1)
  expect_true(all(alloc$asset_class %in% supported_asset_classes()))
})

test_that("pnl matches an independently computed realised P&L", {
  p <- Portfolio$new(sample_transactions, sample_prices)
  pn <- p$pnl()

  expect_named(pn, c("ticker", "realized", "unrealized", "total"))
  expect_equal(pn$total, pn$realized + pn$unrealized)

  closed <- sample_transactions[!is.na(sample_transactions$sell_date), ]
  expected_realized <- sum((closed$sell_price - closed$buy_price) * closed$quantity)
  expect_equal(sum(pn$realized), expected_realized)
})

test_that("construction rejects prices that do not cover the lots", {
  missing_ticker <- sample_transactions$ticker[1]
  prices_missing <- sample_prices[sample_prices$ticker != missing_ticker, ]
  expect_error(Portfolio$new(sample_transactions, prices_missing), "No price history")
})

test_that("print and summary work", {
  p <- Portfolio$new(sample_transactions, sample_prices, name = "Demo")
  expect_output(print(p), "Portfolio")
  s <- summary(p)
  expect_equal(s$name, "Demo")
  expect_equal(s$realized_pnl + s$unrealized_pnl, s$total_pnl)
})
