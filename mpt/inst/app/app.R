# =============================================================================
# mpt - Multi-Asset Portfolio Tracker dashboard
# A dark, high-contrast "modernised Bloomberg terminal" interface over the mpt
# analytical engine. Launched via mpt::run_dashboard().
#
# Structure follows the course's Shiny zones:
#   Zone 1 - setup, helpers, theme (run once, outside server)
#   Zone 2 - reactive intermediates (one per session, reused by many outputs)
#   Zone 3 - render*() outputs
# =============================================================================

# ---- Zone 1: setup -----------------------------------------------------------
library(shiny)
library(shinydashboard)
library(ggplot2)
library(plotly)
library(DT)
library(mpt)

# Design tokens (mirror inst/app/www/custom.css).
COL <- list(
  base = "#0A0B0D", surface = "#121417", elev = "#1A1D22", border = "#262A30",
  text = "#EAEDF0", text2 = "#8B929E", amber = "#FFB000", cyan = "#2DD4BF",
  gain = "#16C784", loss = "#FF4D4D"
)
class_colors <- c(equity = "#38BDF8", etf = "#818CF8", bond = "#16C784",
                  cash = "#8B929E", crypto = "#C084FC", commodity = "#F7C948")

# Formatters.
fmt_money  <- function(x) paste0("$", formatC(x, format = "f", digits = 0, big.mark = ","))
fmt_money2 <- function(x) paste0("$", formatC(x, format = "f", digits = 2, big.mark = ","))
fmt_pct    <- function(x, d = 1) paste0(formatC(100 * x, format = "f", digits = d), "%")
fmt_signed <- function(x) paste0(if (x >= 0) "+" else "-", fmt_money(abs(x)))
sign_class <- function(x) if (x >= 0) "gain" else "loss"

# Unified dark ggplot theme.
theme_quant <- function() {
  theme_minimal(base_size = 13) +
    theme(
      plot.background  = element_rect(fill = COL$surface, color = NA),
      panel.background = element_rect(fill = COL$surface, color = NA),
      panel.grid.major = element_line(color = COL$border, linewidth = 0.3),
      panel.grid.minor = element_blank(),
      text = element_text(color = COL$text2),
      axis.text = element_text(color = COL$text2),
      legend.background = element_rect(fill = COL$surface, color = NA),
      legend.key = element_rect(fill = COL$surface, color = NA)
    )
}

# Unified dark plotly layout.
plotly_dark <- function(p, ytitle = "", xtitle = "") {
  p |>
    layout(
      paper_bgcolor = COL$surface, plot_bgcolor = COL$surface,
      font = list(color = COL$text2, family = "JetBrains Mono, Consolas, monospace", size = 12),
      xaxis = list(gridcolor = COL$border, zerolinecolor = COL$border,
                   linecolor = COL$border, title = xtitle),
      yaxis = list(gridcolor = COL$border, zerolinecolor = COL$border,
                   linecolor = COL$border, title = ytitle),
      margin = list(l = 60, r = 20, t = 24, b = 44),
      legend = list(bgcolor = "rgba(0,0,0,0)", font = list(color = COL$text2)),
      hoverlabel = list(bgcolor = COL$elev, font = list(color = COL$text))
    ) |>
    config(displayModeBar = FALSE)
}

# A KPI value box.
kpi_box <- function(label, value, sub = NULL, sub_class = "") {
  div(class = "mpt-kpi",
      div(class = "kpi-label", label),
      div(class = "kpi-value", value),
      if (!is.null(sub)) div(class = paste("kpi-delta", sub_class), sub))
}

# No default portfolio: the dashboard starts empty until the user uploads a
# transaction CSV (or loads the bundled example) from the empty-state screen.

