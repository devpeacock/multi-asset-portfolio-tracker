# Mean-variance (Markowitz) portfolio optimisation. The frontier and optimiser
# work on a returns matrix (rows = periods, columns = assets) so they are pure
# and testable; prices_to_returns_matrix() builds that matrix from a long price
# table. Quadratic programs are solved with quadprog::solve.QP.

#' Build an aligned asset returns matrix from a long price table
#'
#' Pivots a long price table to a matrix of periodic returns with one column per
#' ticker, keeping only dates on which *every* requested ticker has a price (so
#' assets with shorter histories shorten the common window rather than introduce
#' gaps).
#'
#' @param prices A long price table with columns `date`, `ticker`, `adjusted`.
#' @param tickers Tickers to include; defaults to all tickers in `prices`.
#' @param method `"simple"` or `"log"` returns.
#' @return A numeric matrix of returns (rows = periods, columns = tickers).
#' @export
prices_to_returns_matrix <- function(prices, tickers = NULL, method = "simple") {
  if (is.null(tickers)) {
    tickers <- sort(unique(prices$ticker))
  }
  sub <- prices[prices$ticker %in% tickers, c("date", "ticker", "adjusted")]
  dates <- sort(unique(sub$date))
  mat <- matrix(NA_real_, nrow = length(dates), ncol = length(tickers),
                dimnames = list(NULL, tickers))
  for (j in seq_along(tickers)) {
    d <- sub[sub$ticker == tickers[j], ]
    mat[match(d$date, dates), j] <- d$adjusted
  }
  mat <- mat[stats::complete.cases(mat), , drop = FALSE]
  if (nrow(mat) < 2L) {
    stop("Not enough overlapping dates to compute returns for the requested tickers.",
         call. = FALSE)
  }
  apply(mat, 2, calc_returns, method = method)
}

# Internal: solve the long/short-constrained minimum-variance QP, optionally
# pinned to a target per-period return. A tiny ridge keeps the covariance matrix
# positive definite for the solver.
solve_qp_weights <- function(Sigma, mu = NULL, target = NULL, allow_short = FALSE) {
  n <- ncol(Sigma)
  Dmat <- 2 * (Sigma + diag(1e-8, n))
  dvec <- rep(0, n)

  # Equality: weights sum to one.
  Amat <- matrix(1, nrow = n, ncol = 1)
  bvec <- 1
  meq <- 1L

  # Equality: target expected return.
  if (!is.null(target)) {
    Amat <- cbind(Amat, mu)
    bvec <- c(bvec, target)
    meq <- 2L
  }
  # Inequality: long-only (weights >= 0).
  if (!allow_short) {
    Amat <- cbind(Amat, diag(n))
    bvec <- c(bvec, rep(0, n))
  }

  sol <- quadprog::solve.QP(Dmat, dvec, Amat, bvec, meq = meq)
  w <- sol$solution
  w[abs(w) < 1e-10] <- 0
  stats::setNames(w, colnames(Sigma))
}

#' Mean-variance efficient frontier
#'
#' Traces the set of minimum-variance portfolios across a range of target
#' returns, using `quadprog`. Long-only by default.
#'
#' @param returns A returns matrix (rows = periods, columns = assets), e.g. from
#'   [prices_to_returns_matrix].
#' @param n_points Number of frontier points to compute.
#' @param allow_short If `FALSE` (default), weights are constrained to be >= 0.
#' @param periods_per_year Periods per year used to annualise the reported
#'   return and risk (252 daily).
#' @return A tibble with one row per frontier point: `ann_return`, `ann_risk`,
#'   `sharpe` (annualised, risk-free 0), and a list-column `weights`.
#' @export
#' @examples
#' r <- prices_to_returns_matrix(sample_prices)
#' ef <- efficient_frontier(r, n_points = 25)
#' head(ef)
efficient_frontier <- function(returns, n_points = 50, allow_short = FALSE,
                               periods_per_year = 252) {
  mu <- colMeans(returns)
  Sigma <- stats::cov(returns)
  targets <- seq(min(mu), max(mu), length.out = n_points)

  rows <- lapply(targets, function(tg) {
    w <- tryCatch(
      solve_qp_weights(Sigma, mu, target = tg, allow_short = allow_short),
      error = function(e) NULL
    )
    if (is.null(w)) {
      return(NULL)
    }
    per_ret <- sum(w * mu)
    per_var <- as.numeric(t(w) %*% Sigma %*% w)
    tibble::tibble(
      ann_return = per_ret * periods_per_year,
      ann_risk = sqrt(per_var * periods_per_year),
      sharpe = per_ret / sqrt(per_var) * sqrt(periods_per_year),
      weights = list(w)
    )
  })
  do.call(rbind, rows)
}

#' Optimise portfolio weights
#'
#' Finds optimal weights for one of three objectives: minimum variance, maximum
#' Sharpe ratio (the tangency portfolio, located by searching the frontier), or
#' minimum variance subject to a target annualised return.
#'
#' @param returns A returns matrix (rows = periods, columns = assets).
#' @param objective `"min_variance"`, `"max_sharpe"`, or `"target_return"`.
#' @param target Required for `"target_return"`: the desired annualised return.
#' @param rf Annual risk-free rate, used in the reported Sharpe ratio.
#' @param allow_short If `FALSE` (default), weights are constrained to be >= 0.
#' @param periods_per_year Periods per year for annualisation (252 daily).
#' @return A list with `weights`, `exp_return`, `risk` (both annualised), and the
#'   annualised `sharpe` ratio.
#' @export
#' @examples
#' r <- prices_to_returns_matrix(sample_prices)
#' optimize_portfolio(r, "min_variance")$weights
optimize_portfolio <- function(returns,
                               objective = c("min_variance", "max_sharpe", "target_return"),
                               target = NULL, rf = 0, allow_short = FALSE,
                               periods_per_year = 252) {
  objective <- match.arg(objective)
  mu <- colMeans(returns)
  Sigma <- stats::cov(returns)

  w <- switch(
    objective,
    min_variance = solve_qp_weights(Sigma, allow_short = allow_short),
    target_return = {
      if (is.null(target)) {
        stop("`target` (an annualised return) is required for 'target_return'.",
             call. = FALSE)
      }
      solve_qp_weights(Sigma, mu, target = target / periods_per_year,
                       allow_short = allow_short)
    },
    max_sharpe = {
      fr <- efficient_frontier(returns, n_points = 100, allow_short = allow_short,
                               periods_per_year = periods_per_year)
      fr$weights[[which.max(fr$sharpe)]]
    }
  )

  per_ret <- sum(w * mu)
  per_var <- as.numeric(t(w) %*% Sigma %*% w)
  list(
    weights = w,
    exp_return = per_ret * periods_per_year,
    risk = sqrt(per_var * periods_per_year),
    sharpe = (per_ret - rf / periods_per_year) / sqrt(per_var) * sqrt(periods_per_year)
  )
}
