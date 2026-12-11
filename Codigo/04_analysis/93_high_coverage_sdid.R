# Ejecutar desde la raíz. DiD sintético estatal para el retiro de FORTASEG.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("arrow", "data.table", "digest", "quadprog"))
source("Codigo/utils/guanajuato_sdid_estimator.R", encoding = "UTF-8")
source("Codigo/utils/state_sdid_design.R", encoding = "UTF-8")
setDTthreads(1L)
source("Codigo/utils/fortaseg_state_coverage.R", encoding = "UTF-8")

coverage_paths <- c(file.path(processed_dir, "crosswalks", "municipalities_2020_inegi.parquet"),
                    file.path(processed_dir, "fortaseg", "fortaseg_allocations_municipality_year.parquet"))
coverage <- sdid_state_coverage(coverage_paths[1L], coverage_paths[2L])
states <- coverage[selected == TRUE, .(cve_ent, state_name)]
stopifnot(nrow(states) > 0L, !anyDuplicated(states$cve_ent))
data <- sdid_state_inputs(states$cve_ent)
by_state <- lapply(seq_len(nrow(states)), function(i) {
  code <- states$cve_ent[i]
  name <- states$state_name[i]
  result <- sdid_state_run(data$sample[startsWith(cvegeo, code)], data$panel[startsWith(cvegeo, code)])
  lapply(result, function(d) {
    d[, `:=`(cve_ent = code, state_name = name)]
    setcolorder(d, c("cve_ent", "state_name"))
    d
  })
})
tables <- sdid_state_stack(by_state)
tables$coverage <- coverage
tables$inputs <- rbindlist(list(data$inputs,
  data.table(path = substring(coverage_paths, nchar(root)+2L),
    sha256 = vapply(coverage_paths, function(f) digest::digest(file = f, algo = "sha256"), character(1)))))
sdid_state_write(tables, file.path(root, "output", "high_coverage_sdid_2026_11_27"))
