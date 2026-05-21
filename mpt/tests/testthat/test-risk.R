test_that("sharpe_ratio matches a hand computation", {
  set.seed(1)
  r <- rnorm(252, 0.001, 0.01)
  expect_equal(sharpe_ratio(r), mean(r) / sd(r) * sqrt(252))
})

test_that("sortino_ratio uses only downside deviation", {
  set.seed(5)
  r <- rnorm(252, 0.001, 0.01)
  downside <- (r - 0)[r < 0]
  expected <- mean(r) / sqrt(mean(downside^2)) * sqrt(252)
  expect_equal(sortino_ratio(r), expected)
  # No negative returns -> undefined downside -> NA.
  expect_true(is.na(sortino_ratio(rep(0.01, 10))))
})

test_that("max_drawdown finds the largest peak-to-trough decline", {
  v <- c(100, 120, 90, 130, 80, 100)
  dd <- max_drawdown(v)
  expect_equal(round(dd$max_drawdown, 6), round(50 / 130, 6))
  expect_equal(dd$peak_index, 4L)
  expect_equal(dd$trough_index, 5L)
})

test_that("gaussian VaR matches the normal formula and CVaR >= VaR", {
  set.seed(3)
  r <- rnorm(1000, 0.001, 0.02)
  expect_equal(
    value_at_risk(r, 0.95, "gaussian"),
    -(mean(r) + qnorm(0.05) * sd(r))
  )
  v95 <- value_at_risk(r, 0.95, "historical")
  expect_gt(v95, 0)
  expect_gte(conditional_var(r, 0.95), v95)
})

test_that("beta of a series with itself is 1", {
  set.seed(4)
  r <- rnorm(100)
  expect_equal(beta(r, r), 1)
  expect_error(beta(r, r[1:50]), "same length")
})

test_that("risk functions reject bad input", {
  expect_error(sharpe_ratio(1), "length >= 2")
  expect_error(value_at_risk(rnorm(10), level = 1.5), "in \\(0, 1\\)")
  expect_error(conditional_var(rnorm(10), level = 0), "in \\(0, 1\\)")
})
