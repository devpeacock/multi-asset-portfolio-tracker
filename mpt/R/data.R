#' Sample multi-asset daily prices
#'
#' Real daily adjusted-close prices from Yahoo Finance for a 30-asset universe
#' (large-cap US equities, gold, silver, three cryptocurrencies). Bundled so
#' the package works offline. Aligned to the US-equity trading calendar;
#' assets that listed later (e.g. Palantir from 2020-09) have shorter history.
#' See [sample_assets] for metadata and `data-raw/sample_data.R` for the build.
#'
#' @format A tidy `tibble` with 44,983 rows and 3 columns:
#' \describe{
#'   \item{date}{Trading date (`Date`).}
#'   \item{ticker}{Yahoo Finance ticker symbol (`character`).}
#'   \item{adjusted}{Adjusted close price in USD (`numeric`).}
#' }
#' @source Yahoo Finance, retrieved with the \pkg{quantmod} package.
"sample_prices"

#' Sample asset metadata
#'
#' Descriptive metadata for the 30 assets in [sample_prices]: a human-readable
#' name and the asset class used throughout the package (one of the values
#' returned by [supported_asset_classes]).
#'
#' @format A `tibble` with 30 rows and 3 columns:
#' \describe{
#'   \item{ticker}{Yahoo Finance ticker symbol (`character`).}
#'   \item{name}{Human-readable asset name (`character`).}
#'   \item{asset_class}{Asset class; one of [supported_asset_classes] (`character`).}
#' }
"sample_assets"

#' Sample transaction list (broker-style lots)
#'
#' A simulated broker-style transaction history over 2024-2025 for the assets
#' in [sample_prices]. Each row is a lot: bought on `buy_date` at `buy_price`
#' and, if closed, sold on `sell_date` at `sell_price` (`NA` sell fields mean
#' the position is still open). Buy/sell prices come from the real `sample_prices`
#' history. The lots rotate through the 30-asset universe (at most 12 concurrent
#' tickers). See `data-raw/sample_transactions.R` for the build script;
#' `inst/extdata/sample_transactions.csv` ships the same data as CSV.
#'
#' @format A `tibble` with 100 rows and 7 columns:
#' \describe{
#'   \item{ticker}{Asset ticker symbol (`character`).}
#'   \item{asset_class}{Asset class; one of [supported_asset_classes] (`character`).}
#'   \item{quantity}{Number of units held in the lot (`numeric`).}
#'   \item{buy_date}{Entry (purchase) date (`Date`).}
#'   \item{buy_price}{Entry price per unit in USD (`numeric`).}
#'   \item{sell_date}{Exit (sale) date, or `NA` if the position is still open (`Date`).}
#'   \item{sell_price}{Exit price per unit in USD, or `NA` if still open (`numeric`).}
#' }
"sample_transactions"
