# Portfolio: the package's central object. Built from a transaction list (lots)
# and a daily price history, it derives positions, valuation, allocation and
# profit/loss over each lot's entry->exit window, so the portfolio's composition
# changes through time exactly as the transactions dictate.

#' A multi-asset portfolio built from a transaction list
#'
#' `Portfolio` is an [R6][R6::R6Class] class describing a portfolio as a list of
#' lots (see [import_transactions]). Each lot is held from its `buy_date` up to
#' — but not including — its `sell_date`; open lots are held through the end of
#' the available price history. Positions, value, allocation and profit/loss are
#' all derived from the lots and a daily price history, so they reflect the real
#' entry and exit timing rather than a static snapshot.
#'
#' @examples
#' p <- Portfolio$new(sample_transactions, sample_prices, name = "Demo")
#' p
#' p$value()
#' p$allocation("class")
#' p$pnl()
#' @export
Portfolio <- R6::R6Class(
  "Portfolio",
  private = list(
    .lots = NULL,
    .prices = NULL,

    # Default a missing date to the latest available price date.
    resolve_date = function(on_date) {
      if (is.null(on_date)) {
        return(max(private$.prices$date))
      }
      d <- as.Date(on_date)
      if (is.na(d)) {
        stop("`on_date` is not a valid date.", call. = FALSE)
      }
      d
    },

    # Most recent adjusted price per ticker on or before `on_date`.
    prices_asof = function(on_date) {
      px <- private$.prices[private$.prices$date <= on_date, , drop = FALSE]
      if (nrow(px) == 0L) {
        return(data.frame(ticker = character(), adjusted = numeric(),
                          stringsAsFactors = FALSE))
      }
      px <- px[order(px$date), , drop = FALSE]
      keep <- !duplicated(px$ticker, fromLast = TRUE)
      data.frame(ticker = px$ticker[keep], adjusted = px$adjusted[keep],
                 stringsAsFactors = FALSE)
    }
  ),

  active = list(
    #' @field tickers Distinct tickers appearing in the lots (read-only).
    tickers = function() unique(private$.lots$ticker),
    #' @field n_lots Number of lots (read-only).
    n_lots  = function() nrow(private$.lots),
    #' @field lots The validated lot table (read-only).
    lots    = function() private$.lots,
    #' @field prices The aligned daily price history (read-only).
    prices  = function() private$.prices
  ),

  public = list(
    #' @field name Human-readable portfolio name.
    name = NULL,

    #' @description Construct and validate a portfolio.
    #' @param transactions A lot table (see [import_transactions]) with columns
    #'   `ticker`, `asset_class`, `quantity`, `buy_date`, `buy_price`,
    #'   `sell_date`, `sell_price`.
    #' @param prices A long daily price history with columns `date`, `ticker`,
    #'   `adjusted`, covering every ticker in `transactions`.
    #' @param name Portfolio name.
    #' @return A new `Portfolio` object.
    initialize = function(transactions, prices, name = "My Portfolio") {
      assert_string(name)
      private$.lots <- validate_lots(transactions)
      private$.prices <- validate_prices(prices, private$.lots$ticker)
      self$name <- name
      invisible(self)
    },

    #' @description Quantity held per ticker on a given date.
    #' @param on_date Date or date string; defaults to the latest price date.
    #' @return A tibble with columns `ticker` and `quantity`.
    positions = function(on_date = NULL) {
      on_date <- private$resolve_date(on_date)
      lots <- private$.lots
      held <- lots$buy_date <= on_date &
        (is.na(lots$sell_date) | on_date < lots$sell_date)
      if (!any(held)) {
        return(tibble::tibble(ticker = character(), quantity = numeric()))
      }
      agg <- stats::aggregate(quantity ~ ticker,
                              data = lots[held, , drop = FALSE], FUN = sum)
      tibble::as_tibble(agg[order(agg$ticker), , drop = FALSE])
    },

    #' @description Total mark-to-market value on a given date.
    #' @param on_date Date or date string; defaults to the latest price date.
    #' @return A single numeric value.
    value = function(on_date = NULL) {
      on_date <- private$resolve_date(on_date)
      pos <- self$positions(on_date)
      if (nrow(pos) == 0L) {
        return(0)
      }
      m <- merge(pos, private$prices_asof(on_date), by = "ticker")
      sum(m$quantity * m$adjusted)
    },

    #' @description Daily portfolio value over its active window.
    #' @return A tibble with columns `date` and `value`.
    value_series = function() {
      joined <- merge(private$.lots, private$.prices, by = "ticker")
      held <- joined[joined$date >= joined$buy_date &
                       (is.na(joined$sell_date) | joined$date < joined$sell_date),
                     , drop = FALSE]
      held$lot_value <- held$quantity * held$adjusted
      vs <- stats::aggregate(lot_value ~ date, data = held, FUN = sum)
      vs <- vs[order(vs$date), , drop = FALSE]
      tibble::tibble(date = vs$date, value = vs$lot_value)
    },

    #' @description Daily time-weighted return series, adjusted for the cash
    #'   flows from buys and sells so it measures investment performance rather
    #'   than capital added or withdrawn. On each date the net flow (buys minus
    #'   sells, priced at the trade-day close) is removed before comparing to the
    #'   previous day's value.
    #' @param method `"simple"` or `"log"`.
    #' @return A tibble with columns `date` and `return`.
    returns = function(method = c("simple", "log")) {
      method <- match.arg(method)
      vs <- self$value_series()
      if (nrow(vs) < 2L) {
        return(tibble::tibble(date = as.Date(character()), return = numeric()))
      }
      lots <- private$.lots
      lots$buy_amount <- lots$quantity * lots$buy_price
      buys <- stats::aggregate(buy_amount ~ buy_date, data = lots, FUN = sum)
      inflow <- buys$buy_amount[match(vs$date, buys$buy_date)]
      inflow[is.na(inflow)] <- 0

      outflow <- rep(0, nrow(vs))
      closed <- lots[!is.na(lots$sell_date), , drop = FALSE]
      if (nrow(closed) > 0L) {
        closed$sell_amount <- closed$quantity * closed$sell_price
        sells <- stats::aggregate(sell_amount ~ sell_date, data = closed, FUN = sum)
        matched <- sells$sell_amount[match(vs$date, sells$sell_date)]
        matched[is.na(matched)] <- 0
        outflow <- matched
      }

      flow <- inflow - outflow
      n <- nrow(vs)
      r <- (vs$value[-1] - flow[-1]) / vs$value[-n] - 1
      if (method == "log") {
        r <- log(1 + r)
      }
      tibble::tibble(date = vs$date[-1], return = r)
    },

    #' @description Value-based portfolio weights per ticker on a date.
    #' @param on_date Date or date string; defaults to the latest price date.
    #' @return A tibble with columns `ticker` and `weight`.
    weights = function(on_date = NULL) {
      on_date <- private$resolve_date(on_date)
      pos <- self$positions(on_date)
      if (nrow(pos) == 0L) {
        return(tibble::tibble(ticker = character(), weight = numeric()))
      }
      m <- merge(pos, private$prices_asof(on_date), by = "ticker")
      m$val <- m$quantity * m$adjusted
      tibble::tibble(ticker = m$ticker, weight = m$val / sum(m$val))
    },

    #' @description Current weights aggregated by asset or by asset class.
    #' @param by Either `"asset"` (per ticker) or `"class"` (per asset class).
    #' @return A tibble of weights.
    allocation = function(by = c("asset", "class")) {
      by <- match.arg(by)
      w <- self$weights()
      if (by == "asset" || nrow(w) == 0L) {
        return(w)
      }
      classes <- unique(private$.lots[, c("ticker", "asset_class")])
      m <- merge(w, classes, by = "ticker")
      agg <- stats::aggregate(weight ~ asset_class, data = m, FUN = sum)
      tibble::as_tibble(agg[order(-agg$weight), , drop = FALSE])
    },

    #' @description Realised and unrealised profit/loss per ticker.
    #' @return A tibble with columns `ticker`, `realized`, `unrealized`, `total`.
    pnl = function() {
      lots <- private$.lots
      latest <- private$prices_asof(max(private$.prices$date))
      price_map <- stats::setNames(latest$adjusted, latest$ticker)

      realized <- ifelse(is.na(lots$sell_price), 0,
                         lots$quantity * (lots$sell_price - lots$buy_price))
      unrealized <- ifelse(is.na(lots$sell_price),
                          lots$quantity * (price_map[lots$ticker] - lots$buy_price),
                          0)
      df <- data.frame(ticker = lots$ticker, realized = realized,
                       unrealized = unrealized, stringsAsFactors = FALSE)
      agg <- stats::aggregate(cbind(realized, unrealized) ~ ticker,
                              data = df, FUN = sum)
      agg$total <- agg$realized + agg$unrealized
      tibble::as_tibble(agg[order(-agg$total), , drop = FALSE])
    }
  )
)

