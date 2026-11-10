# Input presence checks against the reference month. Each required input must CONTAIN the reference month, not merely exist.
# Inputs: the SA index, the NSA index (12-month figures), the observation-month weight, and BLS's published effect columns.
check_inputs <- function(cpi, ref, weight_gaps = character()) {
  us <- cpi[cpi$area_code == "0000" & cpi$periodicity_code == "R" & cpi$period != "M13", ]
  ai <- function(seas, item = "SA0") us[us$item_code == item & us$seasonal == seas & us$date == ref, ]
  # All items has no published effect on itself; test the effect columns on core (SA0L1E), which does carry them.
  tibble::tibble(
    input = c("index_sa", "index_nsa", "weight_1m", "weight_12m", "effect_1m_sa", "effect_12m_nsa"),
    description = c("All items SA index", "All items NSA index", "Relative importance (1-month base)", "Relative importance (12-month base)",
                    "Published 1-month effect on all items (SA)", "Published 12-month effect on all items (NSA)"),
    # The 12-month relative-importance base is the aspect row dated ref-11. BLS has no weights for the shutdown months, so a
    # reference month whose base falls in a known weight gap is EXPECTED to lack weight_12m; that is reported, not "stale".
    required = c(TRUE, TRUE, TRUE, !(format(seq(ref, by = "-11 months", length.out = 2)[2]) %in% weight_gaps), TRUE, TRUE),
    present = c(nrow(ai("S")) == 1 && !is.na(ai("S")$value), nrow(ai("U")) == 1 && !is.na(ai("U")$value),
                nrow(ai("S")) == 1 && !is.na(ai("S")$weight), nrow(ai("U")) == 1 && !is.na(ai("U")$weight_12mo),
                nrow(ai("S", "SA0L1E")) == 1 && !is.na(ai("S", "SA0L1E")$effect_1m), nrow(ai("U", "SA0L1E")) == 1 && !is.na(ai("U", "SA0L1E")$effect_12m)))
}
