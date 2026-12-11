source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()

read_pq <- function(relative_path) {
  path <- file.path(processed_dir, relative_path)
  if (!file.exists(path)) stop("Missing validation input: ", path, call. = FALSE)
  data.table::as.data.table(arrow::read_parquet(path))
}

checks <- data.table::data.table(
  check = character(),
  passed = logical(),
  detail = character()
)
record_check <- function(check, condition, detail) {
  checks <<- data.table::rbindlist(list(
    checks,
    data.table::data.table(
      check = check,
      passed = isTRUE(condition),
      detail = as.character(detail)
    )
  ))
}

formula <- read_pq("fortaseg/fortaseg_eligibility_formula_inventory.parquet")
roster_2019 <- read_pq("fortaseg/fortaseg_2019_special_criterion_roster.parquet")
panel <- read_pq("fortaseg/fortaseg_eligibility_reconstruction_municipality_year.parquet")
validation <- read_pq("fortaseg/fortaseg_eligibility_reconstruction_validation.parquet")
unresolved_2020 <- read_pq("fortaseg/fortaseg_2020_unresolved_special_beneficiaries.parquet")

weight_sums <- formula[
  year %in% 2016:2018 & !is.na(effective_weight_pct),
  .(weight_sum = sum(effective_weight_pct)),
  by = year
]
record_check(
  "formula_inventory_covers_all_active_years",
  identical(sort(unique(formula$year)), 2016:2020) &&
    all(weight_sums$weight_sum == 100),
  paste(weight_sums[, paste(year, weight_sum, sep = "=")], collapse = "; ")
)

special_counts <- roster_2019[, .N, by = criterion_code][order(criterion_code)]
record_check(
  "official_2019_special_rosters_are_complete_and_pass_thresholds",
  nrow(roster_2019) == 18L &&
    roster_2019[, anyDuplicated(cvegeo)] == 0L &&
    roster_2019[criterion_code == "MF", .N] == 2L &&
    roster_2019[criterion_code == "MPto", .N] == 3L &&
    roster_2019[criterion_code == "MET", .N] == 13L &&
    roster_2019[, all(criterion_rule_pass)] &&
    roster_2019[, all(population_rounding_match)] &&
    roster_2019[, all(observed_recipient == 1L)],
  paste(special_counts[, paste(criterion_code, N, sep = "=")], collapse = "; ")
)

panel_contract <- panel[, .(
  rows = .N,
  recipients = sum(observed_recipient),
  population_100k = sum(criterion_population_100k),
  reconstructed_full = if (all(is.na(reconstructed_full_selection))) {
    NA_integer_
  } else {
    sum(reconstructed_full_selection, na.rm = TRUE)
  }
), by = rule_year]
record_check(
  "municipality_year_panel_has_expected_grain_and_counts",
  panel[, anyDuplicated(paste(rule_year, cvegeo))] == 0L &&
    panel_contract[rule_year == 2019L,
                   rows == 2457L & recipients == 252L &
                     population_100k == 234L & reconstructed_full == 252L] &&
    panel_contract[rule_year == 2020L,
                   rows == 2457L & recipients == 286L &
                     population_100k == 238L & is.na(reconstructed_full)],
  paste(
    panel_contract[, paste(
      rule_year, rows, recipients, population_100k, reconstructed_full,
      sep = "/"
    )],
    collapse = "; "
  )
)

full_2019 <- validation[
  year == 2019L & spec_id == "full_union_official_component_rosters"
]
population_2020 <- validation[
  year == 2020L & spec_id == "population_only_lower_bound"
]
record_check(
  "reconstructed_2019_union_matches_all_observed_beneficiaries",
  nrow(full_2019) == 1L && full_2019$exact_match &&
    full_2019$predicted_beneficiaries == 252L &&
    full_2019$true_positive == 252L &&
    full_2019$false_positive == 0L && full_2019$false_negative == 0L &&
    full_2019$precision == 1 && full_2019$recall == 1,
  paste0(
    "TP=", full_2019$true_positive,
    "; FP=", full_2019$false_positive,
    "; FN=", full_2019$false_negative
  )
)
record_check(
  "reconstructed_2020_population_rule_is_a_perfect_sufficient_subset",
  nrow(population_2020) == 1L &&
    population_2020$predicted_beneficiaries == 238L &&
    population_2020$true_positive == 238L &&
    population_2020$false_positive == 0L &&
    population_2020$false_negative == 48L &&
    population_2020$precision == 1,
  paste0(
    "TP=", population_2020$true_positive,
    "; FP=", population_2020$false_positive,
    "; FN=", population_2020$false_negative,
    "; recall=", round(population_2020$recall, 4)
  )
)
record_check(
  "unresolved_2020_roster_is_exactly_the_below_100k_observed_group",
  nrow(unresolved_2020) == 48L &&
    unresolved_2020[, anyDuplicated(cvegeo)] == 0L &&
    unresolved_2020[, all(observed_recipient == 1L)] &&
    unresolved_2020[, all(population >= 50000 & population < 100000)] &&
    setequal(
      unresolved_2020$cvegeo,
      panel[
        rule_year == 2020L & observed_recipient == 1L &
          criterion_population_100k == 0L,
        cvegeo
      ]
    ),
  paste0(
    "rows=", nrow(unresolved_2020),
    "; min_pop=", round(min(unresolved_2020$population)),
    "; max_pop=", round(max(unresolved_2020$population))
  )
)

blocked <- validation[year %in% 2016:2018 | spec_id == "full_six_criterion_union"]
record_check(
  "unreconstructed_rules_are_explicitly_blocked_not_imputed",
  nrow(blocked) == 4L &&
    blocked[, all(status == "blocked")] &&
    blocked[, all(is.na(predicted_beneficiaries))] &&
    blocked[, all(!is.na(blocker) & nzchar(blocker))],
  paste(blocked[, paste(year, spec_id, status, sep = ":")], collapse = "; ")
)

for (i in seq_len(nrow(checks))) {
  cat(sprintf(
    "[%s] %s -- %s\n",
    if (checks$passed[i]) "PASS" else "FAIL",
    checks$check[i],
    checks$detail[i]
  ))
}
failures <- checks[passed == FALSE]
if (nrow(failures)) {
  stop(
    nrow(failures), " of ", nrow(checks), " eligibility checks failed: ",
    paste(failures$check, collapse = ", "),
    call. = FALSE
  )
}
cat("All ", nrow(checks), " FORTASEG eligibility checks passed.\n", sep = "")
