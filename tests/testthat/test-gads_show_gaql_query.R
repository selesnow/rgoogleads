test_that("gads.show_gaql_query prints the composed query", {
  withr::local_options(gads.show_gaql_query = TRUE)
  local_mocked_bindings(
    gads_get_fields_cached = function(...) list(selectableWith = "segments.date"),
    gads_make_request = function(...) list()
  )

  expect_output(
    gads_get_report(fields = "campaign.id", customer_id = "1234567890", verbose = FALSE),
    "FROM campaign"
  )
})
