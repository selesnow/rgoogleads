#' Returns a forecast in the form of a time series for the Keyword Plan over the next 52 weeks.
#'
#' Google Ads API v26 has no native keyword plan forecast time series method,
#' so the package requests a separate weekly forecast for each week using
#' \code{KeywordPlanIdeaService.GenerateKeywordForecastMetrics}. This may take
#' some time and consume API quota. Use \code{weeks} to limit the number of
#' forecast weeks.
#'
#' @param keyword_plan_id Keyword plan id, you can get list of your keyword plans using \code{\link{gads_get_report}} with recource keyword_plan
#' @param weeks Number of future weeks to forecast, from 1 to 52.
#' @inheritParams gads_get_report
#'
#' @return tibble with weekly keyword plan forecast metrics
#' @export
#' @seealso \href{https://developers.google.com/google-ads/api/docs/keyword-planning/overview?hl=en}{Keyword Planning API Documentation}
#'
#' @examples
#' \dontrun{
#' # set client id
#' gads_set_customer_id('xxx-xxx-xxxx')
#'
#' # set manager id
#' gads_set_login_customer_id('xxx-xxx-xxxx')
#'
#' # get list of plan
#' plan_data <- gads_get_report(
#'   resource = 'keyword_plan',
#'   fields = c('keyword_plan.id')
#' )
#'
#' # get keyword forecast time series
#' forecast_plan_data <- gads_keyword_plan_forecast_timeseries(
#'  keyword_plan_id = plan_data$keyword_plan_id[1]#'
#' )
#'
#' }
gads_keyword_plan_forecast_timeseries <- function(
  keyword_plan_id,
  customer_id       = getOption('gads.customer.id'),
  login_customer_id = getOption('gads.login.customer.id'),
  verbose           = TRUE,
  weeks             = 52L
) {

  # delete - in customer id
  customer_id <- str_replace_all(customer_id, '-', '')

  # to env
  gads_customer_id_to_env(customer_id)

  weeks <- as.integer(weeks[1])
  if (is.na(weeks) || weeks < 1L) {
    gads_abort("weeks must be a positive integer.")
  }

  # info
  if (verbose) cli_alert_info(c('Loading data: ', str_replace(customer_id, '(\\d{3})(\\d{3})(\\d{4})', '\\1-\\2-\\3')))
  if (verbose) cli_alert_info('Load keyword plan data')

  plan <- gads_kp_get_plan(keyword_plan_id, customer_id, login_customer_id, verbose)
  ranges <- gads_kp_week_ranges(weeks)

  if (length(ranges) == 0) {
    if (verbose) cli_alert_warning("No forecast weeks fit within the one year forecast limit.")
    return(tibble())
  }

  if (verbose) {
    if (length(ranges) < weeks) {
      cli_alert_warning(
        "Only {length(ranges)} of {weeks} weeks fit within the one year forecast limit; requesting {length(ranges)} weeks."
      )
    }
    cli_alert_info('Send queries for {length(ranges)} forecast weeks')
  }

  rows <- lapply(ranges, function(period) {
    forecast <- gads_kp_request_forecast(
      plan              = plan,
      forecast_period   = period,
      customer_id       = customer_id,
      login_customer_id = login_customer_id,
      verbose           = FALSE
    )

    if (nrow(forecast) == 0) return(NULL)

    forecast$startDate <- period$startDate
    forecast$endDate   <- period$endDate
    forecast
  })

  rows <- Filter(Negate(is.null), rows)
  if (length(rows) == 0) {
    if (verbose) cli_alert_warning('No forecast data was returned.')
    return(tibble())
  }

  res <- bind_rows(rows) %>%
    rename_with(getOption('gads.column.name.case.fun')) %>%
    relocate(matches('start\\_date'), matches('end\\_date'), .before = everything()) %>%
    gads_fix_date_fields(exclude_interval = TRUE, verbose = FALSE)

  # success msg
  if (verbose) cli_alert_success('Success! Loaded {nrow(res)} rows!')

  # return
  return(res)

}
