# internal helpers for keyword plan functions

gads_kp_as_number <- function(x) {
  if (is.null(x) || length(x) == 0) return(NA_real_)
  suppressWarnings(as.numeric(x[[1]]))
}

gads_kp_normalize_plan_id <- function(keyword_plan_id) {
  if (length(keyword_plan_id) != 1L || is.na(keyword_plan_id)) {
    gads_abort("keyword_plan_id must be a single Google Ads keyword plan id.")
  }

  id <- trimws(as.character(keyword_plan_id))
  if (!grepl("^[0-9]+$", id)) {
    gads_abort("keyword_plan_id must contain digits only.")
  }

  id
}

gads_kp_search_rows <- function(gaql_query, customer_id, login_customer_id, verbose = FALSE) {
  body <- toJSON(list(query = gaql_query), auto_unbox = TRUE, pretty = TRUE)

  out <- gads_make_request(
    body              = body,
    api_method        = str_glue("customers/{customer_id}/googleAds:searchStream"),
    customer_id       = customer_id,
    login_customer_id = login_customer_id,
    verbose           = verbose
  )

  if (length(out) == 0) return(list())

  rows <- unlist(lapply(out, function(batch) batch$results %||% list()), recursive = FALSE)
  if (is.null(rows)) list() else rows
}

