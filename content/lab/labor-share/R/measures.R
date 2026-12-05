# Reference implementation of every labor and corporate profit share the page can build. The engine in piece.js must agree with this
# to 1e-12 (tests/measures.test.cjs reads fixtures this file writes). Accounting definitions follow BEA NIPA Tables 1.1.5, 1.3.5, 1.10,
# 1.12, 1.13, 1.14, and 7.4.5; departures and literature notes are listed in data/PROVENANCE.md.
#
# Choices (neutral net-income defaults):
#   num     comp | wages | profits_pre | profits_post
#                                          total employee compensation, wages & salaries only, or domestic corporate profits (before/after tax)
#   scope   total | private | corporate | nonfin
#                                          whole domestic economy, private economy (ex general government), corporate, or nonfinancial corporate
#   props   share | wage | capital | half | most | labor
#                                          proprietors' income (labor numerators in total/private scope only): split like the rest of the
#                                          economy (dropped from denominator), headcount approximation to BLS wage imputation, or count
#                                          0%, 50%, 75% (Smith, Yagan, Zidar and Zwick 2019), or 100% as labor
#   housing in | out                       keep or remove the housing sector (owner- and tenant-occupied, BEA Table 7.4.5)
#   dep     net | gross                    net of consumption of fixed capital (default), or gross
#   ipp     capitalized | expensed         treat private software, R&D and entertainment originals as investment (BEA since 1999/2013) or
#                                          as intermediate expenses (pre-1999 rules; Koh, Santaeulalia-Llopis and Zheng 2020)
#   taxes   capital | split                keep taxes on production less subsidies in denominator (market prices / BEA value added),
#                                          or subtract them off the top (factor cost / proportional split)
#   income  gdp | gdi                      product-side or income-side total (total/private scope only; Quick Builder option)
#
#   corpadj none | scorp | equity | both
#                                          illustrative corporate-sector labor adjustments: Smith, Yagan, Zidar & Zwick (2022) S-corp
#                                          disguised wages ($99B in 2017, ramped 1986-2017) and/or Eisfeldt, Falato & Xiaolan (2022)
#                                          missing equity pay (20% of 1980-2019 decline, ramped 1980-2019)
#
# Corporate scopes ignore props, housing, ipp, and income. Profit numerators ignore corpadj.

DEFAULT_CHOICES <- list(
  num = "comp", scope = "nonfin", props = "share", corpadj = "none", housing = "in",
  dep = "net", ipp = "capitalized", taxes = "capital", income = "gdp"
)

# Combinations the page refuses, with the reason it shows. Returns NULL when allowed.
choice_blocked <- function(ch) {
  if (ch$scope %in% c("total", "private") && ch$dep == "net" && ch$ipp == "expensed")
    return("Net of depreciation with R&D expensed needs depreciation on intellectual property alone, which the NIPA flat files do not carry.")
  NULL
}

apply_corp_adj <- function(yr, base_r, eff_d, corp_r, corp_d, corpadj) {
  if (corpadj == "none") return(base_r)
  r <- base_r
  scale <- corp_d / eff_d
  if (corpadj %in% c("scorp", "both")) {
    d17 <- corp_d[yr == 2017]
    if (length(d17) == 1 && is.finite(d17) && d17 > 0) {
      s17 <- 99 / d17
      ramp <- pmin(1, pmax(0, (yr - 1986) / (2017 - 1986)))
      r <- r + s17 * ramp * scale
    }
  }
  if (corpadj %in% c("equity", "both")) {
    b80 <- corp_r[yr == 1980]; b19 <- corp_r[yr == 2019]
    if (length(b80) == 1 && length(b19) == 1 && is.finite(b80) && is.finite(b19)) {
      eq19 <- 0.20 * max(0, b80 - b19)
      ramp <- pmin(1, pmax(0, (yr - 1980) / (2019 - 1980)))
      r <- r + eq19 * ramp * scale
    }
  }
  r
}

