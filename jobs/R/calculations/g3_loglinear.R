# logLinearProjection(), vendored VERBATIM (deparsed) from the installed tidyusmacro 0.3.0 so this project
# does not depend on a local development package. Author: Mike Konczal. License: MIT + file LICENSE.
# Installed package: Built R 4.4.2, 2026-10-21 18:41:09 UTC; no recorded remote or commit (provenance gap, see
# jobs/provenance/g3.md). Semantics: per group, OLS of log(value) on the numeric date over [start_date, end_date],
# then exp(prediction) for every date >= start_date; NA elsewhere. Comments were lost in deparse.
logLinearProjection <- function (date, value, start_date, end_date, group = NULL, data = NULL) 
{
    rlang::check_installed(c("dplyr", "rlang"))
    date_q <- rlang::enquo(date)
    value_q <- rlang::enquo(value)
    group_q <- rlang::enquo(group)
    first_arg <- tryCatch(rlang::eval_tidy(date_q), error = function(e) NULL)
    if (is.data.frame(first_arg)) {
        stop("As of tidyusmacro 0.2.0, logLinearProjection() takes bare column ", 
            "names and is designed for use inside mutate(): ", 
            "mutate(proj = logLinearProjection(date, value, start_date, end_date)). ", 
            "The old interface logLinearProjection(tbl, \"date_col\", \"value_col\", ...) ", 
            "is no longer supported. See ?logLinearProjection.", 
            call. = FALSE)
    }
    if (is.null(data)) {
        data <- dplyr::pick(dplyr::everything())
        grp_vals <- dplyr::cur_group()
        if (ncol(grp_vals) > 0) {
            data <- dplyr::bind_cols(grp_vals[rep(1, nrow(data)), 
                , drop = FALSE], data)
        }
    }
    start_date <- as.Date(start_date)
    end_date <- as.Date(end_date)
    has_group <- !rlang::quo_is_null(group_q)
    df <- dplyr::mutate(data, .row_id = dplyr::row_number(), 
        .date = as.Date(!!date_q), .value = suppressWarnings(as.numeric(!!value_q)))
    if (has_group) {
        df <- dplyr::group_by(df, !!group_q, .add = FALSE)
    }
    out <- dplyr::arrange(dplyr::ungroup(dplyr::group_modify(dplyr::mutate(dplyr::arrange(df, 
        .date, .by_group = TRUE), .calib = .date >= start_date & 
        .date <= end_date, .t = as.numeric(.date)), function(d, 
        ...) {
        fit_data <- d[d$.calib & is.finite(d$.value) & d$.value > 
            0, ]
        proj <- rep(NA_real_, nrow(d))
        if (nrow(fit_data) >= 2) {
            fit <- stats::lm(log(.value) ~ .t, data = fit_data)
            idx <- which(d$.date >= start_date)
            if (length(idx)) {
                proj[idx] <- exp(stats::predict(fit, newdata = d[idx, 
                  c(".t"), drop = FALSE]))
            }
        }
        dplyr::tibble(.row_id = d$.row_id, projection = proj)
    })), .row_id)
    out$projection
}