# ---- UI ----------------------------------------------------------------------
ui <- dashboardPage(
  skin = "black",
  dashboardHeader(title = HTML('mpt<span class="logo-dot">.</span>')),
  dashboardSidebar(
    sidebarMenu(
      id = "tab",
      menuItem("Overview",     tabName = "overview",     icon = icon("gauge-high")),
      menuItem("Allocation",   tabName = "allocation",   icon = icon("chart-pie")),
      menuItem("Performance",  tabName = "performance",  icon = icon("chart-line")),
      menuItem("Risk",         tabName = "risk",         icon = icon("triangle-exclamation")),
      menuItem("Optimization", tabName = "optimization", icon = icon("scale-balanced")),
      menuItem("Monte Carlo",  tabName = "montecarlo",   icon = icon("dice")),
      menuItem("Data",         tabName = "data",         icon = icon("database"))
    )
  ),
  dashboardBody(
    tags$head(tags$link(rel = "stylesheet", type = "text/css", href = "custom.css")),

    # Empty state: shown until a portfolio is loaded.
    conditionalPanel(
      condition = "!output.data_loaded",
      div(class = "mpt-empty",
        div(class = "mpt-empty-card",
          div(class = "mpt-empty-icon", icon("cloud-arrow-up")),
          h1("UPLOAD YOUR PORTFOLIO"),
          p(class = "mpt-empty-sub",
            "The dashboard is empty until you load a transaction list."),
          fileInput("file", NULL, accept = ".csv",
                    buttonLabel = "Choose CSV...", placeholder = "No file selected"),
          actionButton("build", "Analyze portfolio", class = "btn-primary"),
          div(class = "mpt-empty-or", "or"),
          actionButton("load_sample", "Load example portfolio"),
          p(class = "mpt-empty-note", HTML(
            "Expected columns: <code>ticker, asset_class, quantity, buy_date, buy_price, sell_date, sell_price</code>.<br/>Positions are valued against the bundled price history (a 30-name universe across tech, financials, energy, healthcare, consumer, commodities and crypto) — load the example to see the full set."))
        )
      )
    ),

    # Dashboard: shown once a portfolio is loaded.
    conditionalPanel(
      condition = "output.data_loaded",
    tabItems(
      # --- Overview ---
      tabItem("overview",
        uiOutput("ticker_strip"),
        uiOutput("kpi_row"),
        fluidRow(
          box(width = 8, title = "Portfolio value", solidHeader = TRUE,
              plotlyOutput("value_chart", height = "320px")),
          box(width = 4, title = "Allocation by class", solidHeader = TRUE,
              plotlyOutput("alloc_donut", height = "320px"))
        )
      ),
      # --- Allocation ---
      tabItem("allocation",
        fluidRow(
          box(width = 6, title = "By asset class", plotlyOutput("alloc_class_bar", height = "300px")),
          box(width = 6, title = "By asset", plotlyOutput("alloc_asset_bar", height = "300px"))
        ),
        fluidRow(
          box(width = 12, title = "Open positions", DTOutput("positions_table"))
        )
      ),
      # --- Performance ---
      tabItem("performance",
        uiOutput("perf_kpis"),
        fluidRow(
          box(width = 8, title = "Cumulative return (time-weighted)", solidHeader = TRUE,
              plotlyOutput("cumret_chart", height = "320px")),
          box(width = 4, title = "Drawdown", solidHeader = TRUE,
              plotlyOutput("drawdown_chart", height = "320px"))
        )
      ),
      # --- Risk ---
      tabItem("risk",
        fluidRow(
          box(width = 3, title = "Controls",
              selectInput("var_method", "VaR method", c("Historical" = "historical", "Gaussian" = "gaussian")),
              sliderInput("var_level", "Confidence", min = 0.90, max = 0.99, value = 0.95, step = 0.01)),
          box(width = 9, title = "Daily return distribution", solidHeader = TRUE,
              plotlyOutput("ret_hist", height = "300px"))
        ),
        uiOutput("risk_kpis")
      ),
      # --- Optimization ---
      tabItem("optimization",
        fluidRow(
          box(width = 3, title = "Controls",
              checkboxInput("allow_short", "Allow short positions", FALSE),
              helpText("Frontier and optima are computed over the portfolio's assets.")),
          box(width = 9, title = "Efficient frontier", solidHeader = TRUE,
              plotlyOutput("frontier_chart", height = "360px"))
        ),
        fluidRow(
          box(width = 12, title = "Suggested portfolios", DTOutput("optim_table"))
        )
      ),
      # --- Monte Carlo ---
      tabItem("montecarlo",
        fluidRow(
          box(width = 3, title = "Controls",
              sliderInput("mc_horizon", "Horizon (days)", min = 21, max = 504, value = 252, step = 21),
              sliderInput("mc_nsims", "Simulations", min = 500, max = 20000, value = 5000, step = 500),
              numericInput("mc_seed", "Seed", value = 1, min = 1),
              actionButton("run_mc", "Run simulation", class = "btn-primary mpt-run")),
          box(width = 9, title = "Simulated value paths", solidHeader = TRUE,
              plotlyOutput("mc_fan", height = "360px"))
        ),
        uiOutput("mc_kpis"),
        fluidRow(
          box(width = 12, title = "Terminal value distribution", solidHeader = TRUE,
              plotlyOutput("mc_hist", height = "300px"))
        )
      ),
      # --- Data ---
      tabItem("data",
        fluidRow(
          box(width = 4, title = "Current data",
              uiOutput("data_summary"),
              br(),
              actionButton("replace_data", "Upload different data", class = "btn-primary"),
              helpText("Clears the current portfolio and returns to the upload screen.")),
          box(width = 8, title = "Transactions (lots)", DTOutput("tx_table"))
        )
      )
    )
    )
  )
)