labor_share <- function(c, ch = DEFAULT_CHOICES) {
  ch <- utils::modifyList(DEFAULT_CHOICES, ch)
  if (!is.null(choice_blocked(ch))) stop(choice_blocked(ch))

  if (ch$scope %in% c("corporate", "nonfin")) {
    p <- if (ch$scope == "corporate") "c_" else "nfc_"
    Y <- c[[paste0(p, "gva")]]
    Tx <- c[[paste0(p, "tax")]]
    CFC <- c[[paste0(p, "cfc")]]
    if (ch$dep == "net") Y <- Y - CFC
    D <- if (ch$taxes == "split") Y - Tx else Y
    N <- switch(ch$num,
      comp         = c[[paste0(p, "comp")]],
      wages        = c[[paste0(p, "wages")]],
      profits_pre  = c[[paste0(p, "prof_pre")]],
      profits_post = c[[paste0(p, "prof_post")]],
      stop("Unknown num choice: ", ch$num))
    r <- N / D
    if (ch$num %in% c("comp", "wages") && ch$corpadj != "none") {
      r <- apply_corp_adj(c$year, r, D, r, D, ch$corpadj)
    }
    return(r)
  }

  Y <- if (ch$income == "gdp") c$gdp else c$gdi
  Tx <- c$tax - c$sub
  PI <- c$prop
  CFC <- c$cfc

  if (ch$num %in% c("profits_pre", "profits_post")) {
    P <- if (ch$num == "profits_pre") c$c_prof_pre else c$c_prof_post
    if (ch$housing == "out") {
      Y <- Y - c$h_gva; Tx <- Tx - (c$h_tax - c$h_sub); CFC <- CFC - c$h_cfc; P <- P - c$h_prof
    }
    if (ch$scope == "private") {
      Y <- Y - c$g_gva; CFC <- CFC - (c$g_gva - c$g_comp)
    }
    if (ch$ipp == "expensed") Y <- Y - c$ipp_priv
    if (ch$dep == "net") Y <- Y - CFC
    D <- if (ch$taxes == "split") Y - Tx else Y
    return(P / D)
  }

  L <- if (ch$num == "comp") c$comp else c$wages
  WS <- c$ws_nonag + c$ws_ag
  SE <- c$se_nonag + c$se_ag
  if (ch$housing == "out") {
    Y <- Y - c$h_gva
    L <- L - if (ch$num == "comp") c$h_comp else c$h_comp * (c$wages / c$comp)
    Tx <- Tx - (c$h_tax - c$h_sub)
    PI <- PI - c$h_prop
    CFC <- CFC - c$h_cfc
  }
  if (ch$scope == "private") {
    Y <- Y - c$g_gva
    L <- L - if (ch$num == "comp") c$g_comp else c$g_wages
    CFC <- CFC - (c$g_gva - c$g_comp)
    WS <- WS - c$ws_gov
  }
  if (ch$ipp == "expensed") Y <- Y - c$ipp_priv
  if (ch$dep == "net") Y <- Y - CFC
  D <- if (ch$taxes == "split") Y - Tx else Y
  base_r <- switch(ch$props,
    share   = L / (D - PI),
    wage    = L * (1 + SE / WS) / D,
    capital = L / D,
    half    = (L + 0.5 * PI) / D,
    most    = (L + 0.75 * PI) / D,
    labor   = (L + PI) / D,
    stop("Unknown props choice: ", ch$props))

  if (ch$corpadj != "none") {
    c_y <- if (ch$dep == "net") c$c_gva - c$c_cfc else c$c_gva
    corp_d <- if (ch$taxes == "split") c_y - c$c_tax else c_y
    corp_n <- if (ch$num == "comp") c$c_comp else c$c_wages
    corp_r <- corp_n / corp_d
    return(apply_corp_adj(c$year, base_r, D, corp_r, corp_d, ch$corpadj))
  }
  base_r
}

# Every allowed combination, as a list of choice lists (used for fixtures).
all_choices <- function() {
  # Total & private, labor numerators (with corpadj)
  g_lab <- expand.grid(
    num = c("comp", "wages"),
    scope = c("total", "private"),
    props = c("share", "wage", "capital", "half", "most", "labor"),
    corpadj = c("none", "scorp", "equity", "both"),
    housing = c("in", "out"),
    dep = c("net", "gross"),
    ipp = c("capitalized", "expensed"),
    taxes = c("capital", "split"),
    income = c("gdp", "gdi"),
    stringsAsFactors = FALSE
  )
  lab_list <- lapply(seq_len(nrow(g_lab)), function(i) as.list(g_lab[i, ]))

  # Total & private, corporate profit numerators
  g_prof <- expand.grid(
    num = c("profits_pre", "profits_post"),
    scope = c("total", "private"),
    housing = c("in", "out"),
    dep = c("net", "gross"),
    ipp = c("capitalized", "expensed"),
    taxes = c("capital", "split"),
    income = c("gdp", "gdi"),
    stringsAsFactors = FALSE
  )
  prof_list <- lapply(seq_len(nrow(g_prof)), function(i) utils::modifyList(DEFAULT_CHOICES, as.list(g_prof[i, ])))

  # Corporate & nonfinancial corporate, labor numerators (with corpadj)
  g_corp_lab <- expand.grid(
    num = c("comp", "wages"),
    scope = c("corporate", "nonfin"),
    corpadj = c("none", "scorp", "equity", "both"),
    dep = c("net", "gross"),
    taxes = c("capital", "split"),
    stringsAsFactors = FALSE
  )
  corp_lab_list <- lapply(seq_len(nrow(g_corp_lab)), function(i) utils::modifyList(DEFAULT_CHOICES, as.list(g_corp_lab[i, ])))

  # Corporate & nonfinancial corporate, profit numerators
  g_corp_prof <- expand.grid(
    num = c("profits_pre", "profits_post"),
    scope = c("corporate", "nonfin"),
    dep = c("net", "gross"),
    taxes = c("capital", "split"),
    stringsAsFactors = FALSE
  )
  corp_prof_list <- lapply(seq_len(nrow(g_corp_prof)), function(i) utils::modifyList(DEFAULT_CHOICES, as.list(g_corp_prof[i, ])))

  Filter(function(ch) is.null(choice_blocked(ch)), c(lab_list, prof_list, corp_lab_list, corp_prof_list))
}
