test_that("gads_get_geo_targets leaves the working directory untouched", {
  withr::local_dir(withr::local_tempdir())
  writeLines("my own file", "geotargets.csv")

  # zip archive with geotargets.csv: "Criteria ID,Name\n2004,Kabul\n"
  zip_file <- withr::local_tempfile(fileext = ".zip")
  writeBin(jsonlite::base64_dec(paste0(
    "UEsDBBQAAAAAAAAAIVydaglIHAAAABwAAAAOAAAAZ2VvdGFyZ2V0cy5jc3ZDcml0",
    "ZXJpYSBJRCxOYW1lCjIwMDQsS2FidWwKUEsBAhQAFAAAAAAAAAAhXJ1qCUgcAAAA",
    "HAAAAA4AAAAAAAAAAAAAAIABAAAAAGdlb3RhcmdldHMuY3N2UEsFBgAAAAABAAEA",
    "PAAAAEgAAAAAAA=="
  )), zip_file)
  zip_path <- normalizePath(zip_file, winslash = "/")

  res <- gads_get_geo_targets(
    file_link = paste0("file:///", sub("^/", "", zip_path))
  )

  expect_identical(res$criteria_id, 2004L)
  expect_identical(res$name, "Kabul")
  expect_identical(readLines("geotargets.csv"), "my own file")
})