# ---- Server ------------------------------------------------------------------
server <- function(input, output, session) {

  # ---- Zone 2: reactive state and intermediates ----
  rv <- reactiveValues(pf = NULL, tx = NULL)

  # Drives the empty-state vs. dashboard conditionalPanels.
  output$data_loaded <- reactive(!is.null(rv$pf))
  outputOptions(output, "data_loaded", suspendWhenHidden = FALSE)

  observeEvent(input$build, {
    if (is.null(input$file)) {
      showNotification("Please choose a CSV file first.", type = "warning")
      return()
    }
    tryCatch({
      tx <- import_transactions(input$file$datapath)
      rv$pf <- Portfolio$new(tx, sample_prices, name = "My Portfolio")
      rv$tx <- tx
      showNotification("Portfolio loaded.", type = "message")
    }, error = function(e) {
      showNotification(paste("Could not load portfolio:", conditionMessage(e)),
                       type = "error", duration = 10)
    })
  })

  observeEvent(input$load_sample, {
    rv$tx <- sample_transactions
    rv$pf <- Portfolio$new(sample_transactions, sample_prices, name = "Example Portfolio")
    showNotification("Example portfolio loaded.", type = "message")
  })

  observeEvent(input$replace_data, {
    rv$pf <- NULL
    rv$tx <- NULL
  })

  pf       <- reactive(req(rv$pf))
  vseries  <- reactive(pf()$value_series())
  dret     <- reactive(pf()$returns()$return)
  pnl_tbl  <- reactive(pf()$pnl())
  ret_mat  <- reactive(prices_to_returns_matrix(pf()$prices, pf()$tickers))

  # ---- Zone 3: Overview ----
  output$ticker_strip <- renderUI({
    p <- pf(); s <- summary(p)
    qs <- portfolio_quality_score(p)$score
    tot_ret <- annualize_return(dret())
    mdd <- max_drawdown(vseries()$value)$max_drawdown
    tick <- function(lab, val, cls = "") {
      span(span(class = "tick-label", lab), span(class = paste("tick-value", cls), val))
    }
    div(class = "mpt-ticker",
        tick("VALUE", fmt_money(s$value)),
        tick("ANN. RETURN", fmt_pct(tot_ret), sign_class(tot_ret)),
        tick("SHARPE", formatC(sharpe_ratio(dret()), format = "f", digits = 2)),
        tick("MAX DD", fmt_pct(mdd), "loss"),
        tick("TOTAL P&L", fmt_signed(s$total_pnl), sign_class(s$total_pnl)),
        tick("QUALITY", paste0(round(qs), " / 100"), "amber"))
  })

  output$kpi_row <- renderUI({
    s <- summary(pf())
    fluidRow(
      column(3, kpi_box("Total value", fmt_money(s$value))),
      column(3, kpi_box("Total P&L", fmt_signed(s$total_pnl),
                        fmt_pct(s$total_pnl / (s$value - s$total_pnl)), sign_class(s$total_pnl))),
      column(3, kpi_box("Realised P&L", fmt_signed(s$realized_pnl), sub_class = sign_class(s$realized_pnl))),
      column(3, kpi_box("Unrealised P&L", fmt_signed(s$unrealized_pnl), sub_class = sign_class(s$unrealized_pnl)))
    )
  })

  output$value_chart <- renderPlotly({
    vs <- vseries()
    plot_ly(vs, x = ~date, y = ~value, type = "scatter", mode = "lines",
            line = list(color = COL$amber, width = 2),
            fill = "tozeroy", fillcolor = "rgba(255,176,0,0.06)",
            hovertemplate = "%{x|%Y-%m-%d}<br>$%{y:,.0f}<extra></extra>") |>
      plotly_dark(ytitle = "Value (USD)")
  })

  output$alloc_donut <- renderPlotly({
    a <- pf()$allocation("class")
    plot_ly(a, labels = ~asset_class, values = ~weight, type = "pie", hole = 0.62,
            marker = list(colors = unname(class_colors[a$asset_class]),
                          line = list(color = COL$base, width = 2)),
            textfont = list(color = COL$text),
            hovertemplate = "%{label}<br>%{percent}<extra></extra>") |>
      plotly_dark() |>
      layout(showlegend = TRUE)
  })

  # ---- Allocation ----
  output$alloc_class_bar <- renderPlotly({
    a <- pf()$allocation("class")
    a <- a[order(a$weight), ]
    plot_ly(a, x = ~weight, y = ~factor(asset_class, levels = asset_class), type = "bar",
            orientation = "h",
            marker = list(color = unname(class_colors[a$asset_class])),
            hovertemplate = "%{y}: %{x:.1%}<extra></extra>") |>
      plotly_dark(xtitle = "Weight")
  })

  output$alloc_asset_bar <- renderPlotly({
    w <- pf()$weights()
    w <- w[order(w$weight), ]
    plot_ly(w, x = ~weight, y = ~factor(ticker, levels = ticker), type = "bar",
            orientation = "h", marker = list(color = COL$cyan),
            hovertemplate = "%{y}: %{x:.1%}<extra></extra>") |>
      plotly_dark(xtitle = "Weight")
  })

  output$positions_table <- renderDT({
    w <- pf()$weights()
    px <- pf()$positions()
    df <- merge(px, w, by = "ticker")
    df <- df[order(-df$weight), ]
    df$weight <- round(100 * df$weight, 2)
    datatable(df, rownames = FALSE, colnames = c("Ticker", "Quantity", "Weight %"),
              options = list(dom = "t", pageLength = 20))
  })

  # ---- Performance ----
  output$perf_kpis <- renderUI({
    r <- dret()
    fluidRow(
      column(3, kpi_box("Ann. return", fmt_pct(annualize_return(r)), sub_class = sign_class(annualize_return(r)))),
      column(3, kpi_box("Ann. volatility", fmt_pct(annualize_volatility(r)))),
      column(3, kpi_box("Sharpe", formatC(sharpe_ratio(r), format = "f", digits = 2))),
      column(3, kpi_box("Sortino", formatC(sortino_ratio(r), format = "f", digits = 2)))
    )
  })

  output$cumret_chart <- renderPlotly({
    vs <- vseries(); r <- pf()$returns()
    cum <- cumprod(1 + r$return) - 1
    df <- data.frame(date = r$date, cum = cum)
    plot_ly(df, x = ~date, y = ~cum, type = "scatter", mode = "lines",
            line = list(color = COL$cyan, width = 2),
            hovertemplate = "%{x|%Y-%m-%d}<br>%{y:.1%}<extra></extra>") |>
      plotly_dark(ytitle = "Cumulative return")
  })

  output$drawdown_chart <- renderPlotly({
    v <- vseries()
    dd <- (v$value - cummax(v$value)) / cummax(v$value)
    df <- data.frame(date = v$date, dd = dd)
    plot_ly(df, x = ~date, y = ~dd, type = "scatter", mode = "lines",
            line = list(color = COL$loss, width = 1.5),
            fill = "tozeroy", fillcolor = "rgba(255,77,77,0.12)",
            hovertemplate = "%{x|%Y-%m-%d}<br>%{y:.1%}<extra></extra>") |>
      plotly_dark(ytitle = "Drawdown")
  })

  # ---- Risk ----
  output$ret_hist <- renderPlotly({
    r <- dret()
    v <- value_at_risk(r, input$var_level, input$var_method)
    plot_ly(x = r, type = "histogram", nbinsx = 60,
            marker = list(color = "rgba(45,212,191,0.55)", line = list(color = COL$cyan, width = 0.5)),
            hovertemplate = "%{x:.2%}<extra></extra>") |>
      plotly_dark(xtitle = "Daily return", ytitle = "Frequency") |>
      layout(shapes = list(list(type = "line", x0 = -v, x1 = -v, y0 = 0, y1 = 1, yref = "paper",
                                line = list(color = COL$loss, width = 2, dash = "dash"))))
  })

  output$risk_kpis <- renderUI({
    r <- dret()
    v <- value_at_risk(r, input$var_level, input$var_method)
    cv <- conditional_var(r, input$var_level)
    mdd <- max_drawdown(vseries()$value)$max_drawdown
    fluidRow(
      column(3, kpi_box(paste0("VaR (", round(100 * input$var_level), "%)"), fmt_pct(v), sub_class = "loss")),
      column(3, kpi_box("CVaR / Expected shortfall", fmt_pct(cv), sub_class = "loss")),
      column(3, kpi_box("Daily volatility", fmt_pct(sd(r), 2))),
      column(3, kpi_box("Max drawdown", fmt_pct(mdd), sub_class = "loss"))
    )
  })

  # ---- Optimization ----
  frontier <- reactive(efficient_frontier(ret_mat(), n_points = 40, allow_short = input$allow_short))
  optima <- reactive(list(
    min_var = optimize_portfolio(ret_mat(), "min_variance", allow_short = input$allow_short),
    max_sharpe = optimize_portfolio(ret_mat(), "max_sharpe", allow_short = input$allow_short)
  ))

  output$frontier_chart <- renderPlotly({
    ef <- frontier(); o <- optima()
    cur_r <- annualize_return(dret()); cur_v <- annualize_volatility(dret())
    plot_ly() |>
      add_trace(data = ef, x = ~ann_risk, y = ~ann_return, type = "scatter", mode = "markers",
                marker = list(color = ~sharpe, colorscale = "Viridis", size = 7,
                              colorbar = list(title = "Sharpe", tickfont = list(color = COL$text2))),
                name = "Frontier",
                hovertemplate = "risk %{x:.1%}<br>return %{y:.1%}<extra></extra>") |>
      add_trace(x = o$min_var$risk, y = o$min_var$exp_return, type = "scatter", mode = "markers",
                marker = list(color = COL$cyan, size = 13, symbol = "diamond"), name = "Min variance") |>
      add_trace(x = o$max_sharpe$risk, y = o$max_sharpe$exp_return, type = "scatter", mode = "markers",
                marker = list(color = COL$gain, size = 13, symbol = "star"), name = "Max Sharpe") |>
      add_trace(x = cur_v, y = cur_r, type = "scatter", mode = "markers",
                marker = list(color = COL$amber, size = 14, symbol = "circle"), name = "Current") |>
      plotly_dark(xtitle = "Annualised risk", ytitle = "Annualised return")
  })

  output$optim_table <- renderDT({
    o <- optima()
    mk <- function(opt, label) {
      w <- round(100 * opt$weights, 1)
      data.frame(Portfolio = label, Return = fmt_pct(opt$exp_return), Risk = fmt_pct(opt$risk),
                 Sharpe = formatC(opt$sharpe, format = "f", digits = 2),
                 Weights = paste(paste0(names(w)[w > 0], " ", w[w > 0], "%"), collapse = ", "),
                 check.names = FALSE)
    }
    datatable(rbind(mk(o$min_var, "Min variance"), mk(o$max_sharpe, "Max Sharpe")),
              rownames = FALSE, options = list(dom = "t"))
  })

  # ---- Monte Carlo ----
  mc <- eventReactive(input$run_mc, {
    monte_carlo(pf(), horizon = input$mc_horizon, n_sims = input$mc_nsims,
                seed = input$mc_seed, keep_paths = TRUE)
  })

  output$mc_fan <- renderPlotly({
    m <- mc()
    qs <- apply(m$paths, 2, stats::quantile, probs = c(.05, .25, .5, .75, .95))
    days <- seq_len(ncol(m$paths))
    plot_ly() |>
      add_ribbons(x = days, ymin = qs[1, ], ymax = qs[5, ], line = list(width = 0),
                  fillcolor = "rgba(255,176,0,0.10)", name = "5-95%") |>
      add_ribbons(x = days, ymin = qs[2, ], ymax = qs[4, ], line = list(width = 0),
                  fillcolor = "rgba(255,176,0,0.22)", name = "25-75%") |>
      add_lines(x = days, y = qs[3, ], line = list(color = COL$amber, width = 2), name = "Median") |>
      plotly_dark(xtitle = "Days ahead", ytitle = "Projected value (USD)")
  })

  output$mc_hist <- renderPlotly({
    m <- mc()
    plot_ly(x = m$terminal, type = "histogram", nbinsx = 60,
            marker = list(color = "rgba(45,212,191,0.55)", line = list(color = COL$cyan, width = 0.5))) |>
      plotly_dark(xtitle = "Terminal value (USD)", ytitle = "Frequency") |>
      layout(shapes = list(list(type = "line", x0 = m$init_value, x1 = m$init_value,
                                y0 = 0, y1 = 1, yref = "paper",
                                line = list(color = COL$text2, width = 2, dash = "dash"))))
  })

  output$mc_kpis <- renderUI({
    m <- mc(); s <- m$summary
    fluidRow(
      column(3, kpi_box("Expected value", fmt_money(s$mean))),
      column(3, kpi_box(paste0("VaR (", round(100 * m$level), "%)"), fmt_money(s$var), sub_class = "loss")),
      column(3, kpi_box("CVaR", fmt_money(s$cvar), sub_class = "loss")),
      column(3, kpi_box("Probability of loss", fmt_pct(s$prob_loss), sub_class = if (s$prob_loss > 0.5) "loss" else ""))
    )
  })

  # ---- Data ----
  output$data_summary <- renderUI({
    p <- pf()
    tagList(
      div(class = "mpt-label", "Portfolio"),
      div(class = "mono", style = "font-size:16px;margin-bottom:8px;", p$name),
      div(class = "mpt-label", "Lots"),
      div(class = "mono", style = "font-size:16px;margin-bottom:8px;", p$n_lots),
      div(class = "mpt-label", "Current value"),
      div(class = "mono", style = "font-size:16px;",
          paste0("$", formatC(p$value(), format = "f", digits = 2, big.mark = ",")))
    )
  })

  output$tx_table <- renderDT({
    req(rv$tx)
    datatable(rv$tx, rownames = FALSE, options = list(pageLength = 14, dom = "tp"))
  })
}

shinyApp(ui, server)
