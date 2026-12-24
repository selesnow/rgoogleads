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

test_that("gads_fix_date_fields preserves date-named character columns with mixed values", {
  data <- tibble::tibble(
    date = c("2025-09-09", "2025-09-10"),
    start_date_time = c("2025-09-01 00:00:00", NA_character_),
    conversion_date_type = c("CONVERSION_DATE", "CLICK"),
    mixed_date_label = c("2025-09-09", "not a date"),
    date_interval = c("2025-09-01/2025-09-09", "2025-09-10/2025-09-10"),
    conversions_by_conversion_date = c(15.2, 7.5)
  )

  res <- gads_fix_date_fields(data, exclude_interval = TRUE, verbose = FALSE)

  expect_s3_class(res$date, "Date")
  expect_identical(res$date, as.Date(c("2025-09-09", "2025-09-10")))
  expect_s3_class(res$start_date_time, "Date")
  expect_identical(res$start_date_time, as.Date(c("2025-09-01", NA_character_)))
  expect_identical(res$conversion_date_type, c("CONVERSION_DATE", "CLICK"))
  expect_identical(res$mixed_date_label, c("2025-09-09", "not a date"))
  expect_identical(res$date_interval, c("2025-09-01/2025-09-09", "2025-09-10/2025-09-10"))
  expect_identical(res$conversions_by_conversion_date, c(15.2, 7.5))
})

test_that("gads_get_report_helper returns empty tibble for empty searchStream batches", {
  mock_response <- list(
    list(
      fieldMask = "campaign.id",
      requestId = "test-request"
    )
  )

  local_mocked_bindings(
    gads_make_request = function(...) mock_response
  )

  res <- gads_get_report_helper(
    gaql_query = "SELECT campaign.id FROM campaign",
    customer_id = "123-456-7890",
    verbose = FALSE
  )

  expect_s3_class(res, "tbl_df")
  expect_identical(nrow(res), 0L)
})

test_that("gads_get_report_helper handles shopping segments missing in first row of a batch", {
  row_full <- list(
    customer = list(descriptiveName = "Test"),
    segments = list(productItemId = "123", productTypeL1 = "Shoes", productBrand = "Nike"),
    metrics = list(impressions = "10", clicks = "2", conversions = 1, conversionsValue = 5.5, costMicros = "1000")
  )
  row_no_segments <- list(
    customer = list(descriptiveName = "Test"),
    metrics = list(impressions = "0", clicks = "0", conversions = 0, conversionsValue = 0, costMicros = "0")
  )
  row_full2 <- list(
    customer = list(descriptiveName = "Test"),
    segments = list(productItemId = "456", productTypeL1 = "Hats", productBrand = "Adidas"),
    metrics = list(impressions = "20", clicks = "3", conversions = 2, conversionsValue = 10.5, costMicros = "2000")
  )

  mock_response <- list(
    list(results = list(row_full)),
    list(results = list(row_no_segments, row_full2))
  )

  local_mocked_bindings(
    gads_make_request = function(...) mock_response
  )

  res <- gads_get_report_helper(
    gaql_query = paste(
      "SELECT customer.descriptive_name, segments.product_item_id,",
      "segments.product_type_l1, segments.product_brand,",
      "metrics.impressions, metrics.clicks, metrics.conversions,",
      "metrics.conversions_value, metrics.cost_micros",
      "FROM shopping_performance_view"
    ),
    customer_id = "123-456-7890",
    verbose = FALSE
  )

  expect_setequal(
    names(res),
    c(
      "customer_descriptive_name", "product_item_id", "product_type_l_1", "product_brand",
      "impressions", "clicks", "conversions", "conversions_value", "cost"
    )
  )
  expect_identical(nrow(res), 3L)
  expect_identical(res$product_item_id, c("123", NA_character_, "456"))
  expect_identical(res$product_type_l_1, c("Shoes", NA_character_, "Hats"))
  expect_identical(res$product_brand, c("Nike", NA_character_, "Adidas"))
  expect_identical(res$impressions, c(10, 0, 20))
})

