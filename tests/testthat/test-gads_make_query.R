test_that("gads_make_query keeps during when dates are NULL", {
  query <- gads_make_query(
    resource  = "campaign",
    fields    = "campaign.id",
    date_from = NULL,
    date_to   = NULL,
    during    = "YESTERDAY"
  )

  expect_match(query, "WHERE segments.date DURING YESTERDAY")
})