gads_kp_get_plan <- function(keyword_plan_id, customer_id, login_customer_id, verbose = FALSE) {
  keyword_plan_id <- gads_kp_normalize_plan_id(keyword_plan_id)

  customer_id <- str_replace_all(as.character(customer_id), "-", "")
  login_customer_id <- if (is.null(login_customer_id)) {
    customer_id
  } else {
    str_replace_all(as.character(login_customer_id), "-", "")
  }

  campaign_query <- str_glue("
SELECT
  keyword_plan.id,
  keyword_plan.name,
  keyword_plan.forecast_period,
  keyword_plan_campaign.cpc_bid_micros,
  keyword_plan_campaign.keyword_plan_network,
  keyword_plan_campaign.language_constants,
  keyword_plan_campaign.geo_targets
FROM keyword_plan_campaign
WHERE keyword_plan.id = {keyword_plan_id}
")

  campaign_rows <- gads_kp_search_rows(campaign_query, customer_id, login_customer_id, verbose)
  if (length(campaign_rows) == 0) {
    gads_abort("Keyword plan {keyword_plan_id} was not found in customer {customer_id}.")
  }

  row <- campaign_rows[[1]]
  plan_obj <- row$keywordPlan %||% list()
  campaign_obj <- row$keywordPlanCampaign %||% list()

  geo_targets <- vapply(
    campaign_obj$geoTargets %||% list(),
    function(x) as.character(x$geoTargetConstant %||% NA_character_),
    character(1)
  )
  geo_targets <- geo_targets[!is.na(geo_targets) & nzchar(geo_targets)]

  languages <- as.character(unlist(campaign_obj$languageConstants %||% list()))
  languages <- languages[!is.na(languages) & nzchar(languages)]

  plan <- list(
    id                     = as.character(plan_obj$id %||% keyword_plan_id),
    name                   = as.character(plan_obj$name %||% NA_character_),
    forecast_period        = plan_obj$forecastPeriod %||% NULL,
    keyword_plan_network   = if (is.null(campaign_obj$keywordPlanNetwork)) NULL else as.character(campaign_obj$keywordPlanNetwork),
    cpc_bid_micros         = gads_kp_as_number(campaign_obj$cpcBidMicros),
    language_constants     = languages,
    geo_target_constants   = unique(geo_targets)
  )

  keyword_query <- str_glue("
SELECT
  keyword_plan_ad_group.id,
  keyword_plan_ad_group.name,
  keyword_plan_ad_group.cpc_bid_micros,
  keyword_plan_ad_group_keyword.id,
  keyword_plan_ad_group_keyword.text,
  keyword_plan_ad_group_keyword.match_type,
  keyword_plan_ad_group_keyword.negative,
  keyword_plan_ad_group_keyword.cpc_bid_micros
FROM keyword_plan_ad_group_keyword
WHERE keyword_plan.id = {keyword_plan_id}
")

  keyword_rows <- gads_kp_search_rows(keyword_query, customer_id, login_customer_id, verbose)
  ad_groups <- list()

  for (kw_row in keyword_rows) {
    kw <- kw_row$keywordPlanAdGroupKeyword %||% list()
    if (isTRUE(kw$negative)) next

    text <- as.character(kw$text %||% NA_character_)
    if (is.na(text) || !nzchar(text)) next

    ag <- kw_row$keywordPlanAdGroup %||% list()
    ag_id <- as.character(ag$id %||% NA_character_)
    if (is.na(ag_id) || !nzchar(ag_id)) {
      ag_resource <- kw$keywordPlanAdGroup %||% ""
      ag_id <- str_extract(as.character(ag_resource), "[^/]+$")
    }
    if (is.na(ag_id) || !nzchar(ag_id)) ag_id <- "unknown"

    if (is.null(ad_groups[[ag_id]])) {
      ad_groups[[ag_id]] <- list(
        id             = ag_id,
        name           = as.character(ag$name %||% NA_character_),
        cpc_bid_micros = gads_kp_as_number(ag$cpcBidMicros),
        keywords       = list()
      )
    }

    ad_groups[[ag_id]]$keywords[[length(ad_groups[[ag_id]]$keywords) + 1L]] <- list(
      id             = as.character(kw$id %||% NA_character_),
      text           = text,
      match_type     = str_to_upper(as.character(kw$matchType %||% "BROAD")),
      cpc_bid_micros = gads_kp_as_number(kw$cpcBidMicros)
    )
  }

  plan$ad_groups <- unname(ad_groups)
  plan
}

gads_kp_keywords <- function(plan) {
  keywords <- unlist(
    lapply(plan$ad_groups, function(ag) {
      vapply(ag$keywords, function(k) k$text, character(1))
    }),
    use.names = FALSE
  )

  unique(keywords[!is.na(keywords) & nzchar(keywords)])
}

gads_kp_forecast_period <- function(plan) {
  fp <- plan$forecast_period
  if (is.null(fp)) return(NULL)

  if (!is.null(fp$dateRange)) {
    start_date <- as.character(fp$dateRange$startDate %||% NA_character_)
    end_date <- as.character(fp$dateRange$endDate %||% NA_character_)
    if (!is.na(start_date) && !is.na(end_date)) {
      return(list(startDate = start_date, endDate = end_date))
    }
  }

  interval <- as.character(fp$dateInterval %||% NA_character_)
  today <- Sys.Date()

  if (identical(interval, "NEXT_MONTH")) {
    month_start <- as.Date(format(today, "%Y-%m-01"))
    start <- seq(month_start, by = "month", length.out = 2)[2]
    end <- seq(start, by = "month", length.out = 2)[2] - 1
    return(list(startDate = format(start, "%Y-%m-%d"), endDate = format(end, "%Y-%m-%d")))
  }

  if (identical(interval, "NEXT_QUARTER")) {
    month <- as.integer(format(today, "%m"))
    year <- as.integer(format(today, "%Y"))
    next_quarter_month <- (floor((month - 1) / 3) + 1) * 3 + 1
    if (next_quarter_month > 12) {
      next_quarter_month <- next_quarter_month - 12
      year <- year + 1
    }
    start <- as.Date(sprintf("%04d-%02d-01", year, next_quarter_month))
    end <- seq(start, by = "month", length.out = 4)[4] - 1
    return(list(startDate = format(start, "%Y-%m-%d"), endDate = format(end, "%Y-%m-%d")))
  }

  if (identical(interval, "NEXT_WEEK") || is.na(interval)) {
    days_to_sunday <- (7 - as.integer(format(today, "%w"))) %% 7
    if (days_to_sunday == 0) days_to_sunday <- 7
    start <- today + days_to_sunday
    end <- start + 6
    return(list(startDate = format(start, "%Y-%m-%d"), endDate = format(end, "%Y-%m-%d")))
  }

  NULL
}

gads_kp_week_ranges <- function(weeks = 52L, today = Sys.Date()) {
  days_to_sunday <- (7 - as.integer(format(today, "%w"))) %% 7
  if (days_to_sunday == 0) days_to_sunday <- 7
  start <- today + days_to_sunday
  max_end <- today + 365

  ranges <- list()
  for (i in seq_len(weeks)) {
    week_start <- start + 7 * (i - 1)
    week_end <- week_start + 6
    if (week_end > max_end) break
    ranges[[length(ranges) + 1L]] <- list(
      startDate = format(week_start, "%Y-%m-%d"),
      endDate   = format(week_end, "%Y-%m-%d")
    )
  }

  ranges
}

gads_kp_build_forecast_body <- function(plan, forecast_period = NULL) {
  if (is.na(plan$cpc_bid_micros) || plan$cpc_bid_micros <= 0) {
    gads_abort("Keyword plan campaign has no valid cpc_bid_micros for forecasting.")
  }

  ad_groups <- lapply(plan$ad_groups, function(ag) {
    if (length(ag$keywords) == 0) return(NULL)
    list(
      keywords = I(lapply(ag$keywords, function(k) {
        list(
          text      = k$text,
          matchType = k$match_type
        )
      }))
    )
  })
  ad_groups <- Filter(Negate(is.null), ad_groups)

  if (length(ad_groups) == 0) {
    gads_abort("Keyword plan has no keywords to forecast.")
  }

  campaign <- list(
    biddingStrategy = list(
      manualCpcBiddingStrategy = list(
        maxCpcBidMicros = sprintf("%.0f", round(plan$cpc_bid_micros))
      )
    ),
    adGroups = I(ad_groups)
  )

  if (length(plan$language_constants) > 0) {
    campaign$languageConstants <- I(as.character(plan$language_constants))
  }
  if (length(plan$geo_target_constants) > 0) {
    campaign$geoTargetConstants <- I(as.character(plan$geo_target_constants))
  }

  body <- list(campaign = campaign)
  if (!is.null(forecast_period)) body$forecastPeriod <- forecast_period

  body
}

gads_kp_parse_forecast_metrics <- function(metrics) {
  if (is.null(metrics) || length(metrics) == 0) return(tibble())

  metrics <- lapply(metrics, function(x) if (is.null(x)) NA else x)
  res <- tibble::as_tibble(metrics) %>%
    mutate(across(everything(), function(x) suppressWarnings(as.numeric(x)))) %>%
    rename_with(getOption('gads.column.name.case.fun'))

  if (any(str_detect(str_to_lower(names(res)), 'micros|cpc'))) {
    res <- mutate(
      res,
      across(matches('micros|cpc', ignore.case = TRUE), function(x) round(as.numeric(x) / 1000000, 2))
    ) %>%
      rename_with(gads_fix_names_regexp, matches('micros', ignore.case = TRUE), regexp = "\\_micros|micros")
  }

  res
}

gads_kp_request_forecast <- function(plan, forecast_period, customer_id, login_customer_id, verbose = FALSE) {
  body <- gads_kp_build_forecast_body(plan, forecast_period)
  body_json <- toJSON(body, auto_unbox = TRUE, pretty = TRUE)

  data <- gads_make_request(
    body              = body_json,
    api_method        = str_glue("customers/{customer_id}:generateKeywordForecastMetrics"),
    customer_id       = customer_id,
    login_customer_id = login_customer_id,
    verbose           = verbose
  )

  gads_kp_parse_forecast_metrics(data$campaignForecastMetrics %||% list())
}

gads_kp_build_year_month <- function(x) {
  if (inherits(x, "Date") || inherits(x, "POSIXt")) {
    x <- format(as.Date(x), "%Y-%m")
  }

  if (is.character(x) && length(x) == 1L && !is.na(x) && grepl("^\\d{4}-\\d{2}$", x)) {
    year <- substr(x, 1L, 4L)
    month_num <- as.integer(substr(x, 6L, 7L))
    if (is.na(month_num) || month_num < 1L || month_num > 12L) {
      gads_abort("year_month_range month must be between 01 and 12.")
    }
    return(list(year = year, month = str_to_upper(month.name[month_num])))
  }

  if (is.list(x) && !is.null(x$year) && !is.null(x$month)) {
    year <- as.character(x$year)
    month <- str_to_upper(as.character(x$month))
    if (!grepl("^\\d{4}$", year) || !month %in% str_to_upper(month.name)) {
      gads_abort("year_month_range list must contain a four digit year and an English month name.")
    }
    return(list(year = year, month = month))
  }

  gads_abort("year_month_range must contain two values in 'YYYY-MM' format or a list with year and month.")
}

gads_kp_build_year_month_range <- function(year_month_range) {
  if (is.character(year_month_range) && length(year_month_range) == 2L) {
    start <- gads_kp_build_year_month(year_month_range[1])
    end <- gads_kp_build_year_month(year_month_range[2])
  } else if (is.list(year_month_range) && !is.null(year_month_range$start) && !is.null(year_month_range$end)) {
    start <- gads_kp_build_year_month(year_month_range$start)
    end <- gads_kp_build_year_month(year_month_range$end)
  } else {
    gads_abort("year_month_range must contain two values in 'YYYY-MM' format or a list with start and end.")
  }

  start_index <- as.integer(start$year) * 12L + match(start$month, str_to_upper(month.name))
  end_index <- as.integer(end$year) * 12L + match(end$month, str_to_upper(month.name))
  if (start_index > end_index) {
    gads_abort("year_month_range start must be earlier than or equal to end.")
  }

  list(start = start, end = end)
}

gads_kp_build_aggregate_metrics <- function(aggregate_metric_types) {
  if (!is.character(aggregate_metric_types) || length(aggregate_metric_types) == 0 || anyNA(aggregate_metric_types)) {
    gads_abort("aggregate_metric_types must be a non-empty character vector.")
  }

  types <- unique(str_to_upper(trimws(aggregate_metric_types)))
  types <- types[nzchar(types)]
  if (length(types) == 0) {
    gads_abort("aggregate_metric_types must be a non-empty character vector.")
  }
  if (!all(types %in% "DEVICE")) {
    gads_abort("Unsupported aggregate_metric_types: {setdiff(types, 'DEVICE')}. Supported value is 'DEVICE'.")
  }

  list(aggregateMetricTypes = I(types))
}

gads_kp_request_historical <- function(
  keywords,
  plan,
  customer_id,
  login_customer_id,
  verbose = FALSE,
  aggregate_metric_types = NULL,
  year_month_range = NULL,
  include_average_cpc = FALSE
) {
  if (length(plan$geo_target_constants) > 10) {
    gads_abort(
      "Keyword plan campaign has {length(plan$geo_target_constants)} geo targets, but generateKeywordHistoricalMetrics supports at most 10."
    )
  }
  if (!is.logical(include_average_cpc) || length(include_average_cpc) != 1L || is.na(include_average_cpc)) {
    gads_abort("include_average_cpc must be TRUE or FALSE.")
  }

  body <- list(keywords = I(as.character(keywords)))

  if (length(plan$language_constants) > 0) {
    body$language <- as.character(plan$language_constants[1])
  }
  if (length(plan$geo_target_constants) > 0) {
    body$geoTargetConstants <- I(as.character(plan$geo_target_constants))
  }
  if (!is.null(plan$keyword_plan_network)) {
    body$keywordPlanNetwork <- plan$keyword_plan_network
  }
  if (!is.null(aggregate_metric_types)) {
    body$aggregateMetrics <- gads_kp_build_aggregate_metrics(aggregate_metric_types)
  }

  historical_options <- list()
  if (!is.null(year_month_range)) {
    historical_options$yearMonthRange <- gads_kp_build_year_month_range(year_month_range)
  }
  if (isTRUE(include_average_cpc)) {
    historical_options$includeAverageCpc <- TRUE
  }
  if (length(historical_options) > 0) {
    body$historicalMetricsOptions <- historical_options
  }

  body_json <- toJSON(body, auto_unbox = TRUE, pretty = TRUE)

  gads_make_request(
    body              = body_json,
    api_method        = str_glue("customers/{customer_id}:generateKeywordHistoricalMetrics"),
    customer_id       = customer_id,
    login_customer_id = login_customer_id,
    verbose           = verbose
  )
}

gads_kp_parse_aggregate_metric_results <- function(data) {
  device_searches <- (data$aggregateMetricResults %||% list())$deviceSearches %||% list()
  if (length(device_searches) == 0) return(tibble())

  rows <- bind_rows(lapply(device_searches, function(item) {
    list(
      device      = as.character(item$device %||% NA_character_),
      searchCount = gads_kp_as_number(item$searchCount)
    )
  })) %>%
    group_by(device) %>%
    summarise(searchCount = sum(searchCount, na.rm = TRUE), .groups = "drop") %>%
    rename_with(getOption('gads.column.name.case.fun'))

  rows
}

gads_kp_parse_historical <- function(data) {
  aggregate_metric_results <- gads_kp_parse_aggregate_metric_results(data)

  results <- data$results %||% list()
  if (length(results) == 0) {
    return(list(
      main_data = tibble(),
      historical_data = tibble(),
      aggregate_metric_results = aggregate_metric_results
    ))
  }

  main_rows <- lapply(results, function(item) {
    km <- item$keywordMetrics %||% list()

    close_variants <- unlist(item$closeVariants %||% list(), use.names = FALSE)
    row <- list(
      searchQuery            = as.character(item$text %||% NA_character_),
      closeVariants          = if (length(close_variants) == 0) NA_character_ else paste(close_variants, collapse = ", "),
      avgMonthlySearches     = gads_kp_as_number(km$avgMonthlySearches),
      competition            = if (is.null(km$competition)) NA_character_ else as.character(km$competition),
      competitionIndex       = gads_kp_as_number(km$competitionIndex),
      lowTopOfPageBidMicros  = gads_kp_as_number(km$lowTopOfPageBidMicros),
      highTopOfPageBidMicros = gads_kp_as_number(km$highTopOfPageBidMicros)
    )
    if (!is.null(km$averageCpcMicros)) {
      row$averageCpcMicros <- gads_kp_as_number(km$averageCpcMicros)
    }
    row
  })

  main_data <- bind_rows(main_rows) %>%
    rename_with(getOption('gads.column.name.case.fun'))

  if (any(str_detect(str_to_lower(names(main_data)), 'micros'))) {
    main_data <- mutate(
      main_data,
      across(matches('micros', ignore.case = TRUE), function(x) round(as.numeric(x) / 1000000, 2))
    ) %>%
      rename_with(gads_fix_names_regexp, matches('micros', ignore.case = TRUE), regexp = "\\_micros|micros")
  }

  historical_rows <- list()
  for (item in results) {
    km <- item$keywordMetrics %||% list()
    for (volume in km$monthlySearchVolumes %||% list()) {
      historical_rows[[length(historical_rows) + 1L]] <- list(
        searchQuery     = as.character(item$text %||% NA_character_),
        year            = as.integer(gads_kp_as_number(volume$year)),
        month           = if (is.null(volume$month)) NA_character_ else as.character(volume$month),
        monthlySearches = gads_kp_as_number(volume$monthlySearches)
      )
    }
  }

  historical_data <- if (length(historical_rows) == 0) {
    tibble()
  } else {
    bind_rows(historical_rows) %>%
      rename_with(getOption('gads.column.name.case.fun'))
  }

  list(
    main_data = main_data,
    historical_data = historical_data,
    aggregate_metric_results = aggregate_metric_results
  )
}
