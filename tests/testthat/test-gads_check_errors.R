test_that("gads_check_errors2 accepts the call argument from gargle", {
  fake_response <- structure(list(), class = "response")

  local_mocked_bindings(
    response_as_json = function(resp, call = rlang::caller_env()) {
      list(
        error = list(
          message = "Bad request",
          details = list(list(errors = list(list(message = "Invalid query"))))
        )
      )
    },
    gads_customer_id_from_env = function() "123-456-7890",
    gads_last_request_ids = function() "test-request-id"
  )

  msg <- gads_check_errors2(fake_response, call = rlang::caller_env())

  expect_identical(msg, "123-456-7890 Invalid query")
})
