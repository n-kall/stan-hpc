raw_files <- snakemake@input[["raw"]]
out_file  <- snakemake@output[["data"]]
seed      <- snakemake@params[["seed"]]

raw_data <- list(y = rbinom(100, 1, 0.3))

stan_data <- list(
  N = length(raw_data[[1]]),
  y = as.numeric(raw_data[[1]])
)


stopifnot(is.list(stan_data))
stopifnot(all(vapply(stan_data, is.atomic, logical(1))))

saveRDS(stan_data, out_file)
