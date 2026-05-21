#' Sample multi-asset daily prices
#'
#' Real historical daily adjusted-close prices for a 30-asset demonstration
#' universe (large-cap US equities across sectors, gold and silver, and three
#' cryptocurrencies), fetched once from Yahoo Finance and bundled so the package
#' and its dashboard work offline and reproducibly. Series are aligned to a
#' common US-equity trading calendar; assets that listed later (for example
#' Palantir, from 2020-09) carry a shorter history. See [sample_assets] for the
#' accompanying metadata and `data-raw/sample_data.R` for how it was built.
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
#' A simulated broker-style transaction history for the assets in
#' [sample_prices], used to demonstrate and test the portfolio tracker. Each row
#' is one position (lot): bought on `buy_date` at `buy_price` and, if closed,
#' sold on `sell_date` at `sell_price`. Empty (`NA`) sell fields mark a position
#' still open at the end of the sample. Prices are real historical adjusted
#' closes, so realised profit and loss is consistent with the price history. The
#' lots are a simulated rotating history over 2024-2025 that cycles through the
#' 30-asset universe (holding at most 12 names at once) rather than churning a
#' few. See `data-raw/sample_transactions.R` for how it was built; an equivalent
#' CSV ships in `inst/extdata/sample_transactions.csv`.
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
