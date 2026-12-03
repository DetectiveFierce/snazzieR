quiet <- function(expr) withr::with_output_sink(tempfile(), expr)

glmnet_data <- function() {
  x <- model.matrix(mpg ~ wt + hp + qsec + drat + carb, data = mtcars)[, -1]
  list(x = x, y = mtcars$mpg)
}

test_that("glmnet.summary.table reports the coefficients at the chosen lambda", {
  skip_if_not_installed("glmnet")
  d <- glmnet_data()
  set.seed(575)
  cv.fit <- glmnet::cv.glmnet(d$x, d$y, alpha = 1, nfolds = 5)
  out <- quiet(glmnet.summary.table(cv.fit, d$x, d$y, response = "mpg", latex = FALSE))
  expect_named(out, c("Term", "Estimate", "Selected", "Statistic", "Value"))

  b <- as.numeric(coef(cv.fit, s = "lambda.1se"))
  terms <- out$Term[out$Term != ""]
  expect_equal(as.numeric(out$Estimate[seq_along(terms)]), b, tolerance = 1e-4)
  expect_equal(out$Selected[seq_along(terms)][-1] == "dropped", b[-1] == 0)

  value <- function(name) out$Value[out$Statistic == name]
  fitted <- as.numeric(predict(cv.fit, newx = d$x, s = "lambda.1se"))
  expect_equal(as.numeric(value("MSE")), mean((d$y - fitted)^2), tolerance = 1e-4)
  expect_equal(as.numeric(value("R-squared")),
               1 - sum((d$y - fitted)^2) / sum((d$y - mean(d$y))^2), tolerance = 1e-4)
  expect_equal(as.numeric(value("lambda.1se")), cv.fit$lambda.1se, tolerance = 1e-4)
  expect_equal(value("Penalty"), "LASSO")
  expect_equal(as.numeric(value("CV MSE")), cv.fit$cvm[cv.fit$index["1se", 1]], tolerance = 1e-4)
})

test_that("lambda.min and plain glmnet fits work", {
  skip_if_not_installed("glmnet")
  d <- glmnet_data()
  set.seed(575)
  cv.fit <- glmnet::cv.glmnet(d$x, d$y, alpha = 1, nfolds = 5)
  out <- quiet(glmnet.summary.table(cv.fit, d$x, d$y, s = "lambda.min", latex = FALSE))
  expect_true("lambda.min" %in% out$Statistic)

  fit <- glmnet::glmnet(d$x, d$y, alpha = 0)
  out <- quiet(glmnet.summary.table(fit, d$x, d$y, s = 1, latex = FALSE))
  expect_equal(out$Value[out$Statistic == "Penalty"], "Ridge")
  expect_false("CV MSE" %in% out$Statistic)
})

test_that("glmnet.summary.table returns a previewable LaTeX table", {
  skip_if_not_installed("glmnet")
  d <- glmnet_data()
  set.seed(575)
  cv.fit <- glmnet::cv.glmnet(d$x, d$y, alpha = 1, nfolds = 5)
  tbl <- glmnet.summary.table(cv.fit, d$x, d$y, response = "log(mpg)", title = "LASSO Fit")
  expect_s3_class(tbl, "snazzieR_table")
  expect_equal(lengths(regmatches(tbl, gregexpr("\\caption{", tbl, fixed = TRUE))), 1L)
  expect_match(tbl, "\\textbf{LASSO Fit}", fixed = TRUE)
  expect_match(tbl, "\\widehat{\\log\\left(\\text{mpg}\\right)}", fixed = TRUE)
  expect_match(tbl, "no standard errors or p-values", fixed = TRUE)
  # The equation sits above the table, not inside its \resizebox
  expect_lt(regexpr("\\widehat", tbl, fixed = TRUE), regexpr("\\resizebox", tbl, fixed = TRUE))

  withr::local_options(snazzieR.preview = "text")
  expect_output(print(tbl), "LASSO Fit")
})

test_that("bad arguments give clear errors", {
  skip_if_not_installed("glmnet")
  d <- glmnet_data()
  fit <- glmnet::glmnet(d$x, d$y)
  expect_error(glmnet.summary.table(lm(mpg ~ wt, data = mtcars), d$x, d$y), "glmnet::glmnet")
  expect_error(glmnet.summary.table(fit), "must be the data")
  expect_error(glmnet.summary.table(fit, d$x, d$y), "cv.glmnet only")
  expect_error(glmnet.summary.table(fit, d$x, d$y[-1], s = 1), "same number")
})
