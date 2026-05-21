#' Import a transaction list from a CSV file
#'
#' Reads and validates a broker-style transaction list, where each row is one
#' position (lot): bought on `buy_date` at `buy_price` and, if closed, sold on
#' `sell_date` at `sell_price`. A lot with empty `sell_date` *and* `sell_price`
#' is treated as still open. This is the entry point used to feed a `Portfolio`;
#' an example file ships in `system.file("extdata", "sample_transactions.csv",
#' package = "mpt")`.
#'
#' Validation is deliberately strict and fails early with actionable messages:
#' the required columns must be present, `quantity` and prices must be positive
#' numbers, dates must parse, each lot must be either fully closed or fully open
#' (never half), `sell_date` must not precede `buy_date`, and `asset_class`
#' (if supplied) must be one of [supported_asset_classes].
#'
#' @param path Path to the CSV file. Required columns: `ticker`, `quantity`,
#'   `buy_date`, `buy_price`. Optional columns: `asset_class`, `sell_date`,
#'   `sell_price`.
#' @param date_format Format used to parse `buy_date` and `sell_date`
#'   (passed to [as.Date()]). Defaults to `"%Y-%m-%d"`.
#'
#' @return A validated [tibble][tibble::tibble] of lots with columns `ticker`,
#'   `asset_class`, `quantity`, `buy_date`, `buy_price`, `sell_date`,
#'   `sell_price`. Open lots have `NA` in `sell_date` and `sell_price`.
#' @export
#'
#' @examples
#' path <- system.file("extdata", "sample_transactions.csv", package = "mpt")
#' import_transactions(path)
import_transactions <- function(path, date_format = "%Y-%m-%d") {
  assert_string(path)
  if (!file.exists(path)) {
    stop("File not found: ", path, call. = FALSE)
  }

  raw <- tryCatch(
    utils::read.csv(path, stringsAsFactors = FALSE, na.strings = c("", "NA")),
    error = function(e) {
      stop("Could not read CSV at '", path, "': ", conditionMessage(e), call. = FALSE)
    }
  )
  if (nrow(raw) == 0L) {
    stop("Transaction file is empty: ", path, call. = FALSE)
  }

  required <- c("ticker", "quantity", "buy_date", "buy_price")
  missing_cols <- setdiff(required, names(raw))
  if (length(missing_cols) > 0L) {
    stop("Missing required column(s): ", paste(missing_cols, collapse = ", "),
         call. = FALSE)
  }

  # ticker: a non-empty string in every row.
  if (!is.character(raw$ticker) || anyNA(raw$ticker) || any(!nzchar(raw$ticker))) {
    stop("`ticker` must be a non-empty string in every row.", call. = FALSE)
  }

  # quantity and buy_price: positive finite numbers.
  raw$quantity  <- suppressWarnings(as.numeric(raw$quantity))
  raw$buy_price <- suppressWarnings(as.numeric(raw$buy_price))
  if (anyNA(raw$quantity) || any(raw$quantity <= 0)) {
    stop("`quantity` must be a positive number in every row.", call. = FALSE)
  }
  if (anyNA(raw$buy_price) || any(raw$buy_price <= 0)) {
    stop("`buy_price` must be a positive number in every row.", call. = FALSE)
  }

  # buy_date: parseable with the given format.
  raw$buy_date <- as.Date(as.character(raw$buy_date), format = date_format)
  if (anyNA(raw$buy_date)) {
    stop("`buy_date` could not be parsed with format '", date_format,
         "' in every row.", call. = FALSE)
  }

  # Optional exit columns: absent columns mean every lot is open.
  if (!"sell_date" %in% names(raw))  raw$sell_date  <- NA_character_
  if (!"sell_price" %in% names(raw)) raw$sell_price <- NA_real_
  raw$sell_date  <- as.Date(as.character(raw$sell_date), format = date_format)
  raw$sell_price <- suppressWarnings(as.numeric(raw$sell_price))

  # A lot must be fully closed (both sell fields) or fully open (neither).
  has_date  <- !is.na(raw$sell_date)
  has_price <- !is.na(raw$sell_price)
  inconsistent <- which(has_date != has_price)
  if (length(inconsistent) > 0L) {
    stop("Each lot must have BOTH sell_date and sell_price (closed) or NEITHER ",
         "(open). Inconsistent row(s): ", paste(inconsistent, collapse = ", "),
         call. = FALSE)
  }
  closed <- has_date & has_price
  if (any(closed & raw$sell_price <= 0)) {
    stop("`sell_price` must be positive for closed lots.", call. = FALSE)
  }
  bad_order <- which(closed & raw$sell_date < raw$buy_date)
  if (length(bad_order) > 0L) {
    stop("`sell_date` must be on or after `buy_date`. Offending row(s): ",
         paste(bad_order, collapse = ", "), call. = FALSE)
  }

  # asset_class: validate against the allowed set, or default with a warning.
  allowed <- supported_asset_classes()
  if (!"asset_class" %in% names(raw)) {
    warning("No `asset_class` column found; defaulting all lots to \"equity\". ",
            "Add an `asset_class` column for correct allocation by class.",
            call. = FALSE)
    raw$asset_class <- "equity"
  } else {
    bad <- !(raw$asset_class %in% allowed)
    if (any(bad)) {
      stop("`asset_class` must be one of: ", paste(allowed, collapse = ", "),
           ". Offending value(s): ",
           paste(unique(raw$asset_class[bad]), collapse = ", "), call. = FALSE)
    }
  }

  tibble::tibble(
    ticker      = raw$ticker,
    asset_class = raw$asset_class,
    quantity    = raw$quantity,
    buy_date    = raw$buy_date,
    buy_price   = raw$buy_price,
    sell_date   = raw$sell_date,
    sell_price  = raw$sell_price
  )
}
