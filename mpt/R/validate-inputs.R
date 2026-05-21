# Internal validators for the typed objects a Portfolio is built from. Unlike
# import_transactions() (which parses and validates raw CSV text), these operate
# on already-parsed objects and fail early with actionable messages.

#' Validate a typed lot table
#' @noRd
validate_lots <- function(x) {
  if (!is.data.frame(x)) {
    stop("`transactions` must be a data frame of lots.", call. = FALSE)
  }
  if (nrow(x) == 0L) {
    stop("`transactions` has no rows.", call. = FALSE)
  }
  required <- c("ticker", "asset_class", "quantity",
                "buy_date", "buy_price", "sell_date", "sell_price")
  missing_cols <- setdiff(required, names(x))
  if (length(missing_cols) > 0L) {
    stop("`transactions` is missing column(s): ",
         paste(missing_cols, collapse = ", "), call. = FALSE)
  }
  if (!is.character(x$ticker) || anyNA(x$ticker)) {
    stop("`ticker` must be non-missing character.", call. = FALSE)
  }
  if (!inherits(x$buy_date, "Date")) {
    stop("`buy_date` must be a Date.", call. = FALSE)
  }
  if (!inherits(x$sell_date, "Date")) {
    stop("`sell_date` must be a Date (with NA for open lots).", call. = FALSE)
  }
  if (!is.numeric(x$quantity) || any(x$quantity <= 0)) {
    stop("`quantity` must be a positive number in every row.", call. = FALSE)
  }
  if (!is.numeric(x$buy_price) || any(x$buy_price <= 0)) {
    stop("`buy_price` must be a positive number in every row.", call. = FALSE)
  }
  closed <- !is.na(x$sell_date)
  if (any(closed & is.na(x$sell_price))) {
    stop("Closed lots (with a sell_date) must also have a sell_price.", call. = FALSE)
  }
  if (any(closed & x$sell_date < x$buy_date)) {
    stop("`sell_date` must be on or after `buy_date`.", call. = FALSE)
  }
  tibble::as_tibble(x[, required])
}

#' Validate a long price table and that it covers the required tickers
#' @noRd
validate_prices <- function(x, tickers) {
  if (!is.data.frame(x)) {
    stop("`prices` must be a data frame.", call. = FALSE)
  }
  required <- c("date", "ticker", "adjusted")
  missing_cols <- setdiff(required, names(x))
  if (length(missing_cols) > 0L) {
    stop("`prices` is missing column(s): ",
         paste(missing_cols, collapse = ", "), call. = FALSE)
  }
  if (!inherits(x$date, "Date")) {
    stop("`prices$date` must be a Date.", call. = FALSE)
  }
  if (!is.numeric(x$adjusted)) {
    stop("`prices$adjusted` must be numeric.", call. = FALSE)
  }
  missing_tickers <- setdiff(unique(tickers), unique(x$ticker))
  if (length(missing_tickers) > 0L) {
    stop("No price history for ticker(s): ",
         paste(missing_tickers, collapse = ", "), call. = FALSE)
  }
  tibble::as_tibble(x[, required])
}
