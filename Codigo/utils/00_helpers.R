options(stringsAsFactors = FALSE)

required_packages <- c(
  "data.table", "dplyr", "tidyr", "stringr", "stringi", "jsonlite",
  "xml2", "readxl", "arrow", "sf"
)

load_required_packages <- function(pkgs = required_packages) {
  missing <- pkgs[!vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)]
  if (length(missing) > 0) {
    stop(
      "Missing R packages: ", paste(missing, collapse = ", "),
      ". Install them before running this pipeline.",
      call. = FALSE
    )
  }
  invisible(lapply(pkgs, require, character.only = TRUE))
}

project_root <- function() {
  here <- normalizePath(getwd(), winslash = "/", mustWork = TRUE)
  candidates <- c(here, normalizePath(file.path(here, ".."), winslash = "/", mustWork = FALSE))
  hits <- candidates[file.exists(file.path(candidates, "Datos", "raw"))]
  if (!length(hits)) stop("Could not find project root with Datos/raw", call. = FALSE)
  hits[[1]]
}

root <- project_root()
raw_dir <- file.path(root, "Datos", "raw")
processed_dir <- file.path(root, "Datos", "processed")
intermediate_dir <- file.path(root, "Datos", "intermediate")
model_inputs_dir <- file.path(root, "Datos", "model_inputs")

ensure_dirs <- function(...) {
  dirs <- file.path(...)
  for (d in dirs) dir.create(d, recursive = TRUE, showWarnings = FALSE)
  invisible(dirs)
}

setup_processed_dirs <- function() {
  subdirs <- c(
    "metadata", "diagnostics", "crosswalks", "fortaseg", "conapo",
    "deflators", "sesnsp_crime", "inegi_mortality", "efipem",
    "ramo33_fortamun", "cngmd", "analysis", "models"
  )
  ensure_dirs(processed_dir)
  ensure_dirs(file.path(processed_dir, subdirs))
  ensure_dirs(intermediate_dir)
  ensure_dirs(model_inputs_dir)
}

clean_names <- function(x) {
  x <- as.character(x)
  x <- to_utf8(x)
  x <- stringi::stri_trans_general(x, "Latin-ASCII")
  x <- tolower(x)
  x <- gsub("[^a-z0-9]+", "_", x)
  x <- gsub("^_|_$", "", x)
  x[x == ""] <- "x"
  make.unique(x, sep = "_")
}

to_utf8 <- function(x) {
  x <- as.character(x)
  out <- iconv(x, from = "", to = "UTF-8", sub = NA)
  bad <- is.na(out) & !is.na(x)
  if (any(bad)) out[bad] <- iconv(x[bad], from = "latin1", to = "UTF-8", sub = " ")
  iconv(out, from = "UTF-8", to = "UTF-8", sub = " ")
}

clean_text <- function(x) {
  x <- to_utf8(x)
  x <- gsub("\u00a0", " ", x, fixed = TRUE)
  x <- gsub("[[:space:]]+", " ", x)
  trimws(x)
}

name_key <- function(x) {
  x <- clean_text(x)
  x <- stringi::stri_trans_general(x, "Latin-ASCII")
  x <- tolower(x)
  x <- gsub("\\b(de|del|de la|de las|de los|la|las|los|el)\\b", " ", x)
  x <- gsub("[^a-z0-9]+", " ", x)
  x <- clean_text(x)
  x
}

state_key_standard <- function(x) {
  k <- name_key(x)
  k[k == "distrito federal"] <- "ciudad mexico"
  k[k == "coahuila zaragoza"] <- "coahuila"
  k[k == "michoacan ocampo"] <- "michoacan"
  k[k == "veracruz ignacio llave"] <- "veracruz"
  k
}

std_cve_ent <- function(x) {
  y <- suppressWarnings(as.integer(x))
  out <- sprintf("%02d", y)
  out[is.na(y)] <- NA_character_
  out
}
std_cve_mun <- function(x) {
  y <- suppressWarnings(as.integer(x))
  out <- sprintf("%03d", y)
  out[is.na(y)] <- NA_character_
  out
}
std_cvegeo <- function(cve_ent, cve_mun) {
  ent <- std_cve_ent(cve_ent)
  mun <- std_cve_mun(cve_mun)
  out <- paste0(ent, mun)
  out[is.na(ent) | is.na(mun)] <- NA_character_
  out
}
std_cvegeo_from_any <- function(x) {
  y <- suppressWarnings(as.integer(gsub("[^0-9]", "", as.character(x))))
  out <- sprintf("%05d", y)
  out[is.na(y)] <- NA_character_
  out
}

parse_number <- function(x) {
  if (is.numeric(x) || is.integer(x)) return(as.numeric(x))
  x <- as.character(x)
  x <- gsub(",", "", x)
  x <- gsub("[^0-9.\\-]", "", x)
  suppressWarnings(as.numeric(x))
}

fill_down <- function(x) {
  if (!length(x)) return(x)
  out <- x
  last <- NA
  for (i in seq_along(out)) {
    if (is.na(out[i]) || identical(out[i], "")) {
      out[i] <- last
    } else {
      last <- out[i]
    }
  }
  out
}

