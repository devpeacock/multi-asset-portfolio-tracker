test_that("calc_returns computes simple and log returns", {
  x <- c(100, 110, 99)
  expect_equal(calc_returns(x, "simple"), c(0.10, -0.10))
  expect_equal(calc_returns(x, "log"), c(log(1.1), log(0.9)))
  expect_length(calc_returns(x), length(x) - 1L)
})

test_that("calc_returns validates its input", {
  expect_error(calc_returns("a"), "numeric")
  expect_error(calc_returns(5), "at least two")
})

test_that("annualize_return and annualize_volatility match hand computations", {
  r <- rep(0.001, 252)
  expect_equal(annualize_return(r, 252), 1.001^252 - 1)
  # A constant series has zero volatility.
  expect_equal(annualize_volatility(r, 252), 0)
  # Weekly series scales by sqrt(52).
  set.seed(10)
  w <- rnorm(52, 0, 0.02)
  expect_equal(annualize_volatility(w, 52), sd(w) * sqrt(52))
})

test_that("Portfolio$returns is flow-adjusted and well-formed", {
  p <- Portfolio$new(sample_transactions, sample_prices)
  r <- p$returns()
  expect_named(r, c("date", "return"))
  expect_equal(nrow(r), nrow(p$value_series()) - 1L)
  # Buys inject capital; without flow adjustment a purchase day would show a
  # huge spurious "return". Flow adjustment keeps daily returns in a sane range.
  expect_true(all(abs(r$return) < 0.5))
})
