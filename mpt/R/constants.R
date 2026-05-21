#' Supported asset classes
#'
#' Returns the set of asset classes recognised throughout the package. This is
#' the single source of truth used when validating imported holdings and when
#' constructing `Asset` objects, so that the accepted values never drift apart
#' between different parts of the package.
#'
#' @return A character vector of supported asset-class identifiers.
#' @export
#'
#' @examples
#' supported_asset_classes()
supported_asset_classes <- function() {
  c("equity", "etf", "bond", "cash", "crypto", "commodity")
}
