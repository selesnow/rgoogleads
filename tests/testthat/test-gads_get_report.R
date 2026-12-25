test_that("gads_get_report aborts only when customer_id is NULL", {
  local_mocked_bindings(
    gads_get_fields_cached = function(...) list(selectableWith = "segments.date"),
    gads_make_request = function(...) list()
  )

  expect_error(
    gads_get_report(customer_id = NULL, login_customer_id = NULL, verbose = FALSE),
    "customer_id is require"
  )

  # a vector of ids can be empty
  expect_equal(
    nrow(gads_get_report(customer_id = character(0), login_customer_id = NULL)),
    0
  )
})
