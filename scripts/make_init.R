library(cmdstanr)
library(posterior)

stopifnot(exists("snakemake"))

stan_data     <- readRDS(snakemake@input[["data"]])
exe_file      <- snakemake@input[["exe"]]
out_file      <- snakemake@output[["init"]]
n_superchains <- snakemake@params[["n_superchains"]]
seed          <- snakemake@params[["seed"]]

set.seed(seed)

model <- cmdstan_model(
  exe_file = exe_file,
  compile = FALSE
)

pf_fit <- model$pathfinder(
  data = stan_data,
  seed = seed,
  num_paths = 10L,
  single_path_draws = 40L,
  draws = 400L,
  history_size = 100L,
  max_lbfgs_iters = 100L,
  psis_resample = FALSE,
  calculate_lp = TRUE,
  refresh = 0,
  show_messages = FALSE
)

pf_draws <- pf_fit$draws(format = "draws_df")

required_vars <- c("lp__", "lp_approx__")
missing_vars <- setdiff(required_vars, names(pf_draws))

if (length(missing_vars) > 0L) {
  stop(
    "Pathfinder output missing required variables: ",
    paste(missing_vars, collapse = ", ")
  )
}

log_weights <- pf_draws$lp__ - pf_draws$lp_approx__

psis_fit <- pareto_smooth(
  x = log_weights,
  are_log_weights = TRUE,
  return_k = TRUE,
  verbose = FALSE
)

khat <- psis_fit$diagnostics$khat

init_draws <- subset_draws(
  x = pf_draws,
  variable = c("lp__", "lp_approx__"),
  exclude = TRUE
)

init_draws <- weight_draws(
  x = init_draws,
  weights = psis_fit$x,
  log = TRUE
)

if (is.finite(khat) && khat < 0.7) {
  init_draws <- resample_draws(
    x = init_draws,
    ndraws = n_superchains
  )
  resample_method <- "psis_resample"
} else {
  init_draws <- resample_draws(
    x = init_draws,
    ndraws = n_superchains,
    method = "simple_no_replace"
  )
  resample_method <- "simple_no_replace"
}

init_df <- as_draws_df(init_draws)
n_distinct <- nrow(unique(init_df))

if (n_distinct < n_superchains) {
  stop(
    "Only ", n_distinct,
    " distinct init draw(s) available for ",
    n_superchains, " superchains."
  )
}

attr(init_draws, "khat") <- khat
attr(init_draws, "resample_method") <- resample_method
attr(init_draws, "pathfinder_fit") <- pf_fit

saveRDS(init_draws, out_file)
