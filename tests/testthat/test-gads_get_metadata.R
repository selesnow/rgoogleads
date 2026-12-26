test_that("gads_get_metadata uses the first category by default", {
  query <- NULL
  local_mocked_bindings(
    gads_token = function() NULL,
    request_retry = function(req, ...) {
      query <<- jsonlite::fromJSON(req$body)$query
      list(headers = list())
    },
    response_process = function(...) {
      list(results = list(list(name = "campaign", category = "RESOURCE")))
    },
    headers = function(...) list()
  )

  res <- gads_get_metadata()

  expect_match(query, "WHERE category = 'RESOURCE'")
  expect_identical(res$name, "campaign")
})
