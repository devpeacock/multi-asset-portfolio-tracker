# mpt: Multi-Asset Portfolio Tracker & Analytics

![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)

An R package and a Shiny dashboard that turn a broker-style transaction list
into portfolio analytics: valuation, time-weighted returns, risk metrics,
mean-variance optimization, and a Monte Carlo simulation engine in C++ (Rcpp).

The input is a list of transaction lots (ticker, quantity, buy date and price,
optional sell date and price). The output is value over time, allocation,
risk-adjusted performance, the efficient frontier and a distribution of
possible future outcomes.

## Highlights

- **Transaction-lot model.** Each position carries its own entry and exit dates
  and prices. Portfolio composition changes through time, and both realised and
  unrealised P&L are tracked.
- **Performance and risk.** Time-weighted returns, Sharpe, Sortino, volatility,
  max drawdown, VaR (historical and Gaussian), CVaR, beta.
- **Markowitz optimization.** Efficient frontier and optimal weights
  (min-variance, max-Sharpe, target-return) solved with `quadprog`.
- **Monte Carlo engine in C++ via Rcpp.** Correlated multi-asset paths via a
  Cholesky factor; validated against a pure-R reference (identical results
  under a shared seed) and roughly 3x faster.
- **Composite 0-100 quality score** (Sharpe, diversification via HHI, drawdown).
- **Dashboard.** A dark 7-tab Shiny app built on top of the package.

Final solo project for *Advanced Programming in R* (University of Warsaw,
2025/26). The Markowitz optimizer and the Rcpp Monte Carlo engine are the
elements that go beyond the course material.

## Installation

The package is in the [`mpt/`](mpt) subdirectory of this repo:

```r
# install.packages("remotes")
remotes::install_github("devpeacock/multi-asset-portfolio-tracker", subdir = "mpt")
```

Building the C++ engine needs a toolchain: Rtools on Windows, Xcode Command
Line Tools on macOS, a C++ compiler on Linux.

The dashboard's packages live in `Suggests`:

```r
install.packages(c("shiny", "shinydashboard", "ggplot2", "plotly", "DT", "scales"))
```

## Quick start

The package ships with a 30-asset example universe and 100 rotating lots, so
you can explore everything without your own data.

```r
library(mpt)

# Build a portfolio from the bundled example
# (or use import_transactions("lots.csv") with your own file)
p <- Portfolio$new(sample_transactions, sample_prices, name = "Demo")
p                                   # holdings, value, active window

# Valuation, allocation, P&L
p$value()                           # mark-to-market value
p$allocation(by = "class")          # weights by asset class
p$pnl()                             # realised + unrealised P&L per ticker

# Performance and risk
r <- p$returns()$return             # daily time-weighted returns
annualize_return(r)
sharpe_ratio(r)
value_at_risk(r, level = 0.95)
max_drawdown(p$value_series()$value)

# Mean-variance optimization
rmat <- prices_to_returns_matrix(sample_prices)
ef   <- efficient_frontier(rmat)
opt  <- optimize_portfolio(rmat, objective = "max_sharpe")
opt$weights

# Monte Carlo projection
mc <- monte_carlo(p, horizon = 252, n_sims = 10000, seed = 42)
mc                                  # VaR, CVaR, probability of loss

# Composite quality score (0-100)
portfolio_quality_score(p)

# Launch the dashboard
run_dashboard()
```

### CSV format

`import_transactions()` reads one lot per row:

| column        | required | notes                                              |
|---------------|----------|----------------------------------------------------|
| `ticker`      | yes      | non-empty string                                   |
| `quantity`    | yes      | positive number                                    |
| `buy_date`    | yes      | parseable date (default format `%Y-%m-%d`)         |
| `buy_price`   | yes      | positive number                                    |
| `asset_class` | optional | one of `supported_asset_classes()`                 |
| `sell_date`   | optional | both sell fields together mark a closed lot        |
| `sell_price`  | optional | both empty marks an open lot                       |

## The dashboard

`run_dashboard()` starts a dark 7-tab Shiny app: Overview, Allocation,
Performance, Risk, Optimization, Monte Carlo, Data. The dashboard starts empty
and asks for a transaction CSV (or you can load the bundled example). All
analytics are computed from the package. The Monte Carlo tab is gated behind
an explicit run button, so heavy simulation only fires on demand.

## Architecture

Three layers:

| Layer            | Responsibility                                                          |
|------------------|-------------------------------------------------------------------------|
| **Data**         | CSV upload / import and the bundled price history.                      |
| **Logic**        | R6 domain model, analytics, optimizer, Rcpp engine. Pure R, no Shiny.   |
| **Presentation** | The Shiny dashboard. Calls only the package's public API.               |

