#' Generate a Summary Table for a Penalized Regression (glmnet)
#'
#' This function creates a summary table for a LASSO, ridge or elastic net
#' regression fitted with \code{glmnet::glmnet()} or \code{glmnet::cv.glmnet()},
#' in the same layout as \code{\link{model.summary.table}}: the estimated
#' coefficients at the chosen penalty on the left, and model statistics on the
#' right. The table can be output as either LaTeX (for PDF reports) or plain
#' text (for console viewing).
#'
#' @details
#' Penalized estimates have no standard errors or p-values, so the coefficient
#' table shows each estimate and whether the penalty kept it in the model or
#' shrank it to exactly zero ("dropped"). The fit statistics are computed from
#' \code{x} and \code{y}, which the model object does not store: MSE is the mean
#' squared residual and R-squared is \eqn{1 - \mathrm{SSE}/\mathrm{SST}}, both on
#' the scale \code{y} was modelled on. For a \code{cv.glmnet()} fit, the table
#' also reports the cross-validated error at the chosen penalty and its
#' standard error.
#'
#' Only gaussian (least squares) fits are supported.
#'
#' @param model A fitted \code{cv.glmnet} or \code{glmnet} object.
#' @param x The predictor matrix the model was fitted to.
#' @param y The response vector the model was fitted to.
#' @param s The penalty to report. For a \code{cv.glmnet} fit, either
#'        \code{"lambda.1se"} (default) or \code{"lambda.min"}, or a number.
#'        For a \code{glmnet} fit, a single number.
#' @param title A character string used as the table's title (its LaTeX
#'        caption). Defaults to \code{"Penalized Model Summary"}. The fitted
#'        model equation is typeset on its own centered line between the title
#'        and the table.
#' @param response A character string naming the response in the equation,
#'        e.g. \code{"log(cnt)"}. Defaults to \code{"y"}.
#' @param latex Logical; if `TRUE` (default), returns a LaTeX-formatted table using `kableExtra`.
#'        If `FALSE`, prints plain-text summary tables to the console.
#' @param max.terms Largest number of nonzero predictors whose fitted equation
#'        is written out. Models with more show "too long :(" instead.
#'        Defaults to 10.
#'
#' @return If `latex = TRUE`, returns a LaTeX-formatted `kableExtra` table object
#'         (of class \code{"snazzieR_table"}, which also previews nicely when a
#'         chunk is run interactively; see \code{\link{snazzieR_table}}).
#'         If `latex = FALSE`, prints formatted summary tables to the console and returns the underlying data frame.
#'
#' @seealso \code{\link{model.summary.table}}
#' @importFrom stats coef predict
#' @importFrom knitr kable
#' @importFrom kableExtra kable_styling row_spec column_spec footnote
#' @export
#'
#' @examples
#' if (requireNamespace("glmnet", quietly = TRUE)) {
#'   x <- model.matrix(mpg ~ wt + hp + qsec + drat, data = mtcars)[, -1]
#'   y <- mtcars$mpg
#'   set.seed(1)
#'   cv.fit <- glmnet::cv.glmnet(x, y, alpha = 1, nfolds = 5)
#'
#'   # Print a plain-text version to the console
#'   glmnet.summary.table(cv.fit, x, y, response = "mpg", latex = FALSE)
#'
#'   # LaTeX table for a PDF report
#'   tbl <- glmnet.summary.table(cv.fit, x, y, response = "mpg", title = "LASSO Fit")
#' }
glmnet.summary.table <- function(model,
                                 x,
                                 y,
                                 s = "lambda.1se",
                                 title = "Penalized Model Summary",
                                 response = "y",
                                 latex = TRUE,
                                 max.terms = 10) {
  is.cv <- inherits(model, "cv.glmnet")
  if (!is.cv && !inherits(model, "glmnet")) {
    stop("`model` must be fitted with glmnet::glmnet() or glmnet::cv.glmnet().", call. = FALSE)
  }
  fit <- if (is.cv) model$glmnet.fit else model
  if (!inherits(fit, "elnet")) {
    stop("Only gaussian (least squares) glmnet fits are supported.", call. = FALSE)
  }
  if (missing(x) || missing(y)) {
    stop("`x` and `y` must be the data the model was fitted to.", call. = FALSE)
  }
  x <- as.matrix(x)
  y <- as.numeric(y)
  if (nrow(x) != length(y)) {
    stop("`x` and `y` must have the same number of observations.", call. = FALSE)
  }

  # The penalty to report
  if (is.character(s)) {
    if (!is.cv || !s %in% c("lambda.1se", "lambda.min")) {
      stop("`s` must be \"lambda.1se\", \"lambda.min\" (cv.glmnet only) or a number.", call. = FALSE)
    }
    lambda <- model[[s]]
    lambda.label <- s
  } else {
    if (!is.numeric(s) || length(s) != 1L || !is.finite(s) || s < 0) {
      stop("`s` must be a single non-negative number.", call. = FALSE)
    }
    lambda <- s
    lambda.label <- "lambda"
  }
  alpha <- glmnet_alpha(model)
  penalty.name <- if (alpha == 1) "LASSO" else if (alpha == 0) "Ridge" else "Elastic net"

  rounding.precision <- 5

  # Coefficients at the chosen penalty
  b.matrix <- stats::coef(model, s = lambda)
  b <- stats::setNames(as.numeric(b.matrix), rownames(b.matrix))
  kept <- b != 0
  kept[names(b) == "(Intercept)"] <- TRUE

  coef.table <- data.frame(
    Term = names(b),
    Estimate = round(b, rounding.precision),
    Selected = ifelse(kept, "kept", "dropped")
  )
  rownames(coef.table) <- NULL

  # Fit statistics on the scale y was modelled on
  fitted <- as.numeric(stats::predict(model, newx = x, s = lambda))
  residuals <- y - fitted
  mse <- mean(residuals^2)
  r.squared <- 1 - sum(residuals^2) / sum((y - mean(y))^2)
  n.kept <- sum(kept & names(b) != "(Intercept)")
  n.terms <- sum(names(b) != "(Intercept)")

  stat.names <- c("Penalty", lambda.label, "log(lambda)", "Terms kept", "MSE", "R-squared")
  stat.values <- c(
    if (alpha %in% c(0, 1)) penalty.name else paste0(penalty.name, " (alpha = ", format_num(alpha, 3), ")"),
    format_num(lambda, rounding.precision),
    format_num(log(lambda), rounding.precision),
    paste(n.kept, "of", n.terms),
    format_num(mse, rounding.precision),
    format_num(r.squared, rounding.precision)
  )
  if (is.cv) {
    i <- which.min(abs(model$lambda - lambda))
    stat.names <- c(stat.names, "CV MSE", "CV SE")
    stat.values <- c(stat.values,
                     format_num(model$cvm[i], rounding.precision),
                     format_num(model$cvsd[i], rounding.precision))
  }
  model.stats.table <- data.frame(Statistic = stat.names, Value = stat.values)

  notes <- c(
    paste0("Dropped terms were shrunk to exactly 0 by the ", penalty.name, " penalty."),
    "Penalized estimates have no standard errors or p-values.",
    if (is.cv) "CV MSE is the cross-validated mean squared error at the chosen lambda."
  )

  # Unpadded copy for the console (padding rows are added below for LaTeX)
  coef.table.console <- coef.table

  # Create model equation from the kept terms
  eq <- equation_from_coefs(b[kept], response, max.terms = max.terms)
  equation <- if (is.null(eq$plain)) "too long :(" else eq$plain
  latex.equation <- if (is.null(eq$latex)) "\\text{too long :(}" else eq$latex

  # Align rows
  if (nrow(coef.table) > nrow(model.stats.table)) {
    empty_rows <- data.frame(
      Statistic = rep("", nrow(coef.table) - nrow(model.stats.table)),
      Value = rep("", nrow(coef.table) - nrow(model.stats.table))
    )
    model.stats.table.aligned <- rbind(model.stats.table, empty_rows)
  } else {
    if (nrow(coef.table) < nrow(model.stats.table)) {
      diff <- nrow(model.stats.table) - nrow(coef.table)
      for (i in 1:diff) {
        coef.table[nrow(coef.table) + 1, ] <- data.frame(Term = "", Estimate = "", Selected = "")
      }
    }
    model.stats.table.aligned <- model.stats.table
  }

  final_table <- cbind(coef.table, model.stats.table.aligned)

  if (latex) {
    latex.table <- final_table[, ] |>
      kableExtra::kable(
        format = "latex",
        caption = caption_placeholder,
        digits = rounding.precision,
        row.names = FALSE
      ) |>
      kableExtra::row_spec(0, bold = TRUE) |>
      kableExtra::column_spec(1, border_left = TRUE, border_right = FALSE, bold = TRUE) |>
      kableExtra::column_spec(4, border_left = TRUE, border_right = FALSE, bold = TRUE) |>
      kableExtra::column_spec(5, border_left = FALSE, border_right = TRUE) |>
      kableExtra::kable_styling(
        latex_options = c("HOLD_position", "scale_down"),
      )
    latex.table <- append_latex_notes(latex.table, latex_escape(notes))
    latex.table <- set_latex_caption(latex.table, paste0("\\textbf{", title, "}"))
    latex.table <- insert_before_table(latex.table, paste0("$", latex.equation, "$\\par\\smallskip"))
    snazzieR_wrap(latex.table, list(preview_table(
      final_table,
      caption = paste0(title, " — ", equation),
      notes = notes,
      row.names = FALSE
    )))
  } else {
    cat(paste0("== ", title, " ==\n"))
    cat(paste0("Equation: ", equation, "\n\n"))
    cat("Coefficient Table:\n")
    print(knitr::kable(coef.table.console, format = "simple", digits = rounding.precision, row.names = FALSE))
    cat("\nModel Statistics:\n")
    print(knitr::kable(model.stats.table, format = "simple", row.names = FALSE))
    cat("\n", paste(notes, collapse = "\n"), "\n", sep = "")
    invisible(final_table)
  }
}

# ---- internal helpers --------------------------------------------------------

# The elastic net mixing parameter a glmnet / cv.glmnet fit was made with.
# glmnet's default is 1 (LASSO) when the call did not set it.
glmnet_alpha <- function(model) {
  fit <- if (inherits(model, "cv.glmnet")) model$glmnet.fit else model
  for (call in list(model$call, fit$call)) {
    if (!is.null(call) && !is.null(call$alpha)) {
      alpha <- tryCatch(eval(call$alpha, baseenv()), error = function(e) NULL)
      if (is.numeric(alpha) && length(alpha) == 1L) return(alpha)
    }
  }
  1
}
