# Multi-Asset Portfolio Tracker & Analytics — Technical Whitepaper

**Course:** Advanced Programming in R (2025/2026)
**Author:** Tymoteusz Pawełczyk (456 701)
**Mode:** Solo project, targeting **6 techniques** and a grade of **5**
**Submission deadline:** 2026-06-07 (EOD), via Moodle
**Document status:** Living design document — the single source of truth for architecture, scope, and execution.

---

## 0. How to read this document

This whitepaper is both a **technical design** (architecture, classes, function signatures, algorithms) and an **execution plan** (phases, timeline, milestones). It is written so that:

1. Every component maps explicitly to a graded technique (§2), so nothing is built "for fun".
2. Every public function has a defined contract, so implementation is mechanical, not exploratory.
3. The finance math is written out (§8–§11), so each formula can be **defended line-by-line** during the presentation — a hard requirement of this course.

**Guiding principle — defensibility over cleverness.** The grade depends on explaining *what each part of the code does and why*. We therefore prefer standard, well-understood techniques and readable code over exotic tricks. "Beyond the course material" (needed for grade > 4) is achieved through the **financial domain depth** (Markowitz optimization, Monte Carlo risk simulation), not through obscure language features.

---

## 1. Vision & problem statement

### 1.1 The problem
Retail and semi-professional investors hold portfolios spread across **multiple asset classes** — equities, ETFs, bonds, cash, and crypto — often across several brokers and currencies. They lack a single, reusable tool to answer:

- What is my portfolio worth over time, and how is it allocated?
- What is my **risk-adjusted** performance (not just raw return)?
- How exposed am I to a bad month (Value-at-Risk, drawdown)?
- Could I get a **better risk/return trade-off** by reweighting (optimization)?
- What is the **range of plausible outcomes** over the next year (Monte Carlo)?

### 1.2 The solution
A **reusable analytical engine** delivered as two coordinated artifacts:

1. An **R package** (`mpt`) implementing the data, domain, and analytics layers — usable from the console and embeddable elsewhere.
2. A **Shiny dashboard** built on top of the package, providing an interactive interface for import, monitoring, and what-if analysis.