#' Print a portfolio
#' @param x A [Portfolio].
#' @param ... Unused.
#' @return `x`, invisibly.
#' @export
print.Portfolio <- function(x, ...) {
  cat("<Portfolio>", x$name, "\n")
  cat("  Lots:", x$n_lots, " Tickers:", length(x$tickers), "\n")
  cat("  Current value:",
      formatC(x$value(), format = "f", digits = 2, big.mark = ","), "\n")
  w <- x$weights()
  if (nrow(w) > 0L) {
    w <- w[order(-w$weight), , drop = FALSE]
    top <- utils::head(w, 3L)
    cat("  Top positions:",
        paste(sprintf("%s %.1f%%", top$ticker, 100 * top$weight), collapse = ", "),
        "\n")
  }
  invisible(x)
}

#' Summarise a portfolio
#' @param object A [Portfolio].
#' @param ... Unused.
#' @return A named list with the portfolio's value and realised, unrealised and
#'   total profit/loss.
#' @export
summary.Portfolio <- function(object, ...) {
  pnl <- object$pnl()
  list(
    name = object$name,
    n_lots = object$n_lots,
    value = object$value(),
    realized_pnl = sum(pnl$realized),
    unrealized_pnl = sum(pnl$unrealized),
    total_pnl = sum(pnl$total)
  )
}
