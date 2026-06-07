# Monte Carlo portfolio simulation. The path loop runs in C++ (mc_simulate_cpp);
# mc_simulate_R is a pure-R reference used for validation and benchmarking.
# monte_carlo() fits the return model and summarises the terminal distribution.

# Pure-R reference engine. Uses the same RNG draw order as mc_simulate_cpp() so
# identical seeds give identical results.
mc_simulate_R <- function(mu, L, weights, init_value, horizon, n_sims, keep_paths) {
  n <- length(mu)
  terminal <- numeric(n_sims)
  paths <- if (keep_paths) matrix(0, n_sims, horizon) else NULL
  for (s in seq_len(n_sims)) {
    value <- init_value
    for (t in seq_len(horizon)) {
      z <- stats::rnorm(n)
      r <- mu + as.numeric(L %*% z)
      port_return <- sum(weights * r)
      value <- value * (1 + port_return)
      if (keep_paths) {
        paths[s, t] <- value
      }
    }
    terminal[s] <- value
  }
  list(terminal = terminal, paths = paths)
}

#' Monte Carlo simulation of portfolio outcomes
#'
#' Draws correlated asset returns from a multivariate normal fitted to the
#' held assets' history (mean and Cholesky factor of covariance) and compounds
#' portfolio value over the horizon under the current allocation. Returns the
#' terminal-value distribution with VaR, CVaR and the probability of loss.
#'
#' @param portfolio A [Portfolio].
#' @param horizon Number of trading days to simulate forward (252 ~ one year).
#' @param n_sims Number of simulated paths.
#' @param level Confidence level for VaR/CVaR, in (0, 1).
#' @param keep_paths Whether to keep every path (needed for a fan chart).
#' @param seed Optional integer seed for reproducibility.
#' @param engine `"cpp"` (default, fast) or `"r"` (reference implementation).
#' @return An object of class `"mc_result"`: a list with the simulated
#'   `terminal` values, optional `paths`, `init_value`, `horizon`, `n_sims`,
#'   `level`, and a `summary` (mean, median, 5%/95% quantiles, `var`, `cvar`,
#'   `prob_loss`). VaR and CVaR are reported as losses in value terms.
#' @export
#' @examples
#' p <- Portfolio$new(sample_transactions, sample_prices)
#' set.seed(1)
#' mc <- monte_carlo(p, horizon = 60, n_sims = 500)
#' mc$summary$prob_loss
monte_carlo <- function(portfolio, horizon = 252, n_sims = 10000, level = 0.95,
                        keep_paths = TRUE, seed = NULL, engine = c("cpp", "r")) {
  engine <- match.arg(engine)
  if (!inherits(portfolio, "Portfolio")) {
    stop("`portfolio` must be a Portfolio object.", call. = FALSE)
  }
  if (length(level) != 1L || level <= 0 || level >= 1) {
    stop("`level` must be a single number in (0, 1).", call. = FALSE)
  }

  w_tbl <- portfolio$weights()
  if (nrow(w_tbl) == 0L) {
    stop("Portfolio has no open positions to simulate.", call. = FALSE)
  }
  tickers <- w_tbl$ticker
  init_value <- portfolio$value()

  # Fit the return model on the currently held assets.
  rets <- prices_to_returns_matrix(portfolio$prices, tickers)
  mu <- colMeans(rets)
  Sigma <- stats::cov(rets)
  weights <- w_tbl$weight[match(colnames(rets), w_tbl$ticker)]
  # Lower-triangular Cholesky factor: Sigma = L %*% t(L).
  L <- t(chol(Sigma))

  if (!is.null(seed)) {
    set.seed(seed)
  }
  sim <- if (engine == "cpp") {
    mc_simulate_cpp(mu, L, weights, init_value, horizon, n_sims, keep_paths)
  } else {
    mc_simulate_R(mu, L, weights, init_value, horizon, n_sims, keep_paths)
  }

  terminal <- sim$terminal
  q_alpha <- stats::quantile(terminal, probs = 1 - level, names = FALSE)
  summary <- list(
    init_value = init_value,
    mean = mean(terminal),
    median = stats::median(terminal),
    q05 = stats::quantile(terminal, 0.05, names = FALSE),
    q95 = stats::quantile(terminal, 0.95, names = FALSE),
    var = init_value - q_alpha,
    cvar = init_value - mean(terminal[terminal <= q_alpha]),
    prob_loss = mean(terminal < init_value)
  )

  structure(
    list(terminal = terminal, paths = sim$paths, init_value = init_value,
         horizon = horizon, n_sims = n_sims, level = level, summary = summary),
    class = "mc_result"
  )
}

#' Print a Monte Carlo result
#' @param x An `mc_result` from [monte_carlo].
#' @param ... Unused.
#' @return `x`, invisibly.
#' @export
print.mc_result <- function(x, ...) {
  s <- x$summary
  money <- function(v) formatC(v, format = "f", digits = 2, big.mark = ",")
  cat("<mc_result>", x$n_sims, "paths over", x$horizon, "days\n")
  cat("  Start value:  ", money(s$init_value), "\n")
  cat("  Expected end: ", money(s$mean), "\n")
  cat("  90% interval: [", money(s$q05), ", ", money(s$q95), "]\n", sep = "")
  cat("  VaR (", round(100 * x$level), "%): ", money(s$var), "\n", sep = "")
  cat("  CVaR:         ", money(s$cvar), "\n")
  cat("  P(loss):      ", sprintf("%.1f%%", 100 * s$prob_loss), "\n")
  invisible(x)
}
