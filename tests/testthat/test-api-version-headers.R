test_that("gads_request_headers sends developer token only when configured", {
  withr::local_options(gads.developer.token = NULL)

  expect_identical(gads_request_headers(), character())
  expect_identical(
    gads_request_headers("123-456-7890"),
    c(`login-customer-id` = "123-456-7890")
  )

  withr::local_options(gads.developer.token = "legacy-token")

  expect_identical(
    gads_request_headers("123-456-7890"),
    c(
      `developer-token` = "legacy-token",
      `login-customer-id` = "123-456-7890"
    )
  )
})
