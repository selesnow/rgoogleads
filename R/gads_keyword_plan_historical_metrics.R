#' Returns the requested Keyword Plan historical metrics.
#'
#' @param keyword_plan_id Keyword plan id, you can get list of your keyword plans using \code{\link{gads_get_report}} with recource keyword_plan
#' @inheritParams gads_get_report
#'
#' @return tibble with keyword plan historical metrics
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
#' }
gads_keyword_plan_historical_metrics <- function(
  keyword_plan_id,
  customer_id       = getOption('gads.customer.id'),
  login_customer_id = getOption('gads.login.customer.id'),
  verbose           = TRUE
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
    return(list(main_data = tibble(), historical_data = tibble()))
  }

  if (verbose) cli_alert_info('Send query')

  chunks <- split(keywords, ceiling(seq_along(keywords) / 10000))

  responses <- lapply(chunks, function(chunk) {
    gads_kp_request_historical(
      keywords          = chunk,
      plan              = plan,
      customer_id       = customer_id,
      login_customer_id = login_customer_id,
      verbose           = verbose
    )
  })

  results <- unlist(
    lapply(responses, function(response) response$results %||% list()),
    recursive = FALSE
  )

  if (verbose) cli_alert_info('Parsing result')

  res <- gads_kp_parse_historical(list(results = results))

  # success msg
  if (verbose) cli_alert_success('Success! Loaded {nrow(res$main_data)} rows!')
  if (verbose) cli_alert_info('For get data use res$main_data and res$historical_data')

  # return
  return(res)

}