> *The name `mpt` is doubly meaningful — "Multi-asset Portfolio Tracker" and "Modern Portfolio Theory" (the math at the project's core) — which makes a nice presentation hook.*

This is explicitly **not** a single-dataset analysis. It is a tool that ingests *arbitrary* portfolios and computes a coherent suite of analytics — the kind of solution the course brief asks for.

### 1.3 Design tenets
- **Clean layering.** Data ↔ Logic ↔ Presentation are strictly separated (§4). The package never depends on Shiny; Shiny only consumes the package.
- **Reusable, not one-off.** Everything is parameterized by the portfolio, not hard-coded to a sample.
- **Demo-safe.** A bundled dataset guarantees the dashboard works offline during the presentation, even if the price API is down.
- **Correct first, fast second.** Every optimized path (Rcpp, vectorization) has a simple reference implementation it is validated against with `all.equal()`.

---

## 2. Grading alignment

### 2.1 Required techniques (solo → 4 required; we implement 6)

| # | Technique | Where it lives | Course lesson it builds on |
|---|-----------|----------------|----------------------------|
| 1 | **Advanced functions + defensive programming** | Input validation everywhere; `tryCatch` around the price API with cache fallback; `on.exit` cleanup; `stopifnot`/custom `stop`/`warning`/`message`; custom `%||%` operator; `...` pass-through | 05, 06 |
| 2 | **OOP: R6 (+ S3 methods)** | `DataProvider`, `Asset`, `Portfolio` as R6 with public/private/active fields, `initialize` validation, method chaining, inheritance (`super$`); S3 `print`/`summary`/`plot` methods over the R6 objects | 04 (+ 01) |
| 3 | **Shiny dashboard** | `shinydashboard` app with proper reactive architecture (zones 1/2/3, `reactive()`, `eventReactive`, `observeEvent`, `valueBox`) | 08, 09 |
| 4 | **Own R package** | Full `devtools` + `roxygen2` package: `DESCRIPTION`, `NAMESPACE`, documented exported API, namespaced imports, bundled `data/` | 07 |
| 5 | **Vectorization + performance** | Returns/metrics fully vectorized; `purrr::map_*` over assets; pre-allocation where loops are unavoidable; `system.time`/`rbenchmark` comparisons documented | 11 |
| 6 | **Rcpp (C++)** | Monte Carlo simulation engine in C++ (the heavy nested-loop workload), validated against an R reference and benchmarked for speedup | 10a, 10b |

### 2.2 The "beyond course material" element (the path to a 5)
Per the rules, *"if a project does not include a novel idea beyond the course material, the maximum grade is 4"*. Our beyond-course element is the **quantitative finance core**:

- **Markowitz mean-variance optimization** with an interactive **efficient frontier** (constrained quadratic programming via `quadprog`).
- **Monte Carlo portfolio simulation** in Rcpp: correlated multi-asset return paths via Cholesky decomposition, producing a terminal-value distribution, VaR/CVaR, and a probability-of-loss estimate.
- A composite **portfolio quality score** blending diversification, risk-adjusted return, and drawdown.

None of these appear in the course; all are standard, explainable finance — defensible without hand-waving.

### 2.3 Presentation bonus
Projects presented in the **first week** are graded +0.5. **Action:** target the earliest presentation slot; the timeline (§15) front-loads a working vertical slice so an early demo is always possible.

---

## 3. Scope

### 3.1 In scope (MVP — must ship)
- Asset classes: **equities, ETFs, bonds (as priced instruments/ETFs), cash, crypto**.
- Data: hybrid price source (live API → disk cache → bundled sample), CSV holdings import with validation.
- Domain model: `Asset`, `Portfolio` (R6) built from a **transaction list (lots with entry/exit dates)** — positions over time, allocation, valuation, returns, and realized/unrealized P&L.
- Analytics: returns (simple/log), annualization, Sharpe, Sortino, volatility, max drawdown, beta, VaR/CVaR.
- Optimization: efficient frontier, min-variance and max-Sharpe (tangency) portfolios, long-only constraint.
- Monte Carlo: multi-asset simulation in Rcpp with VaR/CVaR and a fan chart.
- Quality score (0–100).
- Shiny dashboard exposing all of the above.

### 3.2 Stretch (only if ahead of schedule)
- Multi-currency normalization via FX rates.
- Benchmark comparison (e.g., vs. SPY/60-40) and alpha.
- Money-weighted return (IRR) alongside the core time-weighted return.
- Rolling-window risk metrics with `slider`/manual windows.
- Bootstrap confidence intervals for metrics (also in Rcpp — ties to lesson 10b).

### 3.3 Explicitly out of scope
- Live trading / order execution (and we will never automate trades).
- Tax/accounting reporting.
- User authentication / multi-user persistence.
- Intraday/tick data; we work at daily frequency.

---

## 4. Architecture overview

Three layers, with a strict one-directional dependency: **Presentation → Logic → Data**. The package contains Data + Logic; the Shiny app is Presentation and depends only on the package's public API.

```
┌─────────────────────────────────────────────────────────────┐
│  PRESENTATION  (inst/app — Shiny)                            │
│  shinydashboard · tabs · reactive() · eventReactive ·        │
│  observeEvent · valueBox · ggplot2/plotly · DT               │
│        │  calls only the package's exported API              │
└────────┼─────────────────────────────────────────────────────┘
         ▼
┌─────────────────────────────────────────────────────────────┐
│  LOGIC / DOMAIN  (R/ + src/)                                 │
│  R6: Asset · Portfolio        S3: print/summary/plot         │
│  analytics: returns · risk · optimization · quality          │
│  Rcpp: monte_carlo.cpp  ──────  R reference + benchmark      │
└────────┼─────────────────────────────────────────────────────┘
         ▼
┌─────────────────────────────────────────────────────────────┐
│  DATA  (R/ + data/ + inst/extdata)                           │
│  R6: DataProvider (fetch → cache → fallback)                 │
│  import_holdings() · validation · bundled sample_prices      │
└─────────────────────────────────────────────────────────────┘
```

**Data flow (typical session):**
`tickers/CSV → DataProvider/import → Asset objects → Portfolio → analytics/optimization/MC → Shiny outputs`.

---

## 5. Package structure

```
portfolio-tracker/                 # git repo
└── mpt/                           # the R package (devtools project root)
    ├── DESCRIPTION                 # metadata, Imports, LinkingTo: Rcpp
    ├── NAMESPACE                   # roxygen-generated
    ├── R/
    │   ├── data-provider.R         # DataProvider R6: fetch + cache + fallback
    │   ├── import.R                # import_holdings(), CSV schema validation
    │   ├── sample-data.R           # load_sample_prices(), data doc
    │   ├── asset.R                 # Asset R6 + S3 methods
    │   ├── portfolio.R             # Portfolio R6 + S3 methods (print/summary/plot)
    │   ├── returns.R               # calc_returns(), annualization helpers
    │   ├── risk.R                  # sharpe, sortino, drawdown, beta, VaR/CVaR
    │   ├── optimization.R          # efficient_frontier(), optimize_portfolio()
    │   ├── monte-carlo.R           # R reference + R wrapper around the Rcpp engine
    │   ├── quality-score.R         # portfolio_quality_score()
    │   ├── utils-validation.R      # assertion helpers, %||%, type checks
    │   └── zzz.R                   # .onLoad, package-level constants
    ├── src/
    │   └── monte_carlo.cpp         # Rcpp simulation engine (+ Rcpp sugar)
    ├── data/
    │   └── sample_prices.rda       # bundled multi-asset daily prices (~5 yrs, ~10 assets)
    ├── inst/
    │   ├── app/
    │   │   ├── app.R               # Shiny entrypoint (calls run_dashboard())
    │   │   └── modules/            # optional UI/server modules per tab
    │   └── extdata/
    │       └── sample_holdings.csv # example import file
    ├── man/                        # roxygen-generated docs
    ├── tests/testthat/             # light: correctness of financial math + validation
    └── README.md
```

A thin top-level helper `run_dashboard()` is exported so users launch the app with `mpt::run_dashboard()`.

---

## 6. Data layer

### 6.1 Responsibilities
Turn user intent (tickers, a CSV, a date range) into clean, validated price and holdings data — robustly, even when the network fails.

### 6.2 `DataProvider` (R6)
Encapsulates the **fetch → cache → fallback** policy. Showcases R6 private state + active bindings + defensive `tryCatch`.

```r
DataProvider <- R6::R6Class("DataProvider",
  private = list(
    .source    = "yahoo",        # "yahoo" | "sample"
    .cache_dir = NULL,
    .cache_ttl = 86400,          # seconds; refetch if cache older than this
    fetch_remote = function(tickers, from, to) { ... }  # quantmod::getSymbols, wrapped
  ),
  active = list(
    cached_tickers = function() { ... }  # read-only view of what's cached
  ),
  public = list(
    initialize = function(source = "yahoo", cache_dir = tempdir(), cache_ttl = 86400) {
      # defensive: validate source ∈ allowed, cache_dir writable, ttl numeric > 0
    },
    get_prices = function(tickers, from, to) {
      # 1. validate inputs (character tickers, Date/string range, from < to)
      # 2. for each ticker: cache hit & fresh? -> read RDS
      # 3. else tryCatch(fetch_remote) ; on error -> warning + fall back to cache/sample
      # 4. return tidy tibble: date, ticker, adjusted, (optionally OHLCV)
    },
    clear_cache = function() { ... }   # returns invisible(self) -> chainable
  )
)
```

**Cache design.** One RDS per `(ticker, source)` storing the full history fetched so far; range requests slice locally. Cache key = sanitized ticker; freshness via file mtime vs `cache_ttl`. This keeps repeated dashboard interactions instant and makes demos network-independent.

### 6.3 Bundled sample data
Three bundled datasets, built once by `data-raw/` scripts (kept out of the build) for a reproducible, offline demo:
- **`sample_prices`** — *real* daily adjusted-close prices (Yahoo Finance via `quantmod`) for a recognizable 12-asset basket: 8 equities (incl. NVDA, MSFT, GOOGL), gold & silver (GLD, SLV), and BTC & SOL. 2020-01-02 → 2025-12-31, aligned to a common US-equity trading calendar (assets that started later, e.g. SOL from 2020-04, carry shorter history).
- **`sample_assets`** — per-ticker metadata (name, asset class).
- **`sample_transactions`** — a simulated broker-style transaction list (lots) over 2024-2025, priced from the real history; ships also as `inst/extdata/sample_transactions.csv` (the import example).

### 6.4 Transaction import & validation (defensive-programming showcase)
```r
import_transactions(path, date_format = "%Y-%m-%d")
#  -> validated tibble of lots:
#     ticker, asset_class (optional), quantity, buy_date, buy_price,
#     sell_date (optional), sell_price (optional)
```
Validation pipeline (each step a clear `stop()` with an actionable message):
1. File exists & readable; non-empty.
2. Required columns present (`ticker`, `quantity`, `buy_date`, `buy_price`).
3. Types coercible: `quantity` and prices numeric & > 0; dates parseable.
4. A lot is open iff both `sell_date` and `sell_price` are empty; otherwise both are required and `sell_date >= buy_date`.
5. `asset_class` (if present) ∈ allowed set; otherwise defaulted with a `warning()`.
6. Warn (don't fail) on unknown tickers; they are flagged for the user.

This single function exercises type checks, set membership, cross-field rules, `stop`/`warning`/`message`, and `tryCatch` around parsing — the full lesson-06 toolkit.

---

## 7. Domain / OOP layer

### 7.1 OOP strategy
**R6 is the backbone** (mutable, encapsulated objects with methods — natural for "a portfolio you modify"). **S3 methods** provide idiomatic R ergonomics on top (`print`, `summary`, `plot`), demonstrating the lesson-04 point that *R6 is built on S3 and works with S3 generics*. This combination is the assignment's technique #2.

### 7.2 `Asset` (R6)
Represents one tradable instrument and its price history.

```r
Asset <- R6::R6Class("Asset",
  private = list(
    .ticker = NULL, .prices = NULL    # .prices: tibble(date, adjusted)
  ),
  active = list(
    ticker = function() private$.ticker,           # read-only
    prices = function() private$.prices            # read-only
  ),
  public = list(
    name = NULL, asset_class = NULL, currency = NULL,
    initialize = function(ticker, prices, name = ticker,
                          asset_class = "equity", currency = "USD") {
      # defensive validation: ticker char(1); prices has date+adjusted, sorted, no dup dates;
      # asset_class ∈ allowed; currency char(1)
    },
    returns = function(method = c("simple", "log")) {
      # vectorized; delegates to calc_returns()
    }
  )
)
# S3: print.Asset() -> one-line summary; plot.Asset() -> price line chart
```

### 7.3 `Portfolio` (R6) — the central object
Built from a **transaction list (lots)**. Each lot is a position with an entry (buy date/price) and an optional exit (sell date/price); the *position* held in a ticker on a date is the sum of its lots open on that date. This is what makes `mpt` a real tracker — composition and exposure change as lots open and close.

```r
Portfolio <- R6::R6Class("Portfolio",
  private = list(
    .lots   = NULL,    # tibble of lots: ticker, asset_class, quantity, buy_date, buy_price, sell_date, sell_price
    .prices = NULL,    # long price history (date, ticker, adjusted) covering the lots
    .base_ccy = "USD"
  ),
  active = list(
    tickers = function() unique(private$.lots$ticker),
    n_lots  = function() nrow(private$.lots)
  ),
  public = list(
    name = NULL,
    initialize = function(transactions, prices, name = "My Portfolio") {
      # validate lots (see import_transactions) and that prices cover the tickers
    },

    positions    = function(on_date = NULL) { ... },   # qty held per ticker on a date (open lots)
    value        = function(on_date = NULL) { ... },   # scalar total value on a date
    value_series = function() { ... },                 # tibble(date, value) over the holding window
    weights      = function(on_date = NULL) { ... },   # value-based weights on a date
    allocation   = function(by = c("asset", "class")) { ... },
    returns      = function(method = "simple") { ... }, # time-weighted portfolio returns
    pnl          = function() { ... },                  # realized + unrealized P&L per lot/ticker
    summary      = function() { ... }
  )
)
# S3 over the R6 object:
# print.Portfolio()   -> name, #lots, current value, top positions
# summary.Portfolio() -> key metrics (return, vol, Sharpe, drawdown, P&L)
# plot.Portfolio()    -> allocation + value-over-time
```

**Positions, valuation & P&L (vectorized).** A lot contributes its `quantity` on dates where `buy_date <= date` and (`sell_date` is NA or `date < sell_date`). Position per ticker = sum of contributing lots; value = Σ position·price (join lots↔prices on date×ticker). Realized P&L = Σ over closed lots of `quantity·(sell_price − buy_price)`; unrealized = Σ over open lots of `quantity·(price_latest − buy_price)`. All set-based `dplyr` joins — no per-row loops.

### 7.4 Why R6 here (defense note)
A portfolio is naturally **stateful and mutable** (you add/remove holdings and re-query). R6's reference semantics avoid copying large price tables on every change, and method chaining gives a clean fluent API (`pf$add_holding(a, 10)$add_holding(b, 5)`). S3 on top gives users the familiar `print(pf)` / `summary(pf)` experience.

---

## 8. Analytics layer — returns & risk

All metrics are pure functions of numeric vectors/series → trivially testable and vectorized.

### 8.1 Returns (`returns.R`)
- **Simple:** `rₜ = Pₜ / Pₜ₋₁ − 1`
- **Log:** `rₜ = ln(Pₜ / Pₜ₋₁)`
- **Portfolio return:** `r_p = Σ wᵢ rᵢ` (weights from §7.3)
- **Annualization:** return `(1 + r̄)^f − 1`; volatility `σ·√f`, with `f` = periods/year (252 daily, 52 weekly, 12 monthly).

```r
calc_returns(prices, method = c("simple","log"))   # vector/tibble in, returns out
annualize_return(mean_period_return, freq = 252)
annualize_vol(period_sd, freq = 252)
```

### 8.2 Risk & performance (`risk.R`)
| Metric | Formula | Notes |
|--------|---------|-------|
| Volatility | `sd(r)` (annualized) | dispersion of returns |
| Sharpe | `(r̄_p − r_f) / σ_p` | annualized; `r_f` = risk-free |
| Sortino | `(r̄_p − r_f) / σ_downside` | downside deviation only |
| Max drawdown | `maxₜ (peakₜ − Vₜ)/peakₜ` | from cumulative value series |
| Calmar | `annual_return / |max_drawdown|` | stretch |
| Beta | `cov(r_a, r_m) / var(r_m)` | vs. a market series |
| VaR (historical) | `−quantile(r, 1−α)` | empirical |
| VaR (gaussian) | `−(μ + z_{1−α}·σ)` | parametric |
| VaR (Cornish-Fisher) | gaussian adjusted for skew/kurtosis | stretch |
| CVaR / ES | `−E[r | r ≤ −VaRα]` | expected shortfall |

```r
sharpe_ratio(returns, rf = 0, freq = 252)
sortino_ratio(returns, rf = 0, freq = 252)
max_drawdown(value_series)                       # returns list(mdd, peak_date, trough_date)
beta(asset_returns, market_returns)
value_at_risk(returns, level = 0.95,
              method = c("historical","gaussian","cornish-fisher"))
conditional_var(returns, level = 0.95)
```
Each function validates: numeric, non-empty, length ≥ 2 where needed, `level ∈ (0,1)` — reusing the assertion helpers from `utils-validation.R`.

---

## 9. Optimization layer (`optimization.R`)

### 9.1 Markowitz mean-variance
Given expected returns `μ` (vector) and covariance `Σ` (matrix) estimated from historical returns:

- **Minimum-variance portfolio:** `min_w wᵀΣw  s.t.  wᵀ1 = 1, w ≥ 0`.
- **Target-return frontier point:** add `wᵀμ = μ*`.
- **Maximum-Sharpe (tangency):** closed form `w ∝ Σ⁻¹(μ − r_f·1)`, then normalize; cross-checked against a grid search over the frontier.

Solved with **`quadprog::solve.QP`** (standard QP). Long-only by default (`w ≥ 0`); `allow_short = TRUE` drops the non-negativity constraints.

```r
efficient_frontier(returns, n_points = 50, allow_short = FALSE)
#   -> tibble(target_return, risk, sharpe, weights = list-column)
optimize_portfolio(returns,
                   objective = c("min_variance","max_sharpe","target_return"),
                   target = NULL, rf = 0, allow_short = FALSE)
#   -> list(weights, exp_return, risk, sharpe)
```

### 9.2 Numerical robustness (defense note)
Sample covariance can be near-singular / non-PSD. Mitigations: (a) ridge regularization `Σ + λI` with small `λ`; (b) validate `Σ` is symmetric PSD before solving; (c) `tryCatch` the solver and surface a clear message if infeasible. This is where defensive programming meets numerical analysis — a strong talking point.

---

## 10. Rcpp Monte Carlo engine (`src/monte_carlo.cpp` + `monte-carlo.R`)

### 10.1 Why Rcpp here (justification — not a token use)
Monte Carlo over a portfolio is an inherently **loop-heavy, repetitive** workload: `n_sims × horizon × n_assets` random draws and updates. Lesson 10b explicitly notes that *simulations and bootstrapping are where C++ shines*. A pure-R implementation is slow; this is a genuine, well-motivated use of Rcpp — exactly what the grader wants to see.

### 10.2 Algorithm
1. Estimate `μ` (mean daily returns per asset) and `Σ` (covariance) from history.
2. Cholesky factor `Σ = L Lᵀ` (computed once, in R, passed in).
3. For each simulation `s = 1..n_sims`:
   - Portfolio value `V = V₀`.
   - For each day `t = 1..horizon`: draw `z ~ N(0, I)`; correlated asset returns `r = μ + L z`; portfolio return `r_p = wᵀr`; compound `V *= (1 + r_p)`.
   - Record terminal `V_s` (and optionally the full path for the fan chart).
4. From `{V_s}`: terminal distribution, percentiles, **VaR/CVaR**, probability `V < V₀`.

### 10.3 Signatures
```cpp
// [[Rcpp::export]]
Rcpp::List mc_simulate_cpp(NumericVector mu, NumericMatrix L, NumericVector weights,
                           double init_value, int horizon, int n_sims,
                           bool keep_paths = false);
//   returns List(terminal = NumericVector,
//                paths = NumericMatrix or R_NilValue,
//                var = double, cvar = double, p_loss = double)
```
```r
# R wrapper: estimates mu/Sigma, does Cholesky, calls C++, wraps result + S3 plot
monte_carlo(portfolio, horizon = 252, n_sims = 10000,
            level = 0.95, keep_paths = TRUE, seed = NULL)
#   -> object of class "mc_result"; plot.mc_result() = fan chart + terminal histogram
```

### 10.4 Correctness & benchmark plan
- **R reference** `mc_simulate_R()` with identical logic (and identical RNG seeding strategy) for validation via `all.equal()` on summary statistics (exact path equality is not expected across languages — document the rounding point from lesson 10a).
- **Benchmark** with `rbenchmark::benchmark()` / `system.time()`; record the speedup (expected: large, since this is the C++ sweet spot). The benchmark table goes into the README and the presentation — concrete evidence of technique #5 + #6.
- Use **Rcpp sugar** where it keeps code clear (`mean`, `na_omit`); the `sample`-based bootstrap variant (stretch) mirrors the lesson-10b example directly.

---

## 11. Portfolio quality score (`quality-score.R`)

The brief asks for a "simple portfolio quality score". We make it a transparent, defensible composite mapped to **0–100**:

```
score = 100 * ( w₁ · f_sharpe + w₂ · f_diversification + w₃ · f_drawdown )
```
- `f_sharpe` — Sharpe ratio squashed to [0,1] (e.g., logistic/clamped).
- `f_diversification` — based on the **Herfindahl-Hirschman Index** `HHI = Σ wᵢ²`; effective number of assets `= 1/HHI`; normalized to [0,1]. Penalizes concentration.
- `f_drawdown` — `1 − min(|max_drawdown|/threshold, 1)`. Penalizes deep historical losses.
- Default weights `w₁=w₂=w₃=1/3`, exposed as arguments.

Every term is explainable in one sentence — important for defense. The function returns the score **and its components** so the dashboard can show a breakdown.

---

## 12. Presentation layer — Shiny dashboard (`inst/app`)

### 12.1 Framework & structure
`shinydashboard` (lesson 09): `dashboardPage(header, sidebar, body)`. Sidebar = navigation menu; body = one `tabItem` per analysis area. The app calls **only** the package's exported API — no business logic in the server.

### 12.2 Tabs
1. **Data & Import** — choose source (live/sample), enter tickers + date range, or upload holdings CSV; validation feedback; "Fetch / Build portfolio" `actionButton`.
2. **Overview** — `valueBox`es: total value, period return, annualized Sharpe, max drawdown, quality score; allocation donut; value-over-time line.
3. **Allocation** — allocation by asset / class / currency (interactive); holdings `DT` table.
4. **Performance** — cumulative return chart; metrics table; (stretch) benchmark overlay.
5. **Risk** — VaR/CVaR (method selectable); drawdown chart; return distribution histogram.
6. **Optimization** — interactive **efficient frontier** (current portfolio plotted on it); suggested weights for min-variance / max-Sharpe; constraint toggles (long-only / shorting).
7. **Monte Carlo** — horizon & `n_sims` controls; **fan chart** of simulated paths; terminal-value distribution; simulated VaR/CVaR and probability of loss; "Run simulation" `eventReactive` (heavy compute gated behind a button).

### 12.3 Reactive architecture (correct by construction — lesson 09)
- **Zone 1** (outside `server`): `library()`, `load_sample_prices()`, helper closures — run once.
- **Zone 2** (in `server`, outside renders): the `portfolio` reactive, the `returns` reactive, the `mc_result` `eventReactive(input$run_mc, …)` — computed once, reused across many outputs.
- **Zone 3** (inside `render*`): only final rendering (plots, tables, value boxes).
- `observeEvent` for side-effecting actions (e.g., fetch, export); `eventReactive` to gate expensive Monte Carlo behind an explicit click; `isolate` where we read inputs without taking a dependency.

This deliberate placement is itself a graded skill — the app must not recompute the simulation on every keystroke.

---

## 13. Cross-cutting concerns

### 13.1 Defensive programming (technique #1) — conventions
- Validate at the **boundary** (exported functions, R6 `initialize`, CSV import, API calls). Trust internal helpers.
- Prefer explicit `if (!cond) stop("actionable message")` for user-facing functions; `stopifnot()` for internal invariants.
- Wrap all I/O and the price API in `tryCatch`; degrade gracefully (cache → sample) with a `warning`.
- Use `on.exit()` to restore any temporarily changed options/`par`.
- A small `%||%` (null-coalescing) operator and assertion helpers live in `utils-validation.R`.

### 13.2 Vectorization & performance (technique #5) — conventions
- Default to vectorized ops and `purrr::map_*`/`vapply` over loops; pre-allocate when a loop is unavoidable.
- Compute each expensive quantity **once**, name it, reuse it (the lesson-11 "avoid repeated computation" rule — mirrored in Shiny via `reactive()`).
- Keep a short **benchmark report** (Rcpp vs R MC; vectorized vs loop returns) — both for the grade and the presentation.

### 13.3 Testing (kept light, per "minimal" polish decision)
A focused `tests/testthat/` suite covering the parts where correctness is non-obvious and most worth defending:
- Returns/risk formulas against hand-computed values.
- VaR/CVaR on a known distribution.
- Optimizer: min-variance weights sum to 1, are non-negative (long-only), and beat naive on variance.
- Validation: bad CSVs and bad inputs `expect_error` with the right messages.
- Monte Carlo: R reference vs Rcpp summary stats via `all.equal` (tolerance).

No pkgdown / CI / vignettes (deliberately deferred to save time for features).

---

## 14. Dependencies

| Purpose | Package(s) | Notes |
|---------|-----------|-------|
| OOP | `R6` | core domain classes |
| C++ | `Rcpp` | `LinkingTo` + `Imports` |
| Price data | `quantmod` | `getSymbols` (Yahoo); kept minimal to avoid pulling `PerformanceAnalytics` — we write our own analytics |
| Time series | `xts`, `zoo` | indexing/alignment under the hood |
| Data wrangling | `dplyr`, `tidyr`, `tibble`, `purrr` | vectorized transforms, `map_*` |
| Optimization | `quadprog` | `solve.QP` for Markowitz |
| Plotting | `ggplot2` (+ `plotly` optional for interactivity) | charts |
| Dashboard | `shiny`, `shinydashboard`, `DT` | UI |
| Dev/test | `devtools`, `roxygen2`, `testthat`, `rbenchmark` | Suggests |

Toolchain prerequisite: **Rtools** (Windows) for Rcpp — verified in Phase 0 via `pkgbuild::find_rtools()`.

---

## 15. Execution plan & timeline

**Window:** 2026-05-21 → 2026-06-07 (submission). ~17 days. The plan front-loads a working **vertical slice** (data → portfolio → one metric → minimal app) so a demo is always possible and the first-week presentation bonus stays reachable.

| Phase | Days (target) | Deliverable | Exit criterion |
|-------|---------------|-------------|----------------|
| **0 — Scaffolding** | 05-21 → 05-22 | Package skeleton (`create_package`), git, `DESCRIPTION`/deps, Rtools verified, `roxygen` + `check` green on an empty package | `devtools::check()` passes; a trivial Rcpp function compiles |
| **1 — Data layer** | 05-22 → 05-24 | `DataProvider`, cache, `load_sample_prices`, `import_holdings` + validation; `data-raw/` builds `sample_prices.rda` | Can fetch+cache live tickers and load sample offline |
| **2 — Domain OOP** | 05-24 → 05-26 | `Asset`, `Portfolio` (R6) + S3 `print/summary/plot`; valuation, weights, allocation, returns | `pf |> add_holding |> value_series |> plot` works end-to-end |
| **3 — Analytics** | 05-26 → 05-28 | `returns.R`, `risk.R` (Sharpe/Sortino/drawdown/beta/VaR/CVaR) + tests | Metrics match hand-computed values |
| **4 — Optimization** | 05-28 → 05-30 | `efficient_frontier`, `optimize_portfolio` (quadprog) + robustness handling | Frontier plotted; tangency cross-checks grid |
| **5 — Rcpp Monte Carlo** | 05-30 → 06-01 | `monte_carlo.cpp`, R reference, R wrapper, benchmark table | `all.equal` R vs C++; documented speedup |
| **6 — Quality score** | 06-01 | `portfolio_quality_score` + components | Returns 0–100 + breakdown |
| **7 — Shiny dashboard** | 06-01 → 06-05 | All 7 tabs wired to the package; correct zones/reactivity | Full click-through demo, offline-safe |
| **8 — Polish & defense prep** | 06-05 → 06-07 | README + benchmark report; light tests green; rehearse line-by-line defense; build source tarball | `devtools::check()` clean; tarball builds; rehearsal done |
| **Buffer** | → 06-07 EOD | Submit on Moodle | Submitted |

**Milestones:** M1 = end of Phase 2 (vertical slice / earliest demo-able). M2 = end of Phase 5 (the "beyond-course" core complete). M3 = end of Phase 7 (feature-complete app).

---

## 16. Risks & mitigations

| Risk | Likelihood | Impact | Mitigation |
|------|-----------|--------|------------|
| Price API down / rate-limited during demo | Med | High | Cache + bundled sample; dashboard defaults to sample data |
| Rcpp/Rtools toolchain issues on Windows | Med | High | Verify in Phase 0; keep the R reference so the project still runs if a machine can't compile |
| Covariance non-PSD → optimizer fails | Med | Med | Ridge regularization + PSD check + `tryCatch` with clear message |
| Scope creep (FX, benchmarks, cost basis) | High | Med | Strict MVP/stretch split (§3); stretch only after Phase 7 |
| "Defend every line" gap (AI-assisted code) | Med | High | Prefer standard techniques; comment the *why* on finance math; keep a personal formula/decision notes file; rehearse in Phase 8 |
| Time overrun | Med | Med | Vertical slice by M1; phases are independently shippable |

---

## 17. Presentation & defense preparation

- **Pitch arc:** problem → live demo (import → overview → optimize → Monte Carlo) → architecture (the 3-layer diagram) → "beyond the course" (Markowitz + MC + Rcpp speedup) → techniques map (§2.1).
- **Defense kit:** for each technique, one code snippet I can explain cold; for each formula (§8–§11), a one-line plain-English meaning; the benchmark table to justify Rcpp.
- **Per-line ownership:** since this is solo, I am responsible for 100% of the code — the readability-first principle (§0) is what makes this tractable.
- **Aim for week 1** to capture +0.5.

---

## 18. Open decisions & log

**Resolved (2026-05-21):**
- Data source → **hybrid** (live API + disk cache + bundled sample).
- Analytics depth → **optimization + Monte Carlo + risk** (the beyond-course core).
- OOP → **R6 backbone + S3 methods**.
- Engineering polish → **minimal** (focused tests, README; no pkgdown/CI/vignettes).
- Package name → **`mpt`**.
- Live price provider → **`quantmod`** (Yahoo via `getSymbols`); not `tidyquant`, to avoid bundling `PerformanceAnalytics` (we implement our own metrics).
- **Position model → transaction list (lots)** *(2026-05-21, per user)*: Portfolio is built from broker-style lots (ticker, quantity, buy date/price, optional sell date/price); positions, valuation and P&L are computed over each lot's entry→exit window. Transaction-level P&L promoted from stretch to core.
- **Sample data → real, bundled**: `sample_prices` (12 recognizable assets, 2020-2025, real Yahoo data), `sample_assets`, and `sample_transactions` (simulated broker lots, 2024-2025). Added asset class **`commodity`** for gold/silver.
- Environment → R 4.5.2; **Rtools 4.5 installed & verified** (Rcpp compiles); `devtools::check()` Status: OK with bundled data.
- **Dashboard → shinydashboard + ggplot2/plotly**, themed as a dark "modernised Bloomberg terminal" via custom CSS (amber/cyan accents, monospace data, gain/loss palette, panel header bars, KPI value boxes, ticker strip). Full tab names in the nav.
- **Build status (feature-complete):** Phases 0–7 done — all 6 techniques implemented; package passes `devtools::check()` (0/0/0) with 100 tests across 9 commits. `DataProvider` (live fetch) and the `Asset` class were deferred as optional (the demo runs fully offline on bundled data).

**Still open / remaining (all optional — the project is feature-complete):**
- `DataProvider` (live price fetch + cache) and an `Asset` class — deferred; not required (the demo works offline on bundled data).
- README and presentation/defense preparation (§17).
- Whitepaper language: currently **English**; switch to Polish if preferred for your own reference.

---

*End of whitepaper v1. Update §18 and the relevant section whenever a decision changes — this file should always reflect the current plan.*