The logic layer has no UI dependency, so the engine is usable as a plain
package and the dashboard could be swapped without touching it.

## The `Portfolio` class (R6)

A single rule decides whether a lot is held on a given date
(`buy_date <= date < sell_date`). Everything else (value, weights, P&L,
returns) is derived from it.

Read-only fields: `$tickers`, `$n_lots`, `$lots`, `$prices`.

```r
Portfolio$new(transactions, prices, name)  # validate and construct
$positions(on_date)    # quantity per ticker held on a date
$value(on_date)        # total mark-to-market value
$value_series()        # daily portfolio value over its active window
$returns(method)       # flow-adjusted time-weighted daily returns
$weights(on_date)      # value-based weights per ticker
$allocation(by)        # weights aggregated by "asset" or "class"
$pnl()                 # realised + unrealised P&L per ticker
```

`print()` and `summary()` are S3 methods over the class. `monte_carlo()`
returns an S3 `mc_result` object with its own `print()`.

## Public API

| Area          | Functions                                                                                                              |
|---------------|------------------------------------------------------------------------------------------------------------------------|
| Domain        | `Portfolio` (R6), `import_transactions()`, `supported_asset_classes()`                                                 |
| Returns       | `calc_returns()`, `annualize_return()`, `annualize_volatility()`                                                       |
| Risk          | `sharpe_ratio()`, `sortino_ratio()`, `max_drawdown()`, `value_at_risk()`, `conditional_var()`, `beta()`                |
| Optimization  | `prices_to_returns_matrix()`, `efficient_frontier()`, `optimize_portfolio()`                                           |
| Simulation    | `monte_carlo()`                                                                                                        |
| Scoring       | `portfolio_quality_score()`                                                                                            |
| App / data    | `run_dashboard()`; `sample_prices`, `sample_assets`, `sample_transactions`                                             |

## Techniques used

| # | Technique                                  | Where                                                                                                            |
|---|--------------------------------------------|------------------------------------------------------------------------------------------------------------------|
| 1 | Advanced functions, defensive programming  | Every entry point validates inputs and fails early; `tryCatch` on I/O; `assert_*` and `validate_*` helpers.      |
| 2 | OOP: R6 + S3                                | `Portfolio` R6 with private state and active fields; `print`/`summary` S3; `monte_carlo()` returns `mc_result`. |
| 3 | Shiny dashboard                             | 7-tab `shinydashboard` with reactive zones, `eventReactive`-gated Monte Carlo, custom CSS.                       |
| 4 | Own R package                               | Documented (roxygen), namespaced; `devtools::check()` clean; 101 tests.                                          |
| 5 | Vectorisation, performance                  | Returns, risk and valuation are vectorised (set-based joins, no row loops); C++ benchmarked vs. the R reference. |
| 6 | Rcpp (C++)                                  | `mc_simulate_cpp`: a nested simulation loop where C++ is the right tool.                                         |

## Testing and quality

- **101 tests** (`testthat` edition 3) covering import, the `Portfolio` model,
  returns, risk, optimization, the Monte Carlo engine and the quality score.
- `devtools::check()` is clean: 0 errors, 0 warnings, 0 notes.

```r
devtools::test("mpt")
devtools::check("mpt")
```

## Repository layout

```
.
├── mpt/                    # the R package
│   ├── R/                  # domain model, analytics, optimizer, Monte Carlo, scoring
│   ├── src/                # Rcpp C++ Monte Carlo engine
│   ├── inst/app/           # Shiny dashboard
│   ├── data/               # bundled datasets (.rda)
│   ├── data-raw/           # build scripts for the datasets
│   ├── man/                # generated documentation
│   └── tests/testthat/     # 101 tests
├── LICENSE
└── README.md
```

## Bundled data

| Dataset               | Description                                                       |
|-----------------------|-------------------------------------------------------------------|
| `sample_transactions` | 100 rotating lots (max 12 concurrent) over 2024-2025.             |
| `sample_prices`       | Daily adjusted prices for a 30-asset universe (long format).      |
| `sample_assets`       | The 30-asset reference table (ticker, name, asset class).         |

The universe covers technology, financials, energy, healthcare, consumer
staples, commodities (GLD, SLV) and crypto (BTC, ETH, SOL).

## License

[MIT](LICENSE) (c) 2026 Tymoteusz Pawelczyk

*Educational project. Not financial advice.*
