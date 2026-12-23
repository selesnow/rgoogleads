test_that("gads_get_report_helper keeps date-named metrics as numeric", {
  mock_response <- list(
    list(
      results = list(
        list(
          segments = list(
            date = "2025-09-09",
            dateInterval = "2025-09-01/2025-09-09"
          ),
          metrics = list(
            conversions = 24.79948,
            costMicros = "138670000",
            impressions = "4897",
            conversionsByConversionDate = 15.2,
            allConversionsByConversionDate = "18.5",
            conversionsValueByConversionDate = 123.45
          )
        )
      )
    )
  )

  local_mocked_bindings(
    gads_make_request = function(...) mock_response
  )

  res <- gads_get_report_helper(
    gaql_query = "SELECT segments.date, metrics.conversions_by_conversion_date FROM campaign",
    customer_id = "123-456-7890",
    verbose = FALSE
  )

  expect_s3_class(res$date, "Date")
  expect_identical(res$date, as.Date("2025-09-09"))
  expect_identical(res$date_interval, "2025-09-01/2025-09-09")

  expect_true(is.numeric(res$conversions))
  expect_true(is.numeric(res$cost))
  expect_true(is.numeric(res$impressions))
  expect_true(is.numeric(res$conversions_by_conversion_date))
  expect_identical(res$conversions_by_conversion_date, 15.2)
  expect_true(is.numeric(res$all_conversions_by_conversion_date))
  expect_identical(res$all_conversions_by_conversion_date, 18.5)
  expect_true(is.numeric(res$conversions_value_by_conversion_date))
  expect_identical(res$conversions_value_by_conversion_date, 123.45)
})

test_that("gads_get_report_helper preserves non-date strings without blocking valid date columns", {
  mock_response <- list(
    list(
      results = list(
        list(
          segments = list(
            date = "2025-09-09"
          ),
          campaign = list(
            startDateTime = "2025-09-01 00:00:00",
            conversionDateType = "CONVERSION_DATE"
          ),
          metrics = list(
            conversionsByConversionDate = 15.2
          )
        )
      )
    )
  )

  local_mocked_bindings(
    gads_make_request = function(...) mock_response
  )

  res <- gads_get_report_helper(
    gaql_query = "SELECT segments.date, campaign.start_date_time, metrics.conversions_by_conversion_date FROM campaign",
    customer_id = "123-456-7890",
    verbose = FALSE
  )

  expect_s3_class(res$date, "Date")
  expect_identical(res$date, as.Date("2025-09-09"))
  expect_s3_class(res$campaign_start_date_time, "Date")
  expect_identical(res$campaign_start_date_time, as.Date("2025-09-01"))
  expect_identical(res$campaign_conversion_date_type, "CONVERSION_DATE")
  expect_true(is.numeric(res$conversions_by_conversion_date))
  expect_identical(res$conversions_by_conversion_date, 15.2)
})

test_that("gads_get_campaigns and gads_get_ad_groups keep date-named metrics as numeric", {
  mock_campaign_response <- list(
    list(
      results = list(
        list(
          campaign = list(
            id = "101",
            startDateTime = "2025-09-01 00:00:00"
          ),
          metrics = list(
            conversionsByConversionDate = 15.2
          )
        )
      )
    )
  )

  mock_ad_group_response <- list(
    list(
      results = list(
        list(
          adGroup = list(
            id = "202"
          ),
          segments = list(
            date = "2025-09-09"
          ),
          metrics = list(
            conversionsByConversionDate = 7.5
          )
        )
      )
    )
  )

  local_mocked_bindings(
    gads_get_fields_cached = function(...) list(selectableWith = "segments.date"),
    gads_make_request = function(...) mock_campaign_response
  )

  camps <- gads_get_campaigns(
    fields = c("campaign.id", "campaign.start_date_time", "metrics.conversions_by_conversion_date"),
    customer_id = "123-456-7890",
    login_customer_id = "123-456-7890",
    verbose = FALSE
  )

  expect_s3_class(camps$start_date_time, "Date")
  expect_true(is.numeric(camps$conversions_by_conversion_date))
  expect_identical(camps$conversions_by_conversion_date, 15.2)

  local_mocked_bindings(
    gads_get_fields_cached = function(...) list(selectableWith = "segments.date"),
    gads_make_request = function(...) mock_ad_group_response
  )

  ad_groups <- gads_get_ad_groups(
    fields = c("ad_group.id", "segments.date", "metrics.conversions_by_conversion_date"),
    customer_id = "123-456-7890",
    login_customer_id = "123-456-7890",
    verbose = FALSE
  )

  expect_s3_class(ad_groups$date, "Date")
  expect_true(is.numeric(ad_groups$conversions_by_conversion_date))
  expect_identical(ad_groups$conversions_by_conversion_date, 7.5)
})
