# Reference implementation of every labor share the page can build. The engine in piece.js must agree with this to 1e-12
# (tests/measures.test.cjs reads fixtures this file writes). Formulas follow Karabarbounis (2024, JEP) sec. 2.1-2.2; departures are
# listed in data/PROVENANCE.md.
#
# Choices (defaults are Karabarbounis's preferred "Total: Proprietors Same Share"):
#   scope   total | corporate | nonfin     whole domestic economy, or corporate / nonfinancial corporate business only
#   props   share | wage | capital | half | most | labor
#                                          proprietors' income: split like the rest of the economy (dropped from the denominator),
#                                          impute employee pay to the self-employed (BLS-style), or count 0%, 50%, 75% (Smith, Yagan,
#                                          Zidar and Zwick 2019) or 100% of it as labor
#   taxes   split | capital                taxes on production less subsidies: split like the rest (dropped from denominator), or capital
#   housing in | out                       keep or remove the housing sector (owner- and tenant-occupied)
#   govt    in | out                       keep or remove general government
#   dep     gross | net                    GDP, or net of consumption of fixed capital
#   ipp     capitalized | expensed         treat private software, R&D and entertainment originals as investment (BEA since 1999/2013) or as
#                                          intermediate expenses (pre-1999 rules; Koh, Santaeulalia-Llopis and Zheng 2020)
#   income  gdp | gdi                      product-side or income-side total
# Corporate scopes ignore props, housing, govt, ipp and income (none applies inside corporate business).

DEFAULT_CHOICES <- list(scope = "total", props = "share", taxes = "split", housing = "in", govt = "in", dep = "gross",
                        ipp = "capitalized", income = "gdp")

# Combinations the page refuses, with the reason it shows. Returns NULL when allowed.
choice_blocked <- function(ch) {
  if (ch$scope == "total" && ch$dep == "net" && ch$ipp == "expensed")
    return("Net of depreciation with R&D expensed needs depreciation on intellectual property alone, which the NIPA flat files do not carry.")
  NULL
}

labor_share <- function(c, ch = DEFAULT_CHOICES) {
  ch <- utils::modifyList(DEFAULT_CHOICES, ch)
  if (!is.null(choice_blocked(ch))) stop(choice_blocked(ch))
  if (ch$scope %in% c("corporate", "nonfin")) {
    p <- if (ch$scope == "corporate") "c_" else "nfc_"
    Y <- c[[paste0(p, "gva")]]; CE <- c[[paste0(p, "comp")]]; Tx <- c[[paste0(p, "tax")]]; CFC <- c[[paste0(p, "cfc")]]
    if (ch$dep == "net") Y <- Y - CFC
    D <- if (ch$taxes == "split") Y - Tx else Y
    return(CE / D)
  }
  Y <- if (ch$income == "gdp") c$gdp else c$gdi
  CE <- c$comp; Tx <- c$tax - c$sub; PI <- c$prop; CFC <- c$cfc
  WS <- c$ws_nonag + c$ws_ag; SE <- c$se_nonag + c$se_ag
  if (ch$housing == "out") {
    Y <- Y - c$h_gva; CE <- CE - c$h_comp; Tx <- Tx - (c$h_tax - c$h_sub); PI <- PI - c$h_prop; CFC <- CFC - c$h_cfc
  }
  if (ch$govt == "out") {
    Y <- Y - c$g_gva; CE <- CE - c$g_comp; CFC <- CFC - (c$g_gva - c$g_comp); WS <- WS - c$ws_gov
  }
  if (ch$ipp == "expensed") Y <- Y - c$ipp_priv
  if (ch$dep == "net") Y <- Y - CFC
  D <- if (ch$taxes == "split") Y - Tx else Y
  switch(ch$props,
    share   = CE / (D - PI),
    wage    = CE * (1 + SE / WS) / D,
    capital = CE / D,
    half    = (CE + 0.5 * PI) / D,
    most    = (CE + 0.75 * PI) / D,
    labor   = (CE + PI) / D,
    stop("Unknown props choice: ", ch$props))
}

# Every allowed combination, as a list of choice lists (used for fixtures and for the range envelope).
all_choices <- function() {
  g <- expand.grid(props = c("share", "wage", "capital", "half", "most", "labor"), taxes = c("split", "capital"), housing = c("in", "out"),
                   govt = c("in", "out"), dep = c("gross", "net"), ipp = c("capitalized", "expensed"), income = c("gdp", "gdi"),
                   stringsAsFactors = FALSE)
  tot <- lapply(seq_len(nrow(g)), function(i) c(list(scope = "total"), as.list(g[i, ])))
  corp <- unlist(lapply(c("corporate", "nonfin"), function(s) lapply(c("gross", "net"), function(d) lapply(c("split", "capital"),
            function(t) utils::modifyList(DEFAULT_CHOICES, list(scope = s, dep = d, taxes = t))))), recursive = FALSE)
  corp <- unlist(corp, recursive = FALSE)
  Filter(function(ch) is.null(choice_blocked(ch)), c(tot, corp))
}
