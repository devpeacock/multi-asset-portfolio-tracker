#' Supported asset classes
#'
#' The asset-class identifiers recognised across the package: used to validate
#' imported transactions and to drive class-based allocation.
#'
#' @return A character vector.
#' @export
#'
#' @examples
#' supported_asset_classes()
supported_asset_classes <- function() {
  c("equity", "etf", "bond", "cash", "crypto", "commodity")
}
