kp_campaign_rows <- function() {
  list(
    list(
      keywordPlan = list(
        id = "12345",
        name = "Test plan",
        forecastPeriod = list(dateInterval = "NEXT_MONTH")
      ),
      keywordPlanCampaign = list(
        cpcBidMicros = "5000000",
        keywordPlanNetwork = "GOOGLE_SEARCH",
        languageConstants = list("languageConstants/1000"),
        geoTargets = list(
          list(geoTargetConstant = "geoTargetConstants/2840"),
          list(geoTargetConstant = "geoTargetConstants/2256")
        )
      )
    )
  )
}

kp_keyword_rows <- function() {
  list(
    list(
      keywordPlanAdGroup = list(id = "111", name = "AG1", cpcBidMicros = "2000000"),
      keywordPlanAdGroupKeyword = list(
        id = "1", text = "running shoes", matchType = "EXACT",
        negative = FALSE, cpcBidMicros = "1000000"
      )
    ),
    list(
      keywordPlanAdGroup = list(id = "111", name = "AG1", cpcBidMicros = "2000000"),
      keywordPlanAdGroupKeyword = list(
        id = "2", text = "trail shoes", matchType = "PHRASE",
        negative = FALSE
      )
    ),
    list(
      keywordPlanAdGroup = list(id = "111", name = "AG1", cpcBidMicros = "2000000"),
      keywordPlanAdGroupKeyword = list(
        id = "3", text = "negative keyword", matchType = "BROAD",
        negative = TRUE
      )
    )
  )
}

test_that("gads_keyword_plan_historical_metrics uses KeywordPlanIdeaService", {
  captured <- new.env(parent = emptyenv())
  captured$historical <- NULL

  hist_response <- list(
    results = list(
      list(
        text = "running shoes",
        closeVariants = list("running shoes", "running shoe"),
        keywordMetrics = list(
          avgMonthlySearches = "1200",
          competition = "HIGH",
          competitionIndex = "75",
          lowTopOfPageBidMicros = "1500000",
          highTopOfPageBidMicros = "4000000",
          monthlySearchVolumes = list(
            list(year = "2026", month = "JANUARY", monthlySearches = "1000"),
            list(year = "2025", month = "DECEMBER", monthlySearches = "900")
          )
        )
      ),
      list(
        text = "trail shoes",
        keywordMetrics = list(
          avgMonthlySearches = "300",
          competition = "LOW",
          competitionIndex = "20",
          lowTopOfPageBidMicros = "500000",
          highTopOfPageBidMicros = "1500000"
        )
      )
    )
  )

  local_mocked_bindings(
    gads_make_request = function(body, api_method, ...) {
      if (grepl("googleAds:searchStream", api_method, fixed = TRUE)) {
        if (grepl("FROM keyword_plan_campaign", body, fixed = TRUE)) {
          return(list(list(results = kp_campaign_rows())))
        }
        if (grepl("FROM keyword_plan_ad_group_keyword", body, fixed = TRUE)) {
          return(list(list(results = kp_keyword_rows())))
        }
      }

      if (grepl("generateKeywordHistoricalMetrics", api_method, fixed = TRUE)) {
        captured$historical <- jsonlite::fromJSON(body, simplifyVector = FALSE)
        return(hist_response)
      }

      stop("Unexpected API method: ", api_method)
    }
  )

  res <- gads_keyword_plan_historical_metrics(
    keyword_plan_id = "12345",
    customer_id = "123-456-7890",
    login_customer_id = "999-888-7777",
    verbose = FALSE
  )

  expect_identical(
    as.character(unlist(captured$historical$keywords)),
    c("running shoes", "trail shoes")
  )
  expect_identical(captured$historical$language, "languageConstants/1000")
  expect_identical(
    as.character(unlist(captured$historical$geoTargetConstants)),
    c("geoTargetConstants/2840", "geoTargetConstants/2256")
  )
  expect_identical(captured$historical$keywordPlanNetwork, "GOOGLE_SEARCH")

  expect_identical(
    names(res$main_data),
    c(
      "search_query", "close_variants", "avg_monthly_searches",
      "competition", "competition_index", "low_top_of_page_bid",
      "high_top_of_page_bid"
    )
  )
  expect_identical(res$main_data$search_query, c("running shoes", "trail shoes"))
  expect_identical(res$main_data$close_variants, c("running shoes, running shoe", NA_character_))
  expect_identical(res$main_data$avg_monthly_searches, c(1200, 300))
  expect_identical(res$main_data$low_top_of_page_bid, c(1.5, 0.5))
  expect_identical(res$main_data$high_top_of_page_bid, c(4, 1.5))

  expect_identical(
    names(res$historical_data),
    c("search_query", "year", "month", "monthly_searches")
  )
  expect_identical(nrow(res$historical_data), 2L)
  expect_identical(res$historical_data$search_query, c("running shoes", "running shoes"))
  expect_identical(res$historical_data$year, c(2026L, 2025L))
  expect_identical(res$historical_data$monthly_searches, c(1000, 900))
})

