library(cmdstanr)
library(posterior)

stan_data <- readRDS(snakemake@input$data)
inits <- readRDS(snakemake@input$init)
exe_file <- snakemake@input$exe
out_file <- snakemake@output$fit

iter_warmup <- snakemake@params$iter_warmup
iter_sampling <- snakemake@params$iter_sampling

seed <- snakemake@params$seed

model <- cmdstan_model(
  exe_file = exe_file,
  compile = FALSE
)

superchain_id <- snakemake@params[["superchain_id"]]

init <- inits[superchain_id,]

fit <- model$sample(
  data = stan_data,
  seed = seed,
  chains = 1,
  parallel_chains = 1,
  init = init,
  iter_warmup = iter_warmup,
  iter_sampling = iter_sampling
)

draws <- fit$draws()

saveRDS(draws, out_file)
