# answer of the Google Ads API to an invalid request
failed_response <- function(...) {
  structure(
    list(
      status_code = 400L,
      headers     = httr::insensitive(list(`content-type` = "application/json", `request-id` = "failed-id")),
      content     = charToRaw('[{"error": {"code": 400, "message": "Request contains an invalid argument."}}]')
    ),
    class = "response"
  )
}

test_that("an API error is reported with the account and id of its request", {
  local_mocked_bindings(gads_token = function() NULL, request_retry = failed_response)
  rgoogleads$last_request_id <- "previous-id"
  gads_customer_id_to_env("111-111-1111")

  expect_error(
    gads_make_request(api_method = "customers/2222222222/googleAds:searchStream", verbose = FALSE),
    "222-222-2222 Request contains an invalid argument."
  )
  expect_identical(gads_last_request_ids(), "failed-id")

  # the next request can have no account
  expect_null(gads_customer_id_from_env())
})

test_that("gads_get_report names each account that failed", {
  withr::local_options(gads.multi.account.verbos = FALSE)
  local_mocked_bindings(
    gads_token = function() NULL,
    gads_get_fields_cached = function(...) list(selectableWith = "segments.date"),
    request_retry = failed_response
  )

  output <- cli::cli_fmt(
    gads_get_report(customer_id = c("111-111-1111", "222-222-2222"), login_customer_id = "333-333-3333")
  )

  expect_match(output, "111-111-1111 Request contains an invalid argument.", all = FALSE)
  expect_match(output, "222-222-2222 Request contains an invalid argument.", all = FALSE)
})

test_that("gads_get_fields stores the id of a failed request", {
  local_mocked_bindings(gads_token = function() NULL, request_retry = failed_response)
  local_mocked_bindings(token_tokeninfo = function(...) NULL, .package = "gargle")
  rgoogleads$last_request_id <- "previous-id"

  expect_error(gads_get_fields("campagin"), "Request contains an invalid argument.")
  expect_identical(gads_last_request_ids(), "failed-id")
})
