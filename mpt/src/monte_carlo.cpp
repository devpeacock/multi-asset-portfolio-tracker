#include <Rcpp.h>
using namespace Rcpp;

// Monte Carlo engine for correlated multi-asset portfolio paths.
//
// Draws standard-normal shocks with R's RNG (R::rnorm), so for a given seed the
// results match the pure-R reference mc_simulate_R() exactly. The shocks are
// turned into correlated asset returns r = mu + L %*% z using the lower-
// triangular Cholesky factor L of the covariance matrix; the weighted portfolio
// return is compounded over the horizon. Returns the terminal value of every
// simulated path (and, optionally, the full set of paths). This nested
// simulation loop is the workload where C++ clearly beats interpreted R.
//
// [[Rcpp::export]]
List mc_simulate_cpp(NumericVector mu, NumericMatrix L, NumericVector weights,
                     double init_value, int horizon, int n_sims, bool keep_paths) {
  int n = mu.size();
  NumericVector terminal(n_sims);
  NumericMatrix paths(keep_paths ? n_sims : 0, keep_paths ? horizon : 0);

  for (int s = 0; s < n_sims; s++) {
    double value = init_value;

    for (int t = 0; t < horizon; t++) {
      // Independent standard-normal shocks, drawn in asset order so the
      // sequence matches the R reference exactly.
      NumericVector z(n);
      for (int i = 0; i < n; i++) {
        z[i] = R::rnorm(0.0, 1.0);
      }

      // Correlated asset returns r_i = mu_i + sum_{j<=i} L(i, j) * z_j,
      // accumulated straight into the weighted portfolio return.
      double port_return = 0.0;
      for (int i = 0; i < n; i++) {
        double ri = mu[i];
        for (int j = 0; j <= i; j++) {
          ri += L(i, j) * z[j];
        }
        port_return += weights[i] * ri;
      }

      value *= (1.0 + port_return);
      if (keep_paths) {
        paths(s, t) = value;
      }
    }

    terminal[s] = value;
  }

  if (keep_paths) {
    return List::create(_["terminal"] = terminal, _["paths"] = paths);
  }
  return List::create(_["terminal"] = terminal, _["paths"] = R_NilValue);
}
