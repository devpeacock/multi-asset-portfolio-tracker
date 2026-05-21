test_that("prices_to_returns_matrix builds an aligned, complete matrix", {
  r <- prices_to_returns_matrix(sample_prices)
  expect_true(is.matrix(r))
  expect_equal(ncol(r), length(unique(sample_prices$ticker)))
  expect_setequal(colnames(r), unique(sample_prices$ticker))
  expect_false(anyNA(r))
})

test_that("min-variance weights are valid and minimal-risk", {
  r <- prices_to_returns_matrix(sample_prices)
  mv <- optimize_portfolio(r, "min_variance")
  expect_equal(sum(mv$weights), 1)
  expect_true(all(mv$weights >= -1e-8)) # long-only by default

  ef <- efficient_frontier(r, n_points = 30)
  # The minimum-variance portfolio sits at the left tip of the frontier.
  expect_lte(mv$risk, min(ef$ann_risk) + 1e-3)
})

test_that("max-sharpe has the highest Sharpe on the frontier", {
  r <- prices_to_returns_matrix(sample_prices)
  ms <- optimize_portfolio(r, "max_sharpe")
  ef <- efficient_frontier(r, n_points = 100)
  expect_gte(ms$sharpe, max(ef$sharpe) - 1e-6)
  expect_true(all(ms$weights >= -1e-8))
})

test_that("target_return hits the requested return", {
  r <- prices_to_returns_matrix(sample_prices)
  tr <- optimize_portfolio(r, "target_return", target = 0.20)
  expect_equal(tr$exp_return, 0.20, tolerance = 1e-6)
  expect_error(optimize_portfolio(r, "target_return"), "target")
})

test_that("allowing short positions cannot increase minimum variance", {
  r <- prices_to_returns_matrix(sample_prices)
  long_only <- optimize_portfolio(r, "min_variance", allow_short = FALSE)$risk
  with_shorts <- optimize_portfolio(r, "min_variance", allow_short = TRUE)$risk
  expect_lte(with_shorts, long_only + 1e-8)
})

test_that("efficient_frontier returns a well-formed tibble", {
  r <- prices_to_returns_matrix(sample_prices)
  ef <- efficient_frontier(r, n_points = 10)
  expect_s3_class(ef, "tbl_df")
  expect_true(all(c("ann_return", "ann_risk", "sharpe", "weights") %in% names(ef)))
  expect_true(all(ef$ann_risk > 0))
  # Every frontier portfolio's weights sum to one.
  expect_true(all(abs(vapply(ef$weights, sum, numeric(1)) - 1) < 1e-6))
})
