#' Returns the requested Keyword Plan forecasts.
#'
#' @param keyword_plan_id Keyword plan id, you can get list of your keyword plans using \code{\link{gads_get_report}} with recource keyword_plan
#' @inheritParams gads_get_report
#'
#' @return list with keyword plan forecast metrics. Google Ads API v26 returns
#'   only \code{campaign_forecast}; \code{ad_group_forecast} and
#'   \code{keyword_forecast} are returned as empty tibbles because the API no
#'   longer provides ad group and keyword level forecasts.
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
#' # get keyword forecast data
#' forecast_plan_data <- gads_keyword_plan_forecast_metrics(
#'  keyword_plan_id = plan_data$keyword_plan_id[1]#'
#' )
#'
#' # forecast data
#' forecast <- forecast_plan_data$campaign_forecast
#'
#' }
gads_keyword_plan_forecast_metrics <- function(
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
  forecast_period <- gads_kp_forecast_period(plan)

  if (verbose) cli_alert_info('Send query')

  campaign_forecast <- gads_kp_request_forecast(
    plan              = plan,
    forecast_period   = forecast_period,
    customer_id       = customer_id,
    login_customer_id = login_customer_id,
    verbose           = verbose
  )

  # collect plan to one object
  res <- list(
    campaign_forecast = campaign_forecast,
    ad_group_forecast = tibble(),
    keyword_forecast  = tibble()
  )

  # success msg
  if (verbose) {
    cli_alert_warning('Google Ads API v26 returns only campaign level forecast metrics; ad group and keyword forecasts are no longer available.')
    cli_alert_success('Success!')
    cli_alert_info('For get data use res$campaign_forecast')
  }

  # return
  return(res)

}
