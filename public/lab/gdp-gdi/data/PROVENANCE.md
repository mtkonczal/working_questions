The diagram uses BEA quarterly NIPA levels in millions of current dollars at seasonally adjusted annual rates. All streams share the November 21, 2026 vintage and cover 2000 Q1 through 2026 Q2. The statistical discrepancy is GDP less GDI. Subsidies are subtracted from production and import taxes. The diagram splits domestic current-production profits by financial and nonfinancial corporations. The distribution card allocates the same total to corporate income taxes, net dividends and retained earnings.

Each entry in accounts.json records its BEA table, line and series code. The builder checks the expenditure and income identities and the new profit, proprietors’ income and depreciation splits. BEA’s published farm and nonfarm figures differ from total proprietors’ income by $5 million in 2002 Q3 and Q4. The published values are retained.

Cards use the latest common period for their inputs. Dollar changes compare successive quarterly annual-rate levels. Income contributions divide each signed nominal component change by the prior quarter’s GDI. Real GDP contributions come directly from BEA. Quarterly industrial profits below the financial/nonfinancial split include IVA only. The regional benefit share is compensation less wages divided by compensation for the same U.S. industry and quarter. Annual benefits, rental income and corporate distribution details use calendar-year dollars. Source tables appear on the cards.

The archived quarterly flat file and registers are listed with SHA-256 hashes in collections/gdp/research/gdi/2026-11-21/sources.csv. Additional dated API responses are in collections/gdp/scratch/inventory-20261121/details. From the repository root, rebuild with:

```sh
Rscript content/lab/gdp-gdi/scripts/fetch_details.R collections/gdp/scratch/inventory-20261121/details
python3 content/lab/gdp-gdi/scripts/build_cards.py collections/gdp/scratch/inventory-20261121
```

The fetch script reuses the dated responses when present. For a later release, supply a fresh vintage folder, update the requested API years, and save the matching flat files under raw/. The offline build uses the account identifiers in accounts.json.
