# Offline tests for collections/_shared/R/poll.R. Sourced by run_tests.R (needs testthat loaded). No network: the clock and sleep are fakes.

fake_clock <- function() { t <- as.POSIXct("2026-12-10 13:30:00", tz = "UTC"); list(now = function() t, sleep = function(s) t <<- t + s) }
quiet <- function(...) invisible(NULL)

test_that("poll: returns as soon as the canary reports the month, without sleeping", {
  ck <- fake_clock(); slept <- 0
  r <- wait_for_release(function() TRUE, sleep = function(s) slept <<- slept + s, clock = ck$now, log = quiet)
  expect_equal(r$attempts, 1L); expect_equal(slept, 0)
})

test_that("poll: capped exponential backoff with bounded jitter, then success", {
  ck <- fake_clock(); waits <- numeric(); n <- 0
  r <- wait_for_release(function() { n <<- n + 1; n >= 6 }, initial_wait = 4, max_wait = 15, jitter = 0.2,
                        sleep = function(s) { waits <<- c(waits, s); ck$sleep(s) }, clock = ck$now, log = quiet)
  expect_equal(r$attempts, 6L); expect_length(waits, 5)
  base <- pmin(15, 4 * 2^(0:4))                                  # 4, 8, 15, 15, 15
  expect_true(all(waits >= 0.8 * base - 1e-9 & waits <= 1.2 * base + 1e-9))
})

test_that("poll: transient errors retry and Retry-After is a floor on the wait", {
  ck <- fake_clock(); waits <- numeric(); n <- 0
  r <- wait_for_release(function() { n <<- n + 1; if (n == 1) release_transient("HTTP 503", retry_after = 7, status = 503L); n >= 3 },
                        sleep = function(s) { waits <<- c(waits, s); ck$sleep(s) }, clock = ck$now, log = quiet)
  expect_equal(r$attempts, 3L); expect_equal(waits[1], 7)
  ck <- fake_clock(); waits <- numeric(); n <- 0                  # Retry-After: 0 must not produce a zero-second spin
  wait_for_release(function() { n <<- n + 1; if (n == 1) release_transient("HTTP 429", retry_after = 0, status = 429L); TRUE },
                   jitter = 0, sleep = function(s) { waits <<- c(waits, s); ck$sleep(s) }, clock = ck$now, log = quiet)
  expect_equal(waits[1], 4)
})

test_that("poll: fatal errors (403, missing env, canary bugs) stop at once with no retry", {
  ck <- fake_clock(); n <- 0
  expect_error(wait_for_release(function() { n <<- n + 1; release_fatal("HTTP 403", 403L) }, sleep = ck$sleep, clock = ck$now, log = quiet), class = "release_fatal")
  expect_equal(n, 1)
  n <- 0
  expect_error(wait_for_release(function() { n <<- n + 1; stop("subscript out of bounds") }, sleep = ck$sleep, clock = ck$now, log = quiet), class = "release_fatal")
  expect_equal(n, 1)
  expect_error(bls_series_canary("cu", "CUSR0000SA0", "2026-11", "")(), class = "release_fatal")   # no contact email: fails before any request
})

test_that("poll: times out cleanly and never sleeps past the deadline", {
  ck <- fake_clock(); total <- 0
  expect_error(wait_for_release(function() FALSE, timeout_sec = 30, sleep = function(s) { total <<- total + s; ck$sleep(s) }, clock = ck$now, log = quiet),
               class = "release_timeout")
  expect_lte(total, 30 + 1e-6)   # POSIXct arithmetic carries ~1e-8 rounding
})

test_that("poll: Retry-After parses seconds and HTTP dates", {
  now <- as.POSIXct("2026-12-10 13:30:00", tz = "UTC")
  expect_equal(parse_retry_after("12", now), 12)
  expect_equal(parse_retry_after("Thu, 10 Dec 2026 13:30:20 GMT", now), 20)
  expect_null(parse_retry_after("soon", now)); expect_null(parse_retry_after(NULL, now))
})
