test_that("the C++ and R engines agree for the same seed", {
  p <- Portfolio$new(sample_transactions, sample_prices)
  set.seed(7)
  a <- monte_carlo(p, horizon = 30, n_sims = 100, engine = "cpp", keep_paths = FALSE)
  set.seed(7)
  b <- monte_carlo(p, horizon = 30, n_sims = 100, engine = "r", keep_paths = FALSE)
  expect_equal(a$terminal, b$terminal, tolerance = 1e-6)
})

test_that("monte_carlo returns a well-formed result", {
  p <- Portfolio$new(sample_transactions, sample_prices)
  set.seed(1)
  mc <- monte_carlo(p, horizon = 30, n_sims = 200)

  expect_s3_class(mc, "mc_result")
  expect_length(mc$terminal, 200L)
  expect_equal(dim(mc$paths), c(200L, 30L))
  expect_equal(mc$summary$init_value, p$value())
  expect_gte(mc$summary$prob_loss, 0)
  expect_lte(mc$summary$prob_loss, 1)
  # Expected-shortfall loss is at least the VaR loss.
  expect_gte(mc$summary$cvar, mc$summary$var)
})

test_that("each path ends at its terminal value", {
  p <- Portfolio$new(sample_transactions, sample_prices)
  set.seed(2)
  mc <- monte_carlo(p, horizon = 20, n_sims = 50, keep_paths = TRUE)
  expect_equal(mc$paths[, 20], mc$terminal)
})

test_that("monte_carlo validates its input", {
  p <- Portfolio$new(sample_transactions, sample_prices)
  expect_error(monte_carlo(p, level = 1.2), "in \\(0, 1\\)")
  expect_error(monte_carlo(list()), "Portfolio")
})