test_that("gads_keyword_plan_historical_metrics returns empty tibbles when plan has no keywords", {
  local_mocked_bindings(
    gads_make_request = function(body, api_method, ...) {
      if (grepl("FROM keyword_plan_campaign", body, fixed = TRUE)) {
        return(list(list(results = kp_campaign_rows())))
      }
      if (grepl("FROM keyword_plan_ad_group_keyword", body, fixed = TRUE)) {
        return(list())
      }
      stop("Unexpected API method: ", api_method)
    }
  )

  res <- gads_keyword_plan_historical_metrics(
    keyword_plan_id = "12345",
    customer_id = "123-456-7890",
    verbose = FALSE
  )

  expect_s3_class(res$main_data, "tbl_df")
  expect_identical(nrow(res$main_data), 0L)
  expect_s3_class(res$historical_data, "tbl_df")
  expect_identical(nrow(res$historical_data), 0L)
})

test_that("gads_keyword_plan_forecast_metrics uses KeywordPlanIdeaService", {
  captured <- new.env(parent = emptyenv())
  captured$forecast <- NULL

  forecast_response <- list(
    campaignForecastMetrics = list(
      averageCpcMicros = "2500000",
      clicks = 12.5,
      costMicros = "42000000",
      conversions = 3.2,
      averageCpaMicros = "13500000"
    )
  )

  local_mocked_bindings(
    gads_make_request = function(body, api_method, ...) {
      if (grepl("googleAds:searchStream", api_method, fixed = TRUE)) {
        if (grepl("FROM keyword_plan_campaign", body, fixed = TRUE)) {
          return(list(list(results = kp_campaign_rows())))
        }
        if (grepl("FROM keyword_plan_ad_group_keyword", body, fixed = TRUE)) {
          return(list(list(results = kp_keyword_rows())))
        }
      }

      if (grepl("generateKeywordForecastMetrics", api_method, fixed = TRUE)) {
        captured$forecast <- jsonlite::fromJSON(body, simplifyVector = FALSE)
        return(forecast_response)
      }

      stop("Unexpected API method: ", api_method)
    }
  )

  res <- gads_keyword_plan_forecast_metrics(
    keyword_plan_id = "12345",
    customer_id = "123-456-7890",
    login_customer_id = "999-888-7777",
    verbose = FALSE
  )

  body <- captured$forecast
  expect_identical(
    body$campaign$biddingStrategy$manualCpcBiddingStrategy$maxCpcBidMicros,
    "5000000"
  )
  expect_identical(
    as.character(unlist(body$campaign$languageConstants)),
    "languageConstants/1000"
  )
  expect_identical(
    as.character(unlist(body$campaign$geoTargetConstants)),
    c("geoTargetConstants/2840", "geoTargetConstants/2256")
  )
  expect_identical(length(body$campaign$adGroups), 1L)
  expect_identical(length(body$campaign$adGroups[[1]]$keywords), 2L)
  expect_identical(body$campaign$adGroups[[1]]$keywords[[1]]$text, "running shoes")
  expect_identical(body$campaign$adGroups[[1]]$keywords[[1]]$matchType, "EXACT")
  expect_identical(body$campaign$adGroups[[1]]$keywords[[2]]$text, "trail shoes")
  expect_identical(body$campaign$adGroups[[1]]$keywords[[2]]$matchType, "PHRASE")
  expected_period <- gads_kp_forecast_period(list(forecast_period = list(dateInterval = "NEXT_MONTH")))
  expect_identical(body$forecastPeriod$startDate, expected_period$startDate)
  expect_identical(body$forecastPeriod$endDate, expected_period$endDate)

  expect_identical(
    names(res$campaign_forecast),
    c("average_cpc", "clicks", "cost", "conversions", "average_cpa")
  )
  expect_identical(nrow(res$campaign_forecast), 1L)
  expect_identical(res$campaign_forecast$average_cpc, 2.5)
  expect_identical(res$campaign_forecast$clicks, 12.5)
  expect_identical(res$campaign_forecast$cost, 42)
  expect_identical(res$campaign_forecast$conversions, 3.2)
  expect_identical(res$campaign_forecast$average_cpa, 13.5)
  expect_identical(nrow(res$ad_group_forecast), 0L)
  expect_identical(nrow(res$keyword_forecast), 0L)
})

