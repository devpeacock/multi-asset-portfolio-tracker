# Risk and performance metrics. Each function takes a plain numeric return
# series (e.g. from Portfolio$returns()) so they can be reused for the whole
# portfolio, a single asset, or any benchmark.

# Internal: a usable return series is numeric, length >= 2, and complete.
validate_returns <- function(x, arg = deparse(substitute(x))) {
  if (!is.numeric(x) || length(x) < 2L || anyNA(x)) {
    stop(sprintf(
      "`%s` must be a numeric vector of length >= 2 with no missing values.", arg
    ), call. = FALSE)
  }
  invisible(x)
}

#' Annualised Sharpe ratio
#'
#' Excess return per unit of total volatility.
#'
#' @param returns A numeric vector of periodic returns.
#' @param rf Annual risk-free rate (converted to per-period internally).
#' @param periods_per_year Periods per year (252 daily, 52 weekly, 12 monthly).
#' @return The annualised Sharpe ratio.
#' @export
sharpe_ratio <- function(returns, rf = 0, periods_per_year = 252) {
  validate_returns(returns)
  excess <- returns - rf / periods_per_year
  s <- stats::sd(returns)
  if (s == 0) {
    return(NA_real_)
  }
  mean(excess) / s * sqrt(periods_per_year)
}

#' Annualised Sortino ratio
#'
#' Like the Sharpe ratio, but penalises only downside (negative) deviation.
#'
#' @param returns A numeric vector of periodic returns.
#' @param rf Annual risk-free rate (converted to per-period internally).
#' @param periods_per_year Periods per year (252 daily, 52 weekly, 12 monthly).
#' @return The annualised Sortino ratio, or `NA` if there is no downside.
#' @export
sortino_ratio <- function(returns, rf = 0, periods_per_year = 252) {
  validate_returns(returns)
  excess <- returns - rf / periods_per_year
  downside <- excess[excess < 0]
  if (length(downside) == 0L) {
    return(NA_real_)
  }
  downside_dev <- sqrt(mean(downside^2))
  if (downside_dev == 0) {
    return(NA_real_)
  }
  mean(excess) / downside_dev * sqrt(periods_per_year)
}

#' Maximum drawdown of a value series
#'
#' The largest peak-to-trough decline, reported as a positive fraction.
#'
#' @param values A time-ordered numeric vector of portfolio values (all > 0).
#' @return A list with `max_drawdown` (a positive fraction, e.g. 0.35 for a 35%
#'   decline), `peak_index`, and `trough_index`.
#' @export
max_drawdown <- function(values) {
  if (!is.numeric(values) || length(values) < 1L || anyNA(values)) {
    stop("`values` must be a complete numeric vector.", call. = FALSE)
  }
  running_max <- cummax(values)
  drawdowns <- (values - running_max) / running_max
  trough <- which.min(drawdowns)
  peak <- which.max(values[seq_len(trough)])
  list(
    max_drawdown = -min(drawdowns),
    peak_index = peak,
    trough_index = trough
  )
}

#' Value at Risk (VaR)
#'
#' The loss at a given confidence level, reported as a positive fraction.
#'
#' @param returns A numeric vector of periodic returns.
#' @param level Confidence level in (0, 1), e.g. 0.95.
#' @param method `"historical"` (empirical quantile) or `"gaussian"`
#'   (mean/variance, normal assumption).
#' @return The VaR as a positive fraction (a 0.04 result means a 4% loss).
#' @export
value_at_risk <- function(returns, level = 0.95,
                          method = c("historical", "gaussian")) {
  validate_returns(returns)
  if (length(level) != 1L || level <= 0 || level >= 1) {
    stop("`level` must be a single number in (0, 1).", call. = FALSE)
  }
  method <- match.arg(method)
  alpha <- 1 - level
  q <- if (method == "historical") {
    stats::quantile(returns, probs = alpha, names = FALSE)
  } else {
    mean(returns) + stats::qnorm(alpha) * stats::sd(returns)
  }
  -q
}

#' Conditional Value at Risk (Expected Shortfall)
#'
#' The average loss in the worst `(1 - level)` tail, as a positive fraction.
#'
#' @param returns A numeric vector of periodic returns.
#' @param level Confidence level in (0, 1), e.g. 0.95.
#' @return The expected shortfall as a positive fraction.
#' @export
conditional_var <- function(returns, level = 0.95) {
  validate_returns(returns)
  if (length(level) != 1L || level <= 0 || level >= 1) {
    stop("`level` must be a single number in (0, 1).", call. = FALSE)
  }
  alpha <- 1 - level
  threshold <- stats::quantile(returns, probs = alpha, names = FALSE)
  tail_losses <- returns[returns <= threshold]
  -mean(tail_losses)
}

#' Beta relative to a market series
#'
#' Sensitivity of an asset (or portfolio) to a market benchmark.
#'
#' @param asset_returns,market_returns Numeric return series of equal length.
#' @return The beta coefficient.
#' @export
beta <- function(asset_returns, market_returns) {
  validate_returns(asset_returns)
  validate_returns(market_returns)
  if (length(asset_returns) != length(market_returns)) {
    stop("`asset_returns` and `market_returns` must have the same length.",
         call. = FALSE)
  }
  stats::cov(asset_returns, market_returns) / stats::var(market_returns)
}
