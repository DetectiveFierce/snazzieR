quiet <- function(expr) withr::with_output_sink(tempfile(), expr)

trend_data <- function() {
  d <- airquality[stats::complete.cases(airquality), ]
  d$days <- as.numeric(as.Date(paste(1973, d$Month, d$Day, sep = "-")) - as.Date("1973-05-01"))
  d
}

test_that("trend.summary.table reports growth per period for a log response", {
  d <- trend_data()
  m <- lm(log(Ozone) ~ Temp + Wind + days, data = d)
  out <- quiet(trend.summary.table(m, trend = "days", per = 30, per.label = "month", latex = FALSE))
  expect_named(out, c("Term", "Estimate", "Std.Error", "P.Value", "Signif.", "Statistic", "Value"))

  b <- coef(m)[["days"]]
  ci <- confint(m, "days")
  expect_equal(out$Value[out$Statistic == "Growth / month"], sprintf("%+.2f%%", 100 * (exp(30 * b) - 1)))
  expect_equal(out$Value[out$Statistic == "95% CI"],
               sprintf("[%+.2f%%, %+.2f%%]", 100 * (exp(30 * ci[1]) - 1), 100 * (exp(30 * ci[2]) - 1)))
  expect_equal(as.numeric(out$Value[out$Statistic == "R-squared"]), summary(m)$r.squared, tolerance = 1e-4)
  expect_output(trend.summary.table(m, trend = "days", latex = FALSE), "Growth / year = e^(365 x the days coefficient) - 1.",
                fixed = TRUE)
})

test_that("an untransformed response reports the change per period", {
  d <- trend_data()
  m <- lm(Ozone ~ Temp + days, data = d)
  out <- quiet(trend.summary.table(m, trend = "days", per = 7, per.label = "week", latex = FALSE))
  expect_equal(as.numeric(out$Value[out$Statistic == "Trend / week"]), 7 * coef(m)[["days"]], tolerance = 1e-4)
  expect_false(any(grepl("%", out$Value[out$Statistic == "Trend / week"], fixed = TRUE)))
})

test_that("validation statistics are on the original scale", {
  d <- trend_data()
  training <- subset(d, Month < 9)
  validation <- subset(d, Month == 9)
  m <- lm(log(Ozone) ~ Temp + Wind + days, data = training)
  out <- quiet(trend.summary.table(m, trend = "days", newdata = validation, latex = FALSE))

  predicted <- exp(predict(m, newdata = validation))
  errors <- validation$Ozone - predicted
  value <- function(name) as.numeric(out$Value[out$Statistic == name])
  expect_equal(value("Valid. MSE"), mean(errors^2), tolerance = 1e-4)
  expect_equal(value("Valid. RMSE"), sqrt(mean(errors^2)), tolerance = 1e-4)
  expect_equal(value("Valid. mean error"), mean(errors), tolerance = 1e-4)
  expect_equal(value("Valid. R-squared"),
               1 - sum(errors^2) / sum((validation$Ozone - mean(validation$Ozone))^2), tolerance = 1e-4)
})

test_that("trend.summary.table returns a previewable LaTeX table", {
  d <- trend_data()
  m <- lm(log(Ozone) ~ Temp + days, data = d)
  tbl <- trend.summary.table(m, trend = "days", newdata = d, title = "Ozone Trend")
  expect_s3_class(tbl, "snazzieR_table")
  expect_equal(lengths(regmatches(tbl, gregexpr("\\caption{", tbl, fixed = TRUE))), 1L)
  expect_match(tbl, "\\textbf{Ozone Trend}", fixed = TRUE)
  expect_match(tbl, "\\widehat{\\log\\left(\\text{Ozone}\\right)}", fixed = TRUE)
  expect_match(tbl, "Growth / year $= e^{365\\,b_{\\text{days}}} - 1$.", fixed = TRUE)
  expect_match(tbl, "\\%", fixed = TRUE)

  withr::local_options(snazzieR.preview = "text")
  expect_output(print(tbl), "Ozone Trend")
})

test_that("bad arguments give clear errors", {
  m <- lm(mpg ~ wt + hp, data = mtcars)
  expect_error(trend.summary.table(m), "must name the trend coefficient")
  expect_error(trend.summary.table(m, trend = "days"), "must be one of the model's coefficients")
  expect_error(trend.summary.table(m, trend = "hp", per = 0), "single positive number")
  expect_error(trend.summary.table(list(), trend = "hp"), "fitted with lm")
})