write_tabular <- function(dt, relative_base, csv = TRUE, parquet = TRUE) {
  dt <- data.table::as.data.table(dt)
  base <- file.path(processed_dir, relative_base)
  dir.create(dirname(base), recursive = TRUE, showWarnings = FALSE)
  outputs <- character()
  if (parquet) {
    pq <- paste0(base, ".parquet")
    arrow::write_parquet(dt, pq)
    outputs <- c(outputs, pq)
  }
  if (csv) {
    csv_path <- paste0(base, ".csv")
    data.table::fwrite(dt, csv_path, bom = TRUE)
    outputs <- c(outputs, csv_path)
  }
  message("Wrote ", relative_base, " (", nrow(dt), " rows, ", ncol(dt), " cols)")
  invisible(outputs)
}

write_model_input <- function(dt, name, csv = TRUE, parquet = TRUE) {
  dt <- data.table::as.data.table(dt)
  base <- file.path(model_inputs_dir, name)
  dir.create(dirname(base), recursive = TRUE, showWarnings = FALSE)
  outputs <- character()
  if (parquet) {
    pq <- paste0(base, ".parquet")
    arrow::write_parquet(dt, pq)
    outputs <- c(outputs, pq)
  }
  if (csv) {
    csv_path <- paste0(base, ".csv")
    data.table::fwrite(dt, csv_path, bom = TRUE)
    outputs <- c(outputs, csv_path)
  }
  message("Wrote model input ", name, " (", nrow(dt), " rows, ", ncol(dt), " cols)")
  invisible(outputs)
}

read_model_input <- function(file) {
  path <- file.path(model_inputs_dir, file)
  if (!file.exists(path)) {
    stop("Missing model input: ", path, call. = FALSE)
  }
  ext <- tolower(tools::file_ext(path))
  if (ext == "parquet") {
    return(data.table::as.data.table(arrow::read_parquet(path)))
  }
  if (ext == "csv") {
    return(data.table::fread(path, encoding = "UTF-8", showProgress = FALSE))
  }
  stop("Unsupported model input extension: ", ext, call. = FALSE)
}

read_csv_auto <- function(path, nrows = Inf, select = NULL) {
  data.table::fread(
    path,
    nrows = nrows,
    select = select,
    na.strings = c("", "NA", "N/A"),
    showProgress = FALSE,
    encoding = "UTF-8"
  )
}

zip_members <- function(zip_path) {
  data.table::as.data.table(utils::unzip(zip_path, list = TRUE))
}

read_zip_member <- function(zip_path, member, nrows = Inf, select = NULL) {
  td <- tempfile("zip_extract_")
  dir.create(td)
  on.exit(unlink(td, recursive = TRUE), add = TRUE)
  utils::unzip(zip_path, files = member, exdir = td)
  read_csv_auto(file.path(td, member), nrows = nrows, select = select)
}

first_existing <- function(paths) {
  paths[file.exists(paths)][1]
}

file_signature <- function(path) {
  con <- file(path, "rb")
  on.exit(close(con), add = TRUE)
  raw <- readBin(con, "raw", n = 16)
  txt <- paste(rawToChar(raw, multiple = TRUE), collapse = "")
  if (startsWith(txt, "<!DOCTYPE") || startsWith(txt, "<html") || startsWith(txt, "<HTML")) return("html")
  if (length(raw) >= 4 && identical(raw[1:4], charToRaw("PK\003\004"))) return("zip_xlsx")
  if (length(raw) >= 8 && identical(raw[1:8], as.raw(c(0xd0,0xcf,0x11,0xe0,0xa1,0xb1,0x1a,0xe1)))) return("xls_ole")
  if (length(raw) >= 4 && identical(raw[1:4], charToRaw("%PDF"))) return("pdf")
  "other"
}

source_script <- function(file) {
  candidates <- c(
    file.path(root, file),
    file.path(root, "Codigo", file)
  )
  hit <- candidates[file.exists(candidates)][1]
  if (is.na(hit)) {
    matches <- list.files(
      file.path(root, "Codigo"),
      pattern = paste0("^", basename(file), "$"),
      recursive = TRUE,
      full.names = TRUE
    )
    hit <- matches[file.exists(matches)][1]
  }
  if (is.na(hit) || !file.exists(hit)) {
    stop("Could not find script: ", file, call. = FALSE)
  }
  source(hit, encoding = "UTF-8")
}

write_build_manifest <- function() {
  files <- list.files(processed_dir, recursive = TRUE, full.names = TRUE, all.files = FALSE)
  files <- files[file.info(files)$isdir == FALSE]
  manifest <- data.table::data.table(
    path = normalizePath(files, winslash = "/", mustWork = FALSE),
    relative_path = sub(paste0("^", normalizePath(processed_dir, winslash = "/", mustWork = TRUE), "/?"), "", normalizePath(files, winslash = "/", mustWork = FALSE)),
    extension = tools::file_ext(files),
    size_bytes = file.info(files)$size,
    modified_time = as.character(file.info(files)$mtime)
  )
  data.table::fwrite(manifest, file.path(processed_dir, "metadata", "build_manifest.csv"), bom = TRUE)
  invisible(manifest)
}
