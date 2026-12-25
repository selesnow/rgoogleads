test_that("gads_get_account_hierarchy sends the given login_customer_id", {
  withr::local_options(gads.login.customer.id = NULL)
  sent <- NULL

  local_mocked_bindings(
    gads_make_request = function(..., login_customer_id = getOption("gads.login.customer.id")) {
      sent <<- login_customer_id
      list(list(results = list(list(
        customer = list(id = "2222222222"),
        customerClient = list(id = "3333333333")
      ))))
    }
  )

  gads_get_account_hierarchy("111-111-1111", login_customer_id = "222-222-2222")

  expect_identical(sent, "2222222222")
})
