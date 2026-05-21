# A transparent, defensible portfolio "quality score" on a 0-100 scale. It
# blends three components, each mapped to [0, 1] and explainable in one
# sentence: risk-adjusted return (Sharpe), diversification (Herfindahl /
# effective number of holdings), and resilience (historical max drawdown).

#' Portfolio quality score (0-100)
#'
#' A composite score blending three equally weighted components, each scaled to
#' \[0, 1\]:
#' * **Sharpe** — annualised Sharpe ratio, divided by `sharpe_cap` and clamped
#'   (a Sharpe of `sharpe_cap` or more scores 1).
#' * **Diversification** — based on the Herfindahl index of current weights:
#'   the effective number of holdings `1 / sum(w^2)` rescaled so equal weights
#'   score 1 and a single position scores 0.
#' * **Drawdown** — `1 - min(max_drawdown / drawdown_threshold, 1)`, so a flat
#'   equity curve scores 1 and a drawdown of `drawdown_threshold` scores 0.
#'
#' @param portfolio A [Portfolio].
#' @param component_weights Length-3 numeric weight for the Sharpe,
#'   diversification, and drawdown components (rescaled to sum to 1).
#' @param drawdown_threshold The drawdown that maps to a zero drawdown score.
#' @param sharpe_cap The Sharpe ratio that maps to a full Sharpe score.
#' @param periods_per_year Periods per year for annualisation (252 daily).
#' @return A list with the overall `score` (0-100), the three `components`
#'   (each in \[0, 1\]), and the underlying `detail` (raw Sharpe, Herfindahl
#'   index, effective number of holdings, and max drawdown).
#' @export
#' @examples
#' p <- Portfolio$new(sample_transactions, sample_prices)
#' portfolio_quality_score(p)$score
portfolio_quality_score <- function(portfolio,
                                    component_weights = c(1 / 3, 1 / 3, 1 / 3),
                                    drawdown_threshold = 0.5,
                                    sharpe_cap = 3,
                                    periods_per_year = 252) {
  if (!inherits(portfolio, "Portfolio")) {
    stop("`portfolio` must be a Portfolio object.", call. = FALSE)
  }
  if (length(component_weights) != 3L || any(component_weights < 0) ||
      sum(component_weights) == 0) {
    stop("`component_weights` must be three non-negative numbers, not all zero.",
         call. = FALSE)
  }
  cw <- component_weights / sum(component_weights)

  # Risk-adjusted return.
  sr <- sharpe_ratio(portfolio$returns()$return, periods_per_year = periods_per_year)
  f_sharpe <- min(max(sr, 0) / sharpe_cap, 1)

  # Diversification via the Herfindahl index of current weights.
  w <- portfolio$weights()$weight
  n <- length(w)
  hhi <- sum(w^2)
  effective_n <- 1 / hhi
  f_div <- if (n <= 1L) 0 else min(max((effective_n - 1) / (n - 1), 0), 1)

  # Resilience via historical maximum drawdown.
  mdd <- max_drawdown(portfolio$value_series()$value)$max_drawdown
  f_dd <- 1 - min(mdd / drawdown_threshold, 1)

  components <- c(sharpe = f_sharpe, diversification = f_div, drawdown = f_dd)
  list(
    score = 100 * sum(cw * components),
    components = components,
    detail = list(sharpe = sr, hhi = hhi, effective_n = effective_n,
                  max_drawdown = mdd)
  )
}
