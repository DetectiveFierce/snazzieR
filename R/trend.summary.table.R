#' Generate a Summary Table for a Linear Model with a Time Trend
#'
#' This function creates a summary table for a linear model that includes a
#' linear time trend, in the same layout as \code{\link{model.summary.table}}:
#' estimated coefficients, standard errors and p-values with significance codes
#' on the left, and model statistics on the right. The statistics also report
#' what the trend coefficient means over a whole period (for example a year),
#' with its confidence interval and p-value, and, when \code{newdata} is
#' supplied, how well the model predicts it. The table can be output as either
#' LaTeX (for PDF reports) or plain text (for console viewing).
#'
#' @details
#' Let \eqn{b} be the coefficient of the trend term and \eqn{k} = \code{per}.
#' For a response modelled on a log scale (\code{log()}, \code{log2()} or
#' \code{log10()}) the trend is reported as the implied growth per period,
#' \eqn{B^{k b} - 1}, where \eqn{B} is the base of the logarithm, so a
#' coefficient of 0.0003 per day on \code{log(cnt)} is reported as about
#' +11.6\% per year. For any other response it is reported as the change in the
#' response per period, \eqn{k b}. The confidence interval is the interval for
#' \eqn{b} from \code{confint()}, transformed the same way.
#'
#' When \code{newdata} is given, the model predicts it and the validation MSE,
#' RMSE, \eqn{R^2 = 1 - \mathrm{SSE}/\mathrm{SST}} and mean error
#' (observed \eqn{-} predicted) are added. For a log-scale response these are
#' computed on the original scale: predictions are back-transformed with
#' \eqn{B^{\hat{y}}} and compared to the untransformed response. The validation
#' \eqn{R^2} is out-of-sample, so it is negative when the model predicts
#' \code{newdata} worse than the mean of \code{newdata} would.
#'
#' @param model A linear model object (typically the result of `lm()`) that
#'        includes a numeric or \code{Date} time trend term.
#' @param trend A character string naming the trend coefficient, as it appears
#'        in \code{names(coef(model))} (e.g. \code{"days"}).
#' @param newdata Optional data frame of validation observations. If supplied,
#'        validation statistics are added to the table.
#' @param title A character string used as the table's title (its LaTeX
#'        caption). Defaults to \code{"Time Trend Model Summary"}. The fitted
#'        model equation is typeset on its own centered line between the title
#'        and the table.
#' @param latex Logical; if `TRUE` (default), returns a LaTeX-formatted table using `kableExtra`.
#'        If `FALSE`, prints plain-text summary tables to the console.
#' @param per Number of trend units in one reporting period. Defaults to 365,
#'        which turns a trend measured in days into a trend per year.
#' @param per.label A character string naming the reporting period, used in
#'        the row labels. Defaults to \code{"year"}.
#' @param level Confidence level for the trend's interval. Defaults to 0.95.
#' @param max.terms Largest number of predictors whose fitted equation is
#'        written out. Models with more predictors show "too long :(" instead.
#'        Defaults to 10.
#'
#' @return If `latex = TRUE`, returns a LaTeX-formatted `kableExtra` table object
#'         (of class \code{"snazzieR_table"}, which also previews nicely when a
#'         chunk is run interactively; see \code{\link{snazzieR_table}}).
#'         If `latex = FALSE`, prints formatted summary tables to the console and returns the underlying data frame.
#'
#' @seealso \code{\link{model.summary.table}}
#' @importFrom stats coef
#' @importFrom knitr kable
#' @importFrom kableExtra kable_styling row_spec column_spec footnote
#' @export
#'
#' @examples
#' # A log-linear model with a linear trend in days
#' airquality$days <- seq_len(nrow(airquality)) - 1
#' training <- subset(airquality, Month < 9)
#' validation <- subset(airquality, Month == 9)
#' model <- lm(log(Ozone) ~ Temp + Wind + days, data = training)
#'
#' # Print a plain-text version to the console, with growth per 30 days
#' trend.summary.table(model, trend = "days", per = 30, per.label = "month",
#'                     latex = FALSE)
#'
#' # Add validation statistics on the original Ozone scale
#' trend.summary.table(model, trend = "days", newdata = validation, per = 30,
#'                     per.label = "month", latex = FALSE)
#'
#' # LaTeX table for a PDF report
#' tbl <- trend.summary.table(model, trend = "days", per = 30, per.label = "month")
trend.summary.table <- function(model,
                                trend,
                                newdata = NULL,
                                title = "Time Trend Model Summary",
                                latex = TRUE,
                                per = 365,
                                per.label = "year",
                                level = 0.95,
                                max.terms = 10) {
  if (!inherits(model, "lm")) {
    stop("`model` must be a regression fitted with lm().", call. = FALSE)
  }
  if (missing(trend) || !is.character(trend) || length(trend) != 1L) {
    stop("`trend` must name the trend coefficient, e.g. trend = \"days\".", call. = FALSE)
  }
  b <- stats::coef(model)
  if (!trend %in% names(b) || is.na(b[[trend]])) {
    stop("`trend` must be one of the model's coefficients: ",
         paste0('"', names(b)[!is.na(b)], '"', collapse = ", "), ".", call. = FALSE)
  }
  if (!is.numeric(per) || length(per) != 1L || !is.finite(per) || per <= 0) {
    stop("`per` must be a single positive number.", call. = FALSE)
  }

  # Extract coefficient summary
  coef.summary <- summary(model)$coefficients
  model.summary <- summary(model)
  rounding.precision <- 5

  # Create coefficient table
  coef.table <- data.frame(
    Term = rownames(coef.summary),
    Estimate = round(coef.summary[, "Estimate"], rounding.precision),
    Std.Error = round(coef.summary[, "Std. Error"], rounding.precision),
    P.Value = round(coef.summary[, "Pr(>|t|)"], rounding.precision)
  )

  # Add significance codes
  coef.table$Signif. <- ifelse(coef.table$P.Value < 0.001, ":3",
    ifelse(coef.table$P.Value < 0.01, ":)",
      ifelse(coef.table$P.Value < 0.05, ":/", "")
    )
  )

  # Calculate model statistics
  mse <- mean(model.summary$residuals^2)
  r.squared <- model.summary$r.squared
  adj.r.squared <- model.summary$adj.r.squared

  # Trend over one period, as growth for a log-scale response
  response <- deparse1(stats::formula(model)[[2]])
  log.base <- response_log_base(response)
  trend.coef <- b[[trend]]
  trend.interval <- stats::confint(model, trend, level = level)[1, ]
  trend.p <- coef.summary[trend, "Pr(>|t|)"]
  per.text <- paste0("/ ", per.label)
  if (is.null(log.base)) {
    period.effect <- function(x) format_num(per * x, rounding.precision)
    trend.label <- paste("Trend", per.text)
  } else {
    period.effect <- function(x) sprintf("%+.2f%%", 100 * (log.base^(per * x) - 1))
    trend.label <- paste("Growth", per.text)
  }
  ci.label <- paste0(format_num(100 * level, 3), "% CI")

  # Unpadded copy for the console (padding rows are added below for LaTeX)
  coef.table.console <- coef.table

  # Create model equation (plain text for the console, LaTeX for the PDF)
  eq <- equation_strings(model, max.terms = max.terms)
  equation <- if (is.null(eq$plain)) "too long :(" else eq$plain
  latex.equation <- if (is.null(eq$latex)) "\\text{too long :(}" else eq$latex

  # Create model statistics table
  model.stats.table <- data.frame(
    Statistic = c("MSE", "R-squared", "R-squared adj.", trend.label, ci.label, "Trend p-value"),
    Value = c(
      format_num(mse, rounding.precision),
      format_num(r.squared, rounding.precision),
      format_num(adj.r.squared, rounding.precision),
      period.effect(trend.coef),
      paste0("[", period.effect(trend.interval[[1]]), ", ", period.effect(trend.interval[[2]]), "]"),
      format_num(trend.p, rounding.precision)
    )
  )

  # Validation statistics on the original scale of the response
  if (!is.null(newdata)) {
    validation <- trend_validation(model, newdata, log.base)
    model.stats.table <- rbind(model.stats.table, data.frame(
      Statistic = c("Valid. MSE", "Valid. RMSE", "Valid. R-squared", "Valid. mean error"),
      Value = vapply(c(validation$mse, sqrt(validation$mse), validation$r.squared, validation$mean.error),
                     function(x) format_num(x, max(rounding.precision, floor(log10(abs(x))) + 1)),
                     character(1))
    ))
  }

  # Notes under the table
  trend.note <- if (is.null(log.base)) {
    sprintf("Trend %s = %s x the %s coefficient.", per.text, format_num(per, 6), trend)
  } else {
    sprintf("Growth %s = %s^(%s x the %s coefficient) - 1.", per.text,
            if (identical(log.base, exp(1))) "e" else format_num(log.base, 3),
            format_num(per, 6), trend)
  }
  validation.note <- if (!is.null(newdata)) {
    sprintf("Validation statistics use %d observations%s; mean error = observed - predicted.",
            validation$n, if (is.null(log.base)) "" else " on the original scale")
  }
  notes <- c(trend.note, validation.note)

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
        coef.table[nrow(coef.table) + 1, ] <- data.frame(Term = "", Estimate = "", Std.Error = "", P.Value = "", Signif. = "")
      }
    }
    model.stats.table.aligned <- model.stats.table
  }

  final_table <- cbind(coef.table, model.stats.table.aligned)

  if (latex) {
    trend.symbol <- paste0("b_{\\text{", latex_escape(trend), "}}")
    tex.trend.note <- if (is.null(log.base)) {
      sprintf("Trend %s $= %s\\,%s$.", latex_escape(per.text), format_num(per, 6), trend.symbol)
    } else {
      sprintf("Growth %s $= %s^{%s\\,%s} - 1$.", latex_escape(per.text),
              if (identical(log.base, exp(1))) "e" else format_num(log.base, 3),
              format_num(per, 6), trend.symbol)
    }
    tex.notes <- c(tex.trend.note, latex_escape(validation.note))
    latex.table <- final_table[, ] |>
      kableExtra::kable(
        format = "latex",
        caption = caption_placeholder,
        digits = rounding.precision,
        row.names = FALSE
      ) |>
      kableExtra::row_spec(0, bold = TRUE) |>
      kableExtra::column_spec(1, border_left = TRUE, border_right = FALSE, bold = TRUE) |>
      kableExtra::column_spec(6, border_left = TRUE, border_right = FALSE, bold = TRUE) |>
      kableExtra::column_spec(7, border_left = FALSE, border_right = TRUE) |>
      kableExtra::footnote(
        general = c("", "", "", "significance codes -  :3 -  $<$0.001 ", ":) - $<$0.01", ":/ - $<$0.05 ", ""),
        general_title = "",
        footnote_as_chunk = TRUE,
        escape = FALSE,
        threeparttable = TRUE
      ) |>
      kableExtra::kable_styling(
        latex_options = c("HOLD_position", "scale_down"),
      )
    latex.table <- append_latex_notes(latex.table, tex.notes)
    latex.table <- set_latex_caption(latex.table, paste0("\\textbf{", title, "}"))
    latex.table <- insert_before_table(latex.table, paste0("$", latex.equation, "$\\par\\smallskip"))
    snazzieR_wrap(latex.table, list(preview_table(
      final_table,
      caption = paste0(title, " — ", equation),
      notes = c("significance codes:  :3 < 0.001,  :) < 0.01,  :/ < 0.05", notes),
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

# Base of the logarithm a response is modelled on, or NULL when the response
# is not a log() / log2() / log10() transform.
response_log_base <- function(response) {
  if (grepl("^log\\(", response) && !grepl(",", response, fixed = TRUE)) return(exp(1))
  if (grepl("^log2\\(", response)) return(2)
  if (grepl("^log10\\(", response)) return(10)
  NULL
}

# Out-of-sample MSE, R^2 and mean error of `model` on `newdata`, on the
# original scale of the response when it is modelled on a log scale.
trend_validation <- function(model, newdata, log.base) {
  response.expr <- stats::formula(model)[[2]]
  env <- environment(stats::formula(model))
  predicted <- stats::predict(model, newdata = newdata)
  if (is.null(log.base)) {
    observed <- eval(response.expr, newdata, env)
  } else {
    observed <- eval(response.expr[[2]], newdata, env)
    predicted <- log.base^predicted
  }
  ok <- is.finite(observed) & is.finite(predicted)
  if (!any(ok)) stop("`newdata` has no complete observations to validate on.", call. = FALSE)
  errors <- observed[ok] - predicted[ok]
  list(
    n = sum(ok),
    mse = mean(errors^2),
    r.squared = 1 - sum(errors^2) / sum((observed[ok] - mean(observed[ok]))^2),
    mean.error = mean(errors)
  )
}
