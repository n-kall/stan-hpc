library(cmdstanr)

stan_file <- snakemake@input[["stan"]]
exe_file  <- snakemake@output[["exe"]]


model <- cmdstan_model(
  stan_file = stan_file,
  exe_file = exe_file,
  compile = TRUE,
  force_recompile = TRUE
)

