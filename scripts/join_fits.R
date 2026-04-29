library(posterior)

fit_files <- snakemake@input$fits
out_file  <- snakemake@output$draws

superchain_ids <- as.numeric(snakemake@params$superchain_ids)

draws_list <- lapply(fit_files, readRDS)

draws <- bind_draws(draws_list, along = "chain")

attr(draws, "superchain_ids") <- superchain_ids

saveRDS(draws, out_file)