test_that("gads_keyword_plan_forecast_timeseries requests weekly forecasts", {
  captured <- new.env(parent = emptyenv())
  captured$bodies <- list()

  local_mocked_bindings(
    gads_make_request = function(body, api_method, ...) {
      if (grepl("googleAds:searchStream", api_method, fixed = TRUE)) {
        if (grepl("FROM keyword_plan_campaign", body, fixed = TRUE)) {
          return(list(list(results = kp_campaign_rows())))
        }
        if (grepl("FROM keyword_plan_ad_group_keyword", body, fixed = TRUE)) {
          return(list(list(results = kp_keyword_rows())))
        }
      }

      if (grepl("generateKeywordForecastMetrics", api_method, fixed = TRUE)) {
        captured$bodies[[length(captured$bodies) + 1L]] <- jsonlite::fromJSON(body, simplifyVector = FALSE)
        return(list(
          campaignForecastMetrics = list(
            averageCpcMicros = "2500000",
            clicks = 10,
            costMicros = "42000000",
            conversions = 3,
            averageCpaMicros = "13500000"
          )
        ))
      }

      stop("Unexpected API method: ", api_method)
    },
    gads_kp_week_ranges = function(weeks = 52L, today = Sys.Date()) {
      list(
        list(startDate = "2027-01-03", endDate = "2027-01-09"),
        list(startDate = "2027-01-10", endDate = "2027-01-16")
      )
    }
  )

  res <- gads_keyword_plan_forecast_timeseries(
    keyword_plan_id = "12345",
    customer_id = "123-456-7890",
    login_customer_id = "999-888-7777",
    verbose = FALSE,
    weeks = 2
  )

  expect_identical(length(captured$bodies), 2L)
  expect_identical(
    captured$bodies[[1]]$forecastPeriod$startDate,
    "2027-01-03"
  )
  expect_identical(
    captured$bodies[[2]]$forecastPeriod$endDate,
    "2027-01-16"
  )
  expect_identical(
    names(res),
    c("start_date", "end_date", "average_cpc", "clicks", "cost", "conversions", "average_cpa")
  )
  expect_identical(nrow(res), 2L)
  expect_s3_class(res$start_date, "Date")
  expect_s3_class(res$end_date, "Date")
  expect_identical(res$start_date, as.Date(c("2027-01-03", "2027-01-10")))
  expect_identical(res$end_date, as.Date(c("2027-01-09", "2027-01-16")))
  expect_identical(res$cost, c(42, 42))
})

test_that("gads_kp_week_ranges respects the one year forecast limit", {
  ranges <- gads_kp_week_ranges(weeks = 100, today = as.Date("2026-01-07"))
  expect_true(length(ranges) > 0)
  expect_true(length(ranges) <= 52)
  expect_true(as.Date(ranges[[length(ranges)]]$endDate) <= as.Date("2026-01-07") + 365)
})
