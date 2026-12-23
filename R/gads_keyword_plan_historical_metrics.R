#' Returns the requested Keyword Plan historical metrics.
#'
#' @param keyword_plan_id Keyword plan id, you can get list of your keyword plans using \code{\link{gads_get_report}} with recource keyword_plan
#' @param aggregate_metric_types Optional character vector of aggregate metric types. Currently the API supports \code{"DEVICE"} to return aggregate searches by device.
#' @param year_month_range Optional range of months for historical metrics. Either a character vector of two \code{"YYYY-MM"} values (e.g. \code{c("2022-01", "2022-03")}) or a list with \code{start} and \code{end} elements containing \code{year} and \code{month}.
#' @param include_average_cpc Logical, whether to include average CPC in historical metrics. Defaults to \code{FALSE}.
#' @inheritParams gads_get_report
#'
#' @return list with \code{main_data}, \code{historical_data} and \code{aggregate_metric_results} tibbles
#' @export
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
#' # get keyword historical data
#' historical_plan_data <- gads_keyword_plan_historical_metrics(
#'  keyword_plan_id = plan_data$keyword_plan_id[1]#'
#' )
#'
#' # main plan data
#' data <- historical_plan_data$main_data
#' historical_data <- historical_plan_data$historical_data
#'
#' # request aggregate metrics and a custom month range
#' historical_plan_data <- gads_keyword_plan_historical_metrics(
#'   keyword_plan_id = plan_data$keyword_plan_id[1],
#'   aggregate_metric_types = "DEVICE",
#'   year_month_range = c("2022-01", "2022-03")
#' )
#' device_data <- historical_plan_data$aggregate_metric_results
#'
#' }
gads_keyword_plan_historical_metrics <- function(
  keyword_plan_id,
  customer_id           = getOption('gads.customer.id'),
  login_customer_id     = getOption('gads.login.customer.id'),
  verbose               = TRUE,
  aggregate_metric_types = NULL,
  year_month_range       = NULL,
  include_average_cpc    = FALSE
) {

  # delete - in customer id
  customer_id <- str_replace_all(customer_id, '-', '')

  # to env
  gads_customer_id_to_env(customer_id)

  # info
  if (verbose) cli_alert_info(c('Loading data: ', str_replace(customer_id, '(\\d{3})(\\d{3})(\\d{4})', '\\1-\\2-\\3')))
  if (verbose) cli_alert_info('Load keyword plan data')

  plan <- gads_kp_get_plan(keyword_plan_id, customer_id, login_customer_id, verbose)

  keywords <- gads_kp_keywords(plan)
  if (length(keywords) == 0) {
    if (verbose) cli_alert_warning("Keyword plan {keyword_plan_id} has no keywords.")
    return(list(
      main_data = tibble(),
      historical_data = tibble(),
      aggregate_metric_results = tibble()
    ))
  }

  if (verbose) cli_alert_info('Send query')

  chunks <- split(keywords, ceiling(seq_along(keywords) / 10000))

  responses <- lapply(chunks, function(chunk) {
    gads_kp_request_historical(
      keywords               = chunk,
      plan                   = plan,
      customer_id            = customer_id,
      login_customer_id      = login_customer_id,
      verbose                = verbose,
      aggregate_metric_types = aggregate_metric_types,
      year_month_range       = year_month_range,
      include_average_cpc    = include_average_cpc
    )
  })

  results <- unlist(
    lapply(responses, function(response) response$results %||% list()),
    recursive = FALSE
  )
  device_searches <- unlist(
    lapply(responses, function(response) {
      (response$aggregateMetricResults %||% list())$deviceSearches %||% list()
    }),
    recursive = FALSE
  )

  if (verbose) cli_alert_info('Parsing result')

  res <- gads_kp_parse_historical(list(
    results = results,
    aggregateMetricResults = list(deviceSearches = device_searches)
  ))

  # success msg
  if (verbose) cli_alert_success('Success! Loaded {nrow(res$main_data)} rows!')
  if (verbose) cli_alert_info('For get data use res$main_data and res$historical_data')

  # return
  return(res)

}
