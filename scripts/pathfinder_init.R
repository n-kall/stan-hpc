pth_init <- function(
                     model,
                     data,
                     n_inits,
                     num_paths = 10L,
                     single_path_draws = 40L,
                     draws = 400L,
                     history_size = 100L,
                     max_lbfgs_iters = 100L,
                     init = 0.1,
                     khat_threshold = 0.7,
                     quiet = TRUE
                     ) {
  result <- NULL
  
  pathfinder_result <- tryCatch(
    expr = {
      pf_fit <- model$pathfinder(
        data = data,
        init = init,
        num_paths = num_paths,
        single_path_draws = single_path_draws,
        draws = draws,
        history_size = history_size,
        max_lbfgs_iters = max_lbfgs_iters,
        refresh = 0,
        show_messages = !quiet,
        psis_resample = FALSE,
        calculate_lp = TRUE
      )

      pf_draws <- pf_fit$draws(format = "draws_df")

      required_vars <- c("lp__", "lp_approx__")
      missing_vars <- setdiff(required_vars, names(pf_draws))

      if (length(missing_vars) > 0L) {
        stop(
          "Pathfinder output is missing required variables: ",
          paste(missing_vars, collapse = ", ")
        )
      }

      log_weights <- pf_draws$lp__ - pf_draws$lp_approx__

      psis_fit <- posterior::pareto_smooth(
        x = log_weights,
        are_log_weights = TRUE,
        return_k = TRUE,
        verbose = FALSE
      )

      khat <- psis_fit$diagnostics$khat

      init_draws <- posterior::subset_draws(
        x = pf_draws,
        variable = c("lp__", "lp_approx__"),
        exclude = TRUE
      )

      init_draws <- posterior::weight_draws(
        x = init_draws,
        weights = psis_fit$x,
        log = TRUE
      )

      if (is.finite(khat) && khat < khat_threshold) {
        init_draws <- posterior::resample_draws(
          x = init_draws,
          ndraws = n_inits
        )

        resample_method <- "psis_resample"
      } else {
        # In the high-khat case we explicitly avoid replacement so that
        # we get distinct starting points instead of duplicates.
        init_draws <- posterior::resample_draws(
          x = init_draws,
          ndraws = n_inits,
          method = "simple_no_replace"
        )

        resample_method <- "simple_no_replace"
      }

      init_draws_df <- posterior::as_draws_df(init_draws)
      n_distinct_rows <- nrow(unique(init_draws_df))

      if (n_distinct_rows < n_inits) {
        stop(
          "Only ", n_distinct_rows, " distinct init draw(s) available for ",
          n_inits, " requested chain(s)."
        )
      }

      list(
        init_draws = init_draws,
        khat = khat,
        resample_method = resample_method,
        n_distinct_rows = n_distinct_rows,
        pathfinder_fit = pf_fit
      )
    },
    error = function(cnd) {
      warning("Pathfinder init failed: ", conditionMessage(cnd))
      NULL
    }
  )

  if (!is.null(pathfinder_result)) {
    result <- pathfinder_result$init_draws

    attr(result, "khat") <- pathfinder_result$khat
    attr(result, "resample_method") <- pathfinder_result$resample_method
    attr(result, "n_distinct_rows") <- pathfinder_result$n_distinct_rows
    attr(result, "pathfinder_fit") <- pathfinder_result$pathfinder_fit
  }

  return(result)
}

fit_superchains <- function(model, data, chains_per_superchain, superchains, iter_sampling, iter_warmup, init) {

  fits <- list()
  draws <- list()
  for (fit in 1:superchains) {
    superchain_init <- posterior::subset_draws(init, iter = fit)
    f <- model$sample(
      data = data, init = superchain_init,
      chains = chains_per_superchain,
      iter_sampling = iter_sampling,
      iter_warmup = iter_warmup
    )
    fits <- list(fits, f)
    draws <- c(draws, list(f$draws()))
  }

  d <- posterior::bind_draws(draws, along = "chain")
  attr(d, "superchain_ids") <- rep(1:superchains, each = chains_per_superchain)
  
  return(d)
}


m <- cmdstan_model(write_stan_file(example_powerscale_model("eight_schools")$model))
d <- example_powerscale_model("eight_schools")$data

i <- pth_init(m, d, 25)

j <- fit_superchains(model = m,
                     data = d, chains_per_superchain = 4, superchains = 10, iter_sampling = 10, iter_warmup = 200, init = i)

summarise_draws(j, rhat, rhat_nested = ~rhat_nested(.x, superchain_ids = attr(j, "superchain_ids")))

