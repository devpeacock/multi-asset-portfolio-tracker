# mpt — Multi-Asset Portfolio Tracker & Analytics

![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)
![R >= 3.5](https://img.shields.io/badge/R-%3E%3D%203.5-276DC3?logo=r&logoColor=white)
![tests](https://img.shields.io/badge/tests-101%20passing-2DD4BF)
![R CMD check](https://img.shields.io/badge/R%20CMD%20check-0%20errors%20%7C%200%20warnings%20%7C%200%20notes-success)

An R package **and** a Shiny dashboard that turn a broker-style transaction list
into a full suite of portfolio analytics: valuation, time-weighted returns, risk
metrics, mean-variance optimization, and a Monte Carlo simulation engine written
in C++ via Rcpp.

You hand `mpt` a list of transaction **lots** — what you bought, when, at what
price, and (if closed) when and for how much you sold — and it gives you back the
analytics: how the portfolio is worth over time, how it is allocated, its
risk-adjusted performance, where it sits relative to the efficient frontier, and
a distribution of possible future outcomes.

---

## Highlights

- **Transaction-lot domain model.** Every position carries its own entry/exit
  dates and prices, so portfolio composition changes through time and both
  realised and unrealised P&L are tracked — not a single static snapshot.
- **Performance & risk analytics.** Time-weighted returns, Sharpe, Sortino,
  volatility, max drawdown, Value-at-Risk (historical & Gaussian), CVaR, beta.
- **Markowitz optimization.** Mean-variance efficient frontier and optimal
  weights (min-variance, max-Sharpe tangency, target-return) via a quadratic
  programming solver (`quadprog`).
- **Monte Carlo engine in C++ (Rcpp).** Correlated multi-asset paths via a
  Cholesky factor; validated against a pure-R reference (identical results under
  a shared seed) and ~3× faster.
- **Composite quality score.** A single 0–100 score blending risk-adjusted
  return, diversification (effective N from the HHI), and drawdown.
- **Interactive dashboard.** A dark, 7-tab "quant terminal" Shiny app on top of
  the package.

> Built as a solo final project for *Advanced Programming in R* (University of
> Warsaw). The Markowitz optimizer and the Rcpp Monte Carlo engine are the two
> elements that go beyond the course material.

---

## Installation

The package lives in the [`mpt/`](mpt) subdirectory of this repository:

```r
# install.packages("remotes")
remotes::install_github("devpeacock/multi-asset-portfolio-tracker", subdir = "mpt")
```

Building the Monte Carlo engine compiles C++, so you need a toolchain:
**Rtools** on Windows, **Xcode Command Line Tools** on macOS, a C++ compiler on
Linux.

The dashboard's packages are optional (declared in `Suggests`); install them to
use `run_dashboard()`:

```r
install.packages(c("shiny", "shinydashboard", "ggplot2", "plotly", "DT", "scales"))
```

---

## Quick start

The package ships with a 30-name example universe and ~100 rotating transaction
lots, so you can explore everything without any data of your own.

```r
library(mpt)

# 1. Build a portfolio from the bundled example (or import_transactions("lots.csv"))
p <- Portfolio$new(sample_transactions, sample_prices, name = "Demo")
p                                   # print(): holdings, value, active window

# 2. Valuation, allocation, P&L
p$value()                           # mark-to-market value (latest date)
p$allocation(by = "class")          # weights aggregated by asset class
p$pnl()                             # realised + unrealised P&L per ticker

# 3. Performance & risk on the time-weighted return series
r <- p$returns()$return             # flow-adjusted daily returns (numeric)
annualize_return(r)
sharpe_ratio(r)
value_at_risk(r, level = 0.95)
max_drawdown(p$value_series()$value)

# 4. Mean-variance optimization (Markowitz, via quadprog)
rmat <- prices_to_returns_matrix(sample_prices)
frontier <- efficient_frontier(rmat)
opt      <- optimize_portfolio(rmat, objective = "max_sharpe")
opt$weights

# 5. Monte Carlo projection (C++ engine via Rcpp)
mc <- monte_carlo(p, horizon = 252, n_sims = 10000, seed = 42)
mc                                  # print.mc_result(): VaR / CVaR / prob. of loss

# 6. Composite 0–100 quality score
portfolio_quality_score(p)

# 7. Launch the dashboard
run_dashboard()
```

### Input format

`import_transactions()` reads a CSV with one lot per row:

| column        | required | notes                                        |
|---------------|----------|----------------------------------------------|
| `ticker`      | yes      | non-empty string                             |
| `quantity`    | yes      | positive number                              |
| `buy_date`    | yes      | parseable date (`%Y-%m-%d` by default)       |
| `buy_price`   | yes      | positive number                              |
| `asset_class` | optional | one of `supported_asset_classes()`           |
| `sell_date`   | optional | both sell fields together = a closed lot     |
| `sell_price`  | optional | empty `sell_date` **and** `sell_price` = open|

---

## The dashboard

`run_dashboard()` starts a dark, 7-tab Shiny app (Overview, Allocation,
Performance, Risk, Optimization, Monte Carlo, Data). It opens **empty** and
prompts you to upload a transaction CSV (or load the bundled example); all
analytics are computed live from the package engine. The Monte Carlo tab is
gated behind an explicit run button so heavy simulation only fires on demand.

---

## Architecture

Three layers with strict separation:

| Layer            | Responsibility                                                        |
|------------------|-----------------------------------------------------------------------|
| **Data**         | CSV upload / import and the bundled price history.                    |
| **Logic**        | R6 domain model, analytics, optimizer, Rcpp engine. **Pure R, no Shiny dependency.** |
| **Presentation** | The Shiny dashboard — a thin, replaceable skin over the package.      |

Because the logic layer has no UI dependency, the whole engine is usable as a
plain R package and the dashboard could be swapped out without touching it.

---

## The `Portfolio` class (R6)

The central object. A single rule decides whether a lot is held on a given date
(`buy_date <= date < sell_date`); value, weights, P&L and returns are all derived
from it.

**Read-only fields:** `$tickers`, `$n_lots`, `$lots`, `$prices`

```r
Portfolio$new(transactions, prices, name)  # validate + construct
$positions(on_date)    # quantity per ticker held on a date
$value(on_date)        # total mark-to-market value
$value_series()        # daily portfolio value over its active window
$returns(method)       # flow-adjusted time-weighted daily returns
$weights(on_date)      # value-based weights per ticker
$allocation(by)        # weights aggregated by "asset" or "class"
$pnl()                 # realised + unrealised P&L per ticker
```

`print()` and `summary()` are S3 methods over the class; `monte_carlo()` returns
an S3 `mc_result` object with its own `print()`.

---

## Public API

| Area          | Functions                                                                                  |
|---------------|--------------------------------------------------------------------------------------------|
| Domain        | `Portfolio` (R6), `import_transactions()`, `supported_asset_classes()`                     |
| Returns       | `calc_returns()`, `annualize_return()`, `annualize_volatility()`                           |
| Risk          | `sharpe_ratio()`, `sortino_ratio()`, `max_drawdown()`, `value_at_risk()`, `conditional_var()`, `beta()` |
| Optimization  | `prices_to_returns_matrix()`, `efficient_frontier()`, `optimize_portfolio()`               |
| Simulation    | `monte_carlo()`                                                                            |
| Scoring       | `portfolio_quality_score()`                                                                |
| App / data    | `run_dashboard()`; datasets `sample_prices`, `sample_assets`, `sample_transactions`        |

---

## Techniques used

| # | Technique                                   | How it is used                                                                 |
|---|---------------------------------------------|--------------------------------------------------------------------------------|
| 1 | Advanced functions + defensive programming  | Every entry point validates inputs and fails early; `tryCatch` on I/O; reusable `assert_*` / `validate_*` helpers. |
| 2 | OOP — R6 (+ S3)                              | `Portfolio` R6 class with private state and active bindings; `print`/`summary` S3; `monte_carlo()` returns an `mc_result`. |
| 3 | Shiny dashboard                             | 7-tab `shinydashboard` with reactive zones, `eventReactive`-gated Monte Carlo, custom CSS. |
| 4 | Own R package                               | Documented (roxygen), namespaced, `devtools::check()` clean, 101 tests.        |
| 5 | Vectorisation + performance                 | Returns / risk / valuation are vectorised (set-based joins, no row loops); C++ benchmarked vs. the R reference. |
| 6 | Rcpp (C++)                                  | `mc_simulate_cpp` — a genuinely heavy nested simulation loop, the right place for C++. |

---

## Testing & quality

- **101 tests** (`testthat`, edition 3) covering import, the `Portfolio` model,
  returns, risk, optimization, the Monte Carlo engine, and the quality score.
- `devtools::check()` is clean: **0 errors / 0 warnings / 0 notes**.

```r
devtools::test("mpt")
devtools::check("mpt")
```

---

## Repository layout

```
.
├── mpt/                    # the R package
│   ├── R/                  # domain model, analytics, optimizer, Monte Carlo, scoring
│   ├── src/                # Rcpp C++ Monte Carlo engine
│   ├── inst/app/           # Shiny dashboard (ui/server + custom CSS)
│   ├── data/               # bundled datasets (.rda)
│   ├── data-raw/           # scripts that build the datasets
│   ├── man/                # generated documentation
│   └── tests/testthat/     # 101 tests
├── WHITEPAPER.md           # design document / source of truth
├── LICENSE
└── README.md
```

---

## Bundled data

| Dataset               | Description                                                       |
|-----------------------|-------------------------------------------------------------------|
| `sample_transactions` | ~100 rotating lots (max 12 concurrent) over 2024–2026.            |
| `sample_prices`       | Daily adjusted prices for a 30-name universe (long format).       |
| `sample_assets`       | The 30-asset reference table (ticker, name, asset class).         |

The universe spans technology, financials, energy, healthcare, consumer,
commodities (GLD, SLV) and crypto (BTC, ETH, SOL).

---

## License

[MIT](LICENSE) © 2026 Tymoteusz Pawelczyk

*Educational project. Nothing here is financial advice.*
