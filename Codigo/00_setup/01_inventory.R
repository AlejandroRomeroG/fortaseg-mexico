source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()
setup_processed_dirs()

files <- list.files(raw_dir, recursive = TRUE, full.names = TRUE, all.files = TRUE, no.. = TRUE)
files <- files[file.info(files)$isdir == FALSE]

inventory <- data.table::data.table(
  path = normalizePath(files, winslash = "/", mustWork = FALSE),
  relative_path = sub(paste0("^", normalizePath(raw_dir, winslash = "/", mustWork = TRUE), "/?"), "", normalizePath(files, winslash = "/", mustWork = FALSE)),
  source_dir = sub("/.*$", "", sub(paste0("^", normalizePath(raw_dir, winslash = "/", mustWork = TRUE), "/?"), "", normalizePath(files, winslash = "/", mustWork = FALSE))),
  extension = tolower(tools::file_ext(files)),
  size_bytes = file.info(files)$size,
  modified_time = as.character(file.info(files)$mtime),
  md5 = as.character(tools::md5sum(files))
)

inventory[, signature := vapply(path, file_signature, character(1))]
inventory[, suspect_extension := fifelse(
  extension %in% c("xlsx", "xls", "zip", "pdf") &
    !((extension == "xlsx" & signature == "zip_xlsx") |
        (extension == "xls" & signature == "xls_ole") |
        (extension == "zip" & signature == "zip_xlsx") |
        (extension == "pdf" & signature == "pdf")),
  TRUE,
  FALSE
)]

summary_by_source <- inventory[
  ,
  .(
    files = .N,
    size_mb = round(sum(size_bytes, na.rm = TRUE) / 1024^2, 2),
    extensions = paste(sort(unique(extension)), collapse = ", ")
  ),
  by = source_dir
][order(source_dir)]

write_tabular(inventory, "metadata/raw_file_inventory", csv = TRUE, parquet = TRUE)
write_tabular(summary_by_source, "metadata/raw_file_summary_by_source", csv = TRUE, parquet = TRUE)
write_tabular(inventory[suspect_extension == TRUE], "diagnostics/suspect_file_extensions", csv = TRUE, parquet = TRUE)

write_build_manifest()

