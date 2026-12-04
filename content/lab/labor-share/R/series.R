# Series map for the labor share Lab piece. Every input the page uses is listed here, once.
#
# BEA series come from the annual NIPA flat file (nipadataA.txt), current dollars, DefaultScale -6 (millions); the build converts to
# billions. Each is pinned by SeriesCode AND a table:line where it sits AND the label BEA carried on 2026-11-18. The build stops if
# the code is missing, no longer sits on that table line, or its label changed (BEA renumbers lines and relabels after revisions).
#
# The economics of each component (what it is for) is in data/PROVENANCE.md. Short version, after Karabarbounis (2024, JEP), sec. 2:
#   unambiguous labor:   compensation of employees
#   ambiguous:           taxes on production and imports less subsidies; proprietors' income
#   sectors removable:   housing (Table 7.4.5), general government (Table 1.3.5 value added; Table 1.13 compensation)
#   alternative scopes:  corporate business, nonfinancial corporate business (Table 1.14)

BEA_SERIES <- tibble::tribble(
  ~key,          ~code,     ~where,        ~label,
  # Total economy (domestic)
  "gdp",         "A191RC",  "T10105:1",    "Gross domestic product",
  "gdi",         "A261RC",  "T11000:1",    "Gross domestic income",
  "comp",        "A4002C",  "T11000:2",    "Compensation of employees, paid",
  "wages",       "A4102C",  "T11000:3",    "Wages and salaries",
  "tax",         "W056RC",  "T11000:7",    "Taxes on production and imports",
  "sub",         "A107RC",  "T11000:8",    "Government",                    # Table 1.10 line 8 is "Less: Subsidies"; the register's label is from Table 3.1
  "prop",        "A041RC",  "T11000:13",   "Proprietors' income with inventory valuation and capital consumption adjustments",
  "cfc",         "A262RC",  "T11000:21",   "Consumption of fixed capital",
  # Housing sector (Table 7.4.5)
  "h_gva",       "A2009C",  "T70405:7",    "Gross housing value added",
  "h_cfc",       "A1028C",  "T70405:12",   "Less: Consumption of fixed capital",
  "h_comp",      "B1033C",  "T70405:14",   "Compensation of employees",
  "h_tax",       "B1031C",  "T70405:15",   "Taxes on production and imports",
  "h_sub",       "W154RC",  "T70405:16",   "Less: Subsidies",
  "h_prop",      "B1034C",  "T70405:20",   "Proprietors' income with inventory valuation and capital consumption adjustments",
  "h_prof",      "B1036C",  "T70405:22",   "Corporate profits with inventory valuation and capital consumption adjustments",
  # General government: value added = compensation + CFC (NIPA impute no net return to government capital)
  "g_gva",       "A765RC",  "T10305:8",    "General government",
  "g_comp",      "A194RC",  "T11300:56",   "Compensation of general government employees",
  "g_wages",     "B202RC",  "T11200:4",    "Government",                    # Table 1.12 line 4 / Table 2.1 line 5: government wages and salaries
  # Corporate business (Table 1.14)
  "c_gva",       "A451RC",  "T11400:1",    "Gross value added of corporate business",
  "c_cfc",       "A438RC",  "T11400:2",    "Consumption of fixed capital",
  "c_comp",      "A442RC",  "T11400:4",    "Compensation of employees",
  "c_wages",     "A443RC",  "T11400:5",    "Wages and salaries",
  "c_tax",       "W321RC",  "T11400:7",    "Taxes on production and imports less subsidies",
  "c_prof_pre",  "A445RC",  "T11000:15",   "Corporate profits with inventory valuation and capital consumption adjustments, domestic industries",
  "c_prof_post", "W273RC",  "T11000:17",   "Profits after tax with inventory valuation and capital consumption adjustments",
  "nfc_gva",     "A455RC",  "T11400:17",   "Gross value added of nonfinancial corporate business",
  "nfc_cfc",     "B456RC",  "T11400:18",   "Nonfinancial",
  "nfc_comp",    "A460RC",  "T11400:20",   "Compensation of employees",
  "nfc_wages",   "B461RC",  "T11400:21",   "Wages and salaries",
  "nfc_tax",     "W325RC",  "T11400:23",   "Taxes on production and imports less subsidies",
  "nfc_prof_pre","A463RC",  "T11400:27",   "Corporate profits with IVA and CCAdj",
  "nfc_prof_post","W328RC", "T11400:29",   "Profits after tax with IVA and CCAdj",
  # Private intellectual property products investment (software, R&D, entertainment originals), capitalized since 1999/2013
  "ipp_priv",    "Y001RC",  "T10105:12",   "Intellectual property products"
)

# BLS series (API v2, annual averages). CPS counts are thousands of persons, not seasonally adjusted annual averages (M13).
# Used only for the "proprietors earn the employee wage" option, which needs a self-employed to wage-and-salary ratio. BEA's own
# persons tables (6.5A-C, 6.7A-D) were discontinued "due to budget constraints" (BEA API error 201, checked 2026-11-18).
# The PRS series are the official BLS labor share indexes (2017 = 100), annual period Q05; shown as a benchmark, never mixed in.
BLS_SERIES <- tibble::tribble(
  ~key,            ~id,            ~title,
  "se_nonag",      "LNU02032192",  "(Unadj) Employment Level - Nonagriculture, Self-employed Workers, Unincorporated",
  "se_ag",         "LNU02032185",  "(Unadj) Employment Level - Agriculture and Related Industries, Self-employed Workers, Unincorporated",
  "ws_nonag",      "LNU02032187",  "(Unadj) Employment Level - Nonagriculture, Wage and Salary Workers",
  "ws_ag",         "LNU02032184",  "(Unadj) Employment Level - Agriculture and Related Industries, Wage and Salary Workers",
  "ws_gov",        "LNU02032188",  "(Unadj) Employment Level - Nonagriculture, Government Wage and Salary Workers",
  "bls_nfb",       "PRS85006173",  "Labor share for the Nonfarm business sector, Index (2017=100)",
  "bls_bus",       "PRS84006173",  "Labor share for the Business sector, Index (2017=100)",
  "bls_nfc",       "PRS88003173",  "Labor share for the Nonfinancial corporate sector, Index (2017=100)"
)

BEA_BASE_URL <- "https://apps.bea.gov/national/Release/TXT/"
BEA_FILES <- c("SeriesRegister.txt", "TablesRegister.txt", "nipadataA.txt")
BLS_URL <- "https://api.bls.gov/publicAPI/v2/timeseries/data/"
FIRST_YEAR <- 1929L
