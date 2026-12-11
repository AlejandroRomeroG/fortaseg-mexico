# Install the isolated R dependencies for the dated LoTTA pilot.
# JAGS 4.3.2 is built separately into the project-local runtime below.
options(repos = c(CRAN = "https://cloud.r-project.org"))
root <- normalizePath(getwd(), mustWork = TRUE)
stopifnot(dir.exists(file.path(root, "Datos", "model_inputs")))
pilot_lib <- file.path(root, "R_libs_lotta")
dir.create(pilot_lib, showWarnings = FALSE)
.libPaths(c(pilot_lib, file.path(root, "R_libs"), .libPaths()))

# Recover exactly the reviewed public implementation in a fresh checkout.
commit <- "1fc3a9204828502e0f6ceb3aa03d412d2b1bdbc3"
source_dir <- file.path(root, "tmp", "lotta_code_review_2026_10_05")
dir.create(source_dir, recursive = TRUE, showWarnings = FALSE)
source_archive <- file.path(source_dir, paste0("LoTTA_", commit, ".zip"))
source_url <- paste0("https://codeload.github.com/JuliaMKowalska/LoTTA/zip/", commit)
if (!file.exists(source_archive)) download.file(source_url, source_archive, mode = "wb")
archive_hash <- system2("shasum", c("-a", "256", shQuote(source_archive)), stdout = TRUE)
stopifnot(length(archive_hash) == 1L,
  sub(" .*$", "", archive_hash) == "1a7ac062fb780cf42caab5ba003706f5ed6494949ca8cd6259c07e34606d110d")
package_source <- file.path(source_dir, paste0("LoTTA-", commit))
if (!dir.exists(package_source)) unzip(source_archive, exdir = source_dir)
stopifnot(file.exists(file.path(package_source, "DESCRIPTION")))

runtime <- file.path(root, "tmp", "lotta_runtime_build_2026_10_05", "jags_runtime")
stopifnot(file.exists(file.path(runtime, "bin", "jags")))
# pkg-config escapes the decomposed accent in this checkout under the C locale
# used by package configure scripts. An ASCII alias supplies valid compiler
# flags without renaming the checkout or modifying the pinned JAGS sources.
alias_dir <- file.path(path.expand("~"), ".local", "share", "fortaseg-lotta")
dir.create(alias_dir, recursive = TRUE, showWarnings = FALSE)
alias <- file.path(alias_dir, "project")
if (!file.exists(alias)) stopifnot(file.symlink(root, alias))
stopifnot(identical(normalizePath(alias), root))
runtime_alias <- file.path(alias, "tmp", "lotta_runtime_build_2026_10_05", "jags_runtime")
pc_dir <- file.path(root, "tmp", "lotta_runtime_build_2026_10_05", "pkgconfig_ascii")
dir.create(pc_dir, showWarnings = FALSE)
pc <- readLines(file.path(runtime, "lib", "pkgconfig", "jags.pc"))
pc <- sub("^prefix=.*", paste0("prefix=", runtime_alias), pc)
writeLines(pc, file.path(pc_dir, "jags.pc"))

if (Sys.info()[["sysname"]] == "Darwin") {
  sdk <- system2("xcrun", "--show-sdk-path", stdout = TRUE)
  stopifnot(length(sdk) == 1L, file.exists(file.path(sdk, "usr", "include", "c++", "v1", "vector")))
  makevars <- file.path(root, "tmp", "lotta_runtime_build_2026_10_05", "Makevars")
  flags <- paste("-O2 -isystem", file.path(sdk, "usr/include/c++/v1"), "-isysroot", sdk)
  writeLines(paste(c("CXXFLAGS", "CXX11FLAGS", "CXX14FLAGS", "CXX17FLAGS"), "=", flags), makevars)
  Sys.setenv(R_MAKEVARS_USER = makevars)
}
Sys.setenv(
  PKG_CONFIG_PATH = paste(pc_dir,
                          Sys.getenv("PKG_CONFIG_PATH"), sep = ":"),
  JAGS_HOME = runtime_alias
)

binary_packages <- c("coda", "posterior", "ggpubr")
missing <- binary_packages[!vapply(binary_packages, requireNamespace,
                                   logical(1), quietly = TRUE)]
if (length(missing)) {
  install.packages(missing, lib = pilot_lib, type = "binary",
                   dependencies = c("Depends", "Imports", "LinkingTo"))
}

# Build the interfaces against the same pinned JAGS runtime, rather than
# mixing a JAGS 5 installation with the authors' JAGS 4 implementation.
for (pkg in c("rjags", "runjags")) {
  if (!file.exists(file.path(pilot_lib, pkg, "DESCRIPTION"))) {
    install.packages(pkg, lib = pilot_lib, type = "source",
                     dependencies = FALSE)
  }
  stopifnot(requireNamespace(pkg, quietly = TRUE),
    identical(normalizePath(find.package(pkg)), normalizePath(file.path(pilot_lib, pkg))))
}

if (!file.exists(file.path(pilot_lib, "LoTTA", "DESCRIPTION"))) {
  install.packages(package_source, repos = NULL, type = "source",
                   lib = pilot_lib)
}
required <- c(binary_packages, "rjags", "runjags", "LoTTA")
stopifnot(all(vapply(required, requireNamespace, logical(1), quietly = TRUE)))
stopifnot(identical(normalizePath(find.package("LoTTA")),
  normalizePath(file.path(pilot_lib, "LoTTA"))), as.character(rjags::jags.version()) == "4.3.2")
versions <- vapply(required, function(p) as.character(packageVersion(p)), character(1))
print(versions)
print(rjags::jags.version())
manifest <- list(
  installed_utc = format(Sys.time(), tz = "UTC", usetz = TRUE),
  R = R.version.string, platform = R.version$platform,
  library = pilot_lib, jags_runtime = runtime, runtime_ascii_alias = runtime_alias,
  jags_version = as.character(rjags::jags.version()),
  LoTTA_commit = "1fc3a9204828502e0f6ceb3aa03d412d2b1bdbc3",
  package_versions = as.list(versions),
  source_packages = c("rjags", "runjags", "LoTTA"),
  binary_packages = binary_packages
)
jsonlite::write_json(manifest,
  file.path(root, "Datos", "metadata", "lotta_runtime_2026_10_05.json"),
  pretty = TRUE, auto_unbox = TRUE)
