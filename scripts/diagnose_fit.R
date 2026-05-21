library(posterior)

fit_file <- snakemake@input$fit
out_file  <- snakemake@output$summary

draws <- readRDS(fit_file)

summ <- summarise_draws(
  draws,
  rhat,
  rhat_n = ~rhat_nested(.x, superchain_ids = attr(draws, "superchain_ids"))
)

saveRDS(summ, out_file)
