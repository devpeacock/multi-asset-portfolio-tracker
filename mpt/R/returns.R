# Return calculations used across the analytics layer. All functions are
# vectorised and operate on plain numeric series, so they compose with the
# Portfolio methods and with the risk metrics in risk.R.

#' Period-over-period returns of a numeric series
#'
#' @param x A time-ordered numeric vector of prices or values.
#' @param method `"simple"` (`x_t / x_{t-1} - 1`) or `"log"` (`log(x_t / x_{t-1})`).
#' @return A numeric vector of length `length(x) - 1`.
#' @export
#' @examples
#' calc_returns(c(100, 110, 99))
calc_returns <- function(x, method = c("simple", "log")) {
  method <- match.arg(method)
  if (!is.numeric(x)) {
    stop("`x` must be numeric.", call. = FALSE)
  }
  if (length(x) < 2L) {
    stop("`x` must have at least two values.", call. = FALSE)
  }
  n <- length(x)
  if (method == "simple") {
    x[-1] / x[-n] - 1
  } else {
    log(x[-1] / x[-n])
  }
}

#' Annualised (geometric) return from a periodic return series
#'
#' @param returns A numeric vector of periodic (e.g. daily) returns.
#' @param periods_per_year Periods per year (252 daily, 52 weekly, 12 monthly).
#' @return The annualised return as a single number.
#' @export
annualize_return <- function(returns, periods_per_year = 252) {
  if (!is.numeric(returns) || length(returns) == 0L) {
    stop("`returns` must be a non-empty numeric vector.", call. = FALSE)
  }
  total_growth <- prod(1 + returns)
  total_growth^(periods_per_year / length(returns)) - 1
}

#' Annualised volatility from a periodic return series
#'
#' @param returns A numeric vector of periodic returns.
#' @param periods_per_year Periods per year (252 daily, 52 weekly, 12 monthly).
#' @return The annualised standard deviation of returns.
#' @export
annualize_volatility <- function(returns, periods_per_year = 252) {
  if (!is.numeric(returns) || length(returns) < 2L) {
    stop("`returns` must have at least two values.", call. = FALSE)
  }
  stats::sd(returns) * sqrt(periods_per_year)
}
