# Internal assertion helpers used across the package for defensive programming.
# They fail fast with a clear, actionable message and otherwise return their
# input invisibly, so they can be dropped in front of any function body.

#' Assert that a value is a single non-empty string
#'
#' @param x Value to check.
#' @param arg Name used in the error message; defaults to the caller's argument.
#' @return `x`, invisibly, if valid; otherwise stops with an error.
#' @noRd
assert_string <- function(x, arg = deparse(substitute(x))) {
  if (!is.character(x) || length(x) != 1L || is.na(x) || !nzchar(x)) {
    stop(sprintf("`%s` must be a single non-empty string.", arg), call. = FALSE)
  }
  invisible(x)
}

#' Assert that a value is a single finite number
#'
#' @param x Value to check.
#' @param arg Name used in the error message; defaults to the caller's argument.
#' @return `x`, invisibly, if valid; otherwise stops with an error.
#' @noRd
assert_number <- function(x, arg = deparse(substitute(x))) {
  if (!is.numeric(x) || length(x) != 1L || !is.finite(x)) {
    stop(sprintf("`%s` must be a single finite number.", arg), call. = FALSE)
  }
  invisible(x)
}

#' Assert that a value is a single logical flag
#'
#' @param x Value to check.
#' @param arg Name used in the error message; defaults to the caller's argument.
#' @return `x`, invisibly, if valid; otherwise stops with an error.
#' @noRd
assert_flag <- function(x, arg = deparse(substitute(x))) {
  if (!is.logical(x) || length(x) != 1L || is.na(x)) {
    stop(sprintf("`%s` must be a single TRUE or FALSE value.", arg), call. = FALSE)
  }
  invisible(x)
}

#' Assert that a value is one of an allowed set
#'
#' @param x A length-one value to check.
#' @param choices Allowed values.
#' @param arg Name used in the error message; defaults to the caller's argument.
#' @return `x`, invisibly, if valid; otherwise stops with an error.
#' @noRd
assert_choice <- function(x, choices, arg = deparse(substitute(x))) {
  if (length(x) != 1L || !(x %in% choices)) {
    stop(
      sprintf(
        "`%s` must be one of: %s.",
        arg, paste(choices, collapse = ", ")
      ),
      call. = FALSE
    )
  }
  invisible(x)
}
