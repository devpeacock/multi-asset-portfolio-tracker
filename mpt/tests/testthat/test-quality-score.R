test_that("quality score and components are in range", {
  p <- Portfolio$new(sample_transactions, sample_prices)
  qs <- portfolio_quality_score(p)
  expect_gte(qs$score, 0)
  expect_lte(qs$score, 100)
  expect_true(all(qs$components >= 0 & qs$components <= 1))
  expect_named(qs$components, c("sharpe", "diversification", "drawdown"))
  # The effective number of holdings cannot exceed the number of positions.
  expect_lte(qs$detail$effective_n, length(p$weights()$weight) + 1e-8)
})

test_that("a single-holding portfolio has zero diversification", {
  tx1 <- sample_transactions[sample_transactions$ticker == "MSFT" &
                               is.na(sample_transactions$sell_date), ]
  p1 <- Portfolio$new(tx1, sample_prices)
  qs1 <- portfolio_quality_score(p1)
  expect_equal(qs1$components[["diversification"]], 0)
})

test_that("component weights are honoured", {
  p <- Portfolio$new(sample_transactions, sample_prices)
  qs <- portfolio_quality_score(p, component_weights = c(0, 0, 1))
  expect_equal(qs$score, 100 * qs$components[["drawdown"]])
})

test_that("portfolio_quality_score validates its input", {
  p <- Portfolio$new(sample_transactions, sample_prices)
  expect_error(portfolio_quality_score(list()), "Portfolio")
  expect_error(
    portfolio_quality_score(p, component_weights = c(1, 1)),
    "three non-negative"
  )
})
