#' Launch the portfolio analytics dashboard
#'
#' Starts the bundled Shiny dashboard: a modern, dark "quant terminal" interface
#' for exploring a portfolio (overview, allocation, performance, risk,
#' optimisation, and Monte Carlo). The dashboard's packages are optional
#' (declared in `Suggests`); this function checks they are installed and gives
#' an actionable message if not.
#'
#' @param ... Passed on to [shiny::runApp()] (e.g. `launch.browser`, `port`).
#' @return Invisibly `NULL`; called for the side effect of running the app.
#' @export
run_dashboard <- function(...) {
  needed <- c("shiny", "shinydashboard", "ggplot2", "plotly", "DT", "scales")
  missing <- needed[!vapply(needed, requireNamespace, logical(1), quietly = TRUE)]
  if (length(missing) > 0L) {
    stop(
      "The dashboard needs these packages: ", paste(missing, collapse = ", "),
      ".\nInstall them with install.packages(c(",
      paste(sprintf('"%s"', missing), collapse = ", "), ")).",
      call. = FALSE
    )
  }

  app_dir <- system.file("app", package = "mpt")
  if (!nzchar(app_dir)) {
    stop("Could not locate the dashboard app directory in the installed package.",
         call. = FALSE)
  }
  shiny::runApp(app_dir, ...)
}
