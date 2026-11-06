#!/usr/bin/env Rscript
# Runs every test file under jobs/tests. Offline; reads only retained runs.
a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
d <- normalizePath(dirname(f)); while (!(file.exists(file.path(d, "README.md")) && dir.exists(file.path(d, "jobs")))) { p <- dirname(d); if (p == d) stop("root not found"); d <- p }
Sys.setenv(DASH_ROOT = d)
suppressPackageStartupMessages(library(testthat))
res <- test_dir(file.path(d, "jobs/tests"), pattern = "^test_.*\\.R$", reporter = "summary", stop_on_failure = FALSE)
df <- as.data.frame(res); cat("\nTests:", nrow(df), " failed:", sum(df$failed), " errors:", sum(df$error), " skipped:", sum(df$skipped), "\n")
quit(status = if (sum(df$failed) + sum(df$error) > 0) 1 else 0)
