# Ejecutar desde la raíz. DiD sintético para el retiro de FORTASEG en Guanajuato.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("arrow", "data.table", "digest", "quadprog"))
source("Codigo/utils/guanajuato_sdid_estimator.R", encoding = "UTF-8")
source("Codigo/utils/state_sdid_design.R", encoding = "UTF-8")
setDTthreads(1L)

data <- sdid_state_inputs("11")
tables <- sdid_state_run(data$sample, data$panel)
# Mantener el contrato original del experimento uniestatal.
tables$sample[, reason := NULL]
tables$panel[, security_zero := NULL]
tables$fits[, status := NULL]
tables$inference[, inference_status := NULL]
tables$state_summary <- NULL
tables$inputs <- data$inputs
sdid_state_write(tables, file.path(root, "output", "guanajuato_sdid_2026_11_27"))