test_that("gads_get_report_helper keeps issue #25 conversion date metrics numeric", {
  mock_response <- list(
    list(
      results = list(
        list(
          customer = list(id = "1234567890", descriptiveName = "Test"),
          campaign = list(id = "111", name = "Campaign", advertisingChannelType = "SEARCH"),
          segments = list(date = "2023-01-01", conversionActionName = "Purchase"),
          metrics = list(
            allConversions = 10,
            allConversionsByConversionDate = 9.5,
            conversions = 8,
            conversionsByConversionDate = 7.5,
            viewThroughConversions = 1
          )
        )
      )
    )
  )

  local_mocked_bindings(
    gads_make_request = function(...) mock_response
  )

  res <- gads_get_report_helper(
    gaql_query = paste(
      "SELECT segments.date, customer.id, customer.descriptive_name, campaign.id,",
      "campaign.name, campaign.advertising_channel_type, segments.conversion_action_name,",
      "metrics.all_conversions, metrics.all_conversions_by_conversion_date,",
      "metrics.conversions, metrics.conversions_by_conversion_date,",
      "metrics.view_through_conversions FROM campaign"
    ),
    customer_id = "123-456-7890",
    verbose = FALSE
  )

  expect_s3_class(res$date, "Date")
  expect_identical(res$date, as.Date("2023-01-01"))
  expect_identical(res$conversion_action_name, "Purchase")

  expect_true(is.numeric(res$all_conversions))
  expect_true(is.numeric(res$all_conversions_by_conversion_date))
  expect_true(is.numeric(res$conversions))
  expect_true(is.numeric(res$conversions_by_conversion_date))
  expect_true(is.numeric(res$view_through_conversions))

  expect_identical(res$all_conversions, 10)
  expect_identical(res$all_conversions_by_conversion_date, 9.5)
  expect_identical(res$conversions, 8)
  expect_identical(res$conversions_by_conversion_date, 7.5)
})

test_that("gads_get_report_helper parses segments present only in later rows of a batch", {
  row_no_segments <- list(
    customer = list(descriptiveName = "Test"),
    metrics = list(impressions = "0", clicks = "0")
  )
  row_full <- list(
    customer = list(descriptiveName = "Test"),
    segments = list(productItemId = "456", productBrand = "Adidas"),
    metrics = list(impressions = "20", clicks = "3")
  )

  local_mocked_bindings(
    gads_make_request = function(...) list(list(results = list(row_no_segments, row_full)))
  )

  res <- gads_get_report_helper(
    gaql_query = "SELECT customer.descriptive_name, segments.product_item_id, segments.product_brand, metrics.impressions, metrics.clicks FROM shopping_performance_view",
    customer_id = "123-456-7890",
    verbose = FALSE
  )

  expect_identical(nrow(res), 2L)
  expect_identical(res$product_item_id, c(NA_character_, "456"))
  expect_identical(res$product_brand, c(NA_character_, "Adidas"))
  expect_identical(res$impressions, c(0, 20))
})

test_that("gads_get_report_helper keeps enum and string metrics", {
  rows <- list(
    list(metrics = list(
      clicks = "3",
      historicalCreativeQualityScore = "ABOVE_AVERAGE",
      interactionEventTypes = list("CLICK"),
      conversionLastConversionDate = "2026-12-01"
    )),
    list(metrics = list(
      clicks = "5",
      historicalCreativeQualityScore = "BELOW_AVERAGE",
      interactionEventTypes = list("ENGAGEMENT"),
      conversionLastConversionDate = "2026-12-02"
    ))
  )

  local_mocked_bindings(
    gads_make_request = function(...) list(list(results = rows))
  )

  res <- gads_get_report_helper(
    gaql_query = "SELECT metrics.historical_creative_quality_score FROM keyword_view",
    customer_id = "123-456-7890",
    verbose = FALSE
  )

  expect_identical(res$clicks, c(3, 5))
  expect_identical(
    res$historical_creative_quality_score,
    c("ABOVE_AVERAGE", "BELOW_AVERAGE")
  )
  expect_identical(res$interaction_event_types_1, c("CLICK", "ENGAGEMENT"))
  expect_identical(
    res$conversion_last_conversion_date,
    as.Date(c("2026-12-01", "2026-12-02"))
  )
})

test_that("gads_try_as_number converts special values of double metrics", {
  expect_identical(
    gads_try_as_number(c("3", "NaN", "-Infinity", NA)),
    c(3, NaN, -Inf, NA)
  )
})
