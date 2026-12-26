test_that("erglm_model methods for erplots' generics are registered when erplots is loaded", {
  skip_if_not_installed("erplots")

  mod <- erglm_model(ae1 ~ aucss, erglm_data, family = binomial())
  pred <- erplots::er_predict(mod, erglm_data[1:5, ])
  expect_s3_class(pred, "data.frame")
  expect_true(all(c("fit_resp", "ci_lower", "ci_upper") %in% names(pred)))

  sim <- erplots::er_simulate(mod, erglm_data[1:5, ], nsim = 2, seed = 1)
  expect_s3_class(sim, "data.frame")
  expect_equal(nrow(sim), 10L)
  # sim_resp is the erplots er_vpc_add_simulated(model = ...) contract addition:
  # a full response-scale draw (0/1 for a binomial model), not just the
  # expected-response fit_resp
  expect_true(all(c("fit_resp", "sim_resp") %in% names(sim)))
  expect_true(all(sim$sim_resp %in% c(0, 1)))

  smm <- erplots::er_summary(mod)
  expect_true(is.list(smm))
  expect_true(all(c("p_value", "p_value_test", "coefficients", "glance") %in% names(smm)))
  expect_equal(smm$p_value_test, "Wald")

  smm_lrt <- erplots::er_summary(mod, test = "lrt")
  expect_equal(smm_lrt$p_value_test, "LRT")
  expect_equal(smm_lrt$p_value, stats::anova(mod, test = "LRT")[2, "Pr(>Chi)"])

  expect_s3_class(smm$coefficients, "data.frame")
  expect_equal(nrow(smm$coefficients), 2L)
  expect_true(all(c("term", "estimate", "std_error", "statistic", "p_value", "conf_low", "conf_high") %in% names(smm$coefficients)))

  expect_s3_class(smm$glance, "data.frame")
  expect_equal(nrow(smm$glance), 1L)
  expect_true(all(c("n", "df_residual", "logLik", "aic", "bic", "deviance", "r_squared", "converged") %in% names(smm$glance)))
  # binomial family/link isn't the OLS case, so r_squared isn't meaningful
  expect_true(is.na(smm$glance$r_squared))
})

test_that("er_summary extracts p-values generically across dispersion parameterisations", {
  skip_if_not_installed("erplots")

  mod_gauss <- erglm_model(biomarker_change ~ aucss, erglm_data, family = gaussian())
  smm_gauss <- erplots::er_summary(mod_gauss)
  coefs <- summary(mod_gauss)$coefficients
  expect_equal(smm_gauss$p_value, unname(coefs[2, "Pr(>|t|)"]))
  # gaussian + identity link is the OLS case, so r_squared is meaningful
  expect_false(is.na(smm_gauss$glance$r_squared))

  mod_pois <- erglm_model(ae_count ~ aucss, erglm_data, family = poisson())
  smm_pois <- erplots::er_summary(mod_pois)
  coefs_pois <- summary(mod_pois)$coefficients
  expect_equal(smm_pois$p_value, unname(coefs_pois[2, "Pr(>|z|)"]))
})

test_that("er_simulate()'s sim_resp column uses family-appropriate noise", {
  skip_if_not_installed("erplots")

  mod_gauss <- erglm_model(biomarker_change ~ aucss, erglm_data, family = gaussian())
  sim_gauss <- erplots::er_simulate(mod_gauss, erglm_data[1:5, ], nsim = 3, seed = 2)
  expect_true(all(c("fit_resp", "sim_resp") %in% names(sim_gauss)))
  # continuous, unbounded-ish response -- shouldn't collapse onto fit_resp exactly
  expect_false(isTRUE(all.equal(sim_gauss$sim_resp, sim_gauss$fit_resp)))

  mod_pois <- erglm_model(ae_count ~ aucss, erglm_data, family = poisson())
  sim_pois <- erplots::er_simulate(mod_pois, erglm_data[1:5, ], nsim = 3, seed = 3)
  expect_true(all(c("fit_resp", "sim_resp") %in% names(sim_pois)))
  expect_true(all(sim_pois$sim_resp == round(sim_pois$sim_resp)))
  expect_true(all(sim_pois$sim_resp >= 0))
})

test_that("er_summary.erglm_model defaults to Wald and reports p_value_test", {
  models <- list(
    erglm_model(ae1 ~ aucss, erglm_data, family = binomial()),
    erglm_model(ae_count ~ aucss, erglm_data, family = poisson()),
    erglm_model(biomarker_change ~ aucss, erglm_data, family = gaussian()),
    erglm_model(ae_duration ~ aucss, erglm_data, family = Gamma(link = "log"))
  )

  for (mod in models) {
    coefs <- summary(mod)$coefficients
    p_col <- grep("^Pr\\(", colnames(coefs))[1]

    smm_default <- er_summary.erglm_model(mod)
    smm_wald <- er_summary.erglm_model(mod, test = "wald")

    expect_equal(smm_default$p_value_test, "Wald")
    expect_equal(smm_default$p_value, unname(coefs[2, p_col]))
    expect_equal(smm_wald, smm_default)
  }
})

test_that("er_summary.erglm_model supports test = 'lrt' against the null model", {
  models <- list(
    erglm_model(ae1 ~ aucss, erglm_data, family = binomial()),
    erglm_model(ae_count ~ aucss, erglm_data, family = poisson()),
    erglm_model(biomarker_change ~ aucss, erglm_data, family = gaussian()),
    erglm_model(ae_duration ~ aucss, erglm_data, family = Gamma(link = "log"))
  )

  for (mod in models) {
    smm_wald <- er_summary.erglm_model(mod, test = "wald")
    smm_lrt <- er_summary.erglm_model(mod, test = "lrt")

    expect_equal(smm_lrt$p_value_test, "LRT")
    expect_equal(smm_lrt$p_value, stats::anova(mod, test = "LRT")[2, "Pr(>Chi)"])
    expect_false(identical(smm_lrt$p_value, smm_wald$p_value))
    expect_equal(smm_lrt$coefficients, smm_wald$coefficients)
    expect_equal(smm_lrt$glance, smm_wald$glance)
  }

  mod_sub <- erglm_model(ae1 ~ aucss, erglm_data[1:30, ], family = binomial())
  expect_false(isTRUE(all.equal(
    er_summary.erglm_model(mod_sub, test = "lrt")$p_value,
    er_summary.erglm_model(mod_sub, test = "wald")$p_value
  )))
})

test_that("er_summary.erglm_model computes LRT against null model for multi-term models", {
  mod_null <- erglm_model(ae1 ~ 1, erglm_data, family = binomial())
  mod_multi <- erglm_model(ae1 ~ aucss + sex, erglm_data, family = binomial())

  smm <- er_summary.erglm_model(mod_multi, test = "lrt")
  expected_p <- stats::anova(mod_null, mod_multi, test = "LRT")[2, "Pr(>Chi)"]

  expect_equal(smm$p_value_test, "LRT")
  expect_equal(smm$p_value, expected_p)
})

test_that("er_summary.erglm_model validates test and returns NULL for intercept-only models", {
  mod_null <- erglm_model(ae1 ~ 1, erglm_data, family = binomial())
  expect_null(er_summary.erglm_model(mod_null))
  expect_null(er_summary.erglm_model(mod_null, test = "lrt"))

  mod <- erglm_model(ae1 ~ aucss, erglm_data, family = binomial())
  expect_error(er_summary.erglm_model(mod, test = "invalid"), "should be one of")
  expect_error(er_summary.erglm_model(mod_null, test = "invalid"), "should be one of")
})
