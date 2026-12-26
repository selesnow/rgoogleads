# cache
gads_get_fields_cached <- memoise(gads_get_fields)

# make gaul query
gads_make_query <- function(
  resource              = 'campaign',
  fields                = c('campaign.id',
                            'campaign.name',
                            'customer.id',
                            'customer.descriptive_name',
                            'campaign.status',
                            'segments.date',
                            'metrics.all_conversions',
                            'metrics.clicks',
                            'metrics.cost_micros',
                            'metrics.ctr',
                            'metrics.impressions',
                            'metrics.interaction_rate',
                            'metrics.interactions',
                            'metrics.invalid_clicks'),
  where                 = NULL,
  order_by              = NULL,
  limit                 = NULL,
  parameters            = NULL,
  date_from             = Sys.Date() - 15,
  date_to               = Sys.Date() - 1,
  during                = c(NA, "TODAY", "YESTERDAY", "LAST_7_DAYS", "LAST_BUSINESS_WEEK", "THIS_MONTH", "LAST_MONTH", "LAST_14_DAYS", "LAST_30_DAYS", "THIS_WEEK_SUN_TODAY", "THIS_WEEK_MON_TODAY", "LAST_WEEK_SUN_SAT", "LAST_WEEK_MON_SUN")
) {

  # check args
  during <- match.arg(during, choices = c(NA, "TODAY", "YESTERDAY", "LAST_7_DAYS", "LAST_BUSINESS_WEEK", "THIS_MONTH", "LAST_MONTH", "LAST_14_DAYS", "LAST_30_DAYS", "THIS_WEEK_SUN_TODAY", "THIS_WEEK_MON_TODAY", "LAST_WEEK_SUN_SAT", "LAST_WEEK_MON_SUN"))

  # --------------
  # compose query
  # select block
  fields <- gsub("[\\s\\n\\t]", "",  fields, perl = TRUE) %>%
    tolower() %>%
    str_c('\t', .,collapse = ', \n')

  # check of set any period fields
  if ( any(is.null(date_from), is.null(date_to)) & is.null(where) ) {
    where_clause <- ""
  } else if ( !is.na(during) ) {
    where <- str_c(where, collapse = " \nAND ")

    if ( where == "" ) {
      where_clause <- str_glue("WHERE segments.date DURING {during}")
    } else {
      where <- str_c(where, collapse = " \nAND ")
      where_clause <- str_glue("WHERE segments.date DURING {during} \nAND {where}")
    }

  } else if ( any(is.null(date_from), is.null(date_to)) ) {
    where <- str_c(where, collapse = " \nAND ")
    where_clause <- str_glue("WHERE {where}")
  } else {
    where <- str_c(where, collapse = " \nAND ")
    sd <- format(as.Date(date_from), '%Y-%m-%d')
    fd <- format(as.Date(date_to), '%Y-%m-%d')
    where_clause <- ifelse( is.null(where), str_glue("WHERE segments.date BETWEEN '{sd}' AND '{fd}'"), str_glue("WHERE segments.date BETWEEN '{sd}' AND '{fd}' \nAND {where}") )
  }

  # fix last AND
  where_clause    <- gsub('(\nAND )$', '', where_clause)
  # params block
  params_clause   <- ifelse( is.null(parameters), '', str_glue('PARAMETERS {parameters}') )
  # order by block
  order_by_clause <- ifelse( is.null(order_by), '', str_glue('ORDER BY {str_c(order_by, collapse=", ")}'))
  # limit block
  limit_clause    <- ifelse( is.null(limit), '', str_glue('LIMIT {limit}') )

  # make query
  gaql_query <- str_glue(
       'SELECT',
       '{fields}',
       'FROM {resource}',
       '{where_clause}',
       '{order_by_clause}',
       '{limit_clause}',
       '{params_clause}',
       .sep = '\n'
       )

  return(gaql_query)

}


# build request headers for Google Ads API calls
gads_request_headers <- function(login_customer_id = NULL) {
  headers <- character()

  dev_token <- gads_developer_token()
  if (!is.null(dev_token) && length(dev_token) == 1L && !is.na(dev_token) && nzchar(dev_token)) {
    headers <- c(headers, `developer-token` = dev_token)
  }

  if (!is.null(login_customer_id) && length(login_customer_id) == 1L && !is.na(login_customer_id) && nzchar(login_customer_id)) {
    headers <- c(headers, `login-customer-id` = login_customer_id)
  }

  headers
}

# make request
gads_make_request <- function(
    http_method       = "POST",
    body              = NULL,
    api_version       = options("gads.api.version"),
    api_method        = "googleAds:searchStream",
    customer_id       = getOption('gads.customer.id'),
    login_customer_id = getOption('gads.login.customer.id'),
    verbose           = TRUE
  ) {

  # account for error messages, not every caller sets customer_id
  account <- str_extract(api_method, '(?<=^customers/)\\d+')
  if ( !is.na(account) ) gads_customer_id_to_env(account)
  on.exit(rgoogleads$customer_id <- NULL)

  # send query
  out <- request_build(
    method   = http_method,
    body     = body,
    path     = str_glue('{api_version}/{api_method}'),
    token    = gads_token(),
    base_url = getOption('gads.base.url')
  )

  # send request
  ans <- request_retry(
    out,
    encode = 'json',
    add_headers(.headers = gads_request_headers(login_customer_id))
  )

  # request id for error messages, response_process() aborts on an API error
  rgoogleads$last_request_id <- ans$headers$`request-id`

  # --------------
  # get answer
  if (verbose) cli_alert_info('Get answer query')
  out <- response_process(ans, error_message = gads_check_errors2)

  # requests_ids
  if ( !is.null(ans$headers$`request-id`) ) {

    rq_ids <- unique(ans$headers$`request-id`)
    rgoogleads$last_request_id <- rq_ids
    if (verbose) cli_alert_info(c("Your request ids: ", rq_ids))

  } else {

    rgoogleads$last_request_id <- unique(sapply(out, function(x) x$requestId))
    rq_ids <- str_c(rgoogleads$last_request_id, collapse = ', ')
    if (verbose) cli_alert_info(c("Your request ids: ", rq_ids))

  }

  return(out)

}

# safely parse character dates without corrupting non-date strings
gads_try_as_date <- function(x) {
  parsed <- suppressWarnings(tryCatch(as.Date(x), error = function(e) NULL))
  if (is.null(parsed)) return(x)

  # convert only if every non-missing value was parsed successfully
  if (all(is.na(parsed) == is.na(x))) return(parsed)

  return(x)
}

# convert to numeric without turning enum and string metrics into NA
gads_try_as_number <- function(x) {
  number <- suppressWarnings(as.numeric(x))

  # "NaN" is a valid value of a double metric
  if (any(is.na(number) & !is.nan(number) & !is.na(x))) return(x)

  return(number)
}

# convert character date columns (excluding interval columns) to Date
gads_fix_date_fields <- function(res, exclude_interval = TRUE, verbose = FALSE) {
  col_names <- str_to_lower(names(res))
  is_date_col <- str_detect(col_names, 'date')
  if (exclude_interval) {
    is_date_col <- is_date_col & !str_detect(col_names, 'interval')
  }
  is_char_col <- vapply(res, is.character, logical(1))
  target_cols <- names(res)[is_date_col & is_char_col]

  if (length(target_cols) > 0) {
    if (verbose) cli_alert_info('Fix date fields')
    res <- mutate(
      res,
      across(all_of(target_cols), gads_try_as_date)
    )
  }

  return(res)
}
