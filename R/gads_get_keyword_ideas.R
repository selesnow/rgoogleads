# helpers for GenerateKeywordIdeas

gads_kp_normalize_language <- function(language) {
  if (is.null(language) || length(language) == 0) return(NULL)
  if (length(language) != 1L || is.na(language)) {
    gads_abort("language must be a single language resource name or language constant id.")
  }

  x <- trimws(as.character(language))
  if (!nzchar(x)) return(NULL)
  if (grepl("^[0-9]+$", x)) x <- paste0("languageConstants/", x)
  if (!grepl("^languageConstants/[0-9]+$", x)) {
    gads_abort("language must be in 'languageConstants/{{id}}' format or a numeric language constant id.")
  }

  x
}

gads_kp_normalize_geo_targets <- function(geo_target_constants) {
  if (is.null(geo_target_constants) || length(geo_target_constants) == 0) return(character())

  if (!is.character(geo_target_constants) && !is.numeric(geo_target_constants)) {
    gads_abort("geo_target_constants must be a character or numeric vector.")
  }

  x <- trimws(as.character(geo_target_constants))
  if (anyNA(x) || any(!nzchar(x))) {
    gads_abort("geo_target_constants must not contain missing or empty values.")
  }

  numeric_ids <- grepl("^[0-9]+$", x)
  x[numeric_ids] <- paste0("geoTargetConstants/", x[numeric_ids])

  if (!all(grepl("^geoTargetConstants/[0-9]+$", x))) {
    gads_abort("geo_target_constants must be in 'geoTargetConstants/{{id}}' format or numeric geo target ids.")
  }

  x <- unique(x)
  if (length(x) > 10) {
    gads_abort("geo_target_constants supports at most 10 locations.")
  }

  x
}

gads_kp_normalize_annotations <- function(keyword_annotations) {
  if (is.null(keyword_annotations) || length(keyword_annotations) == 0) return(NULL)
  if (!is.character(keyword_annotations) || anyNA(keyword_annotations)) {
    gads_abort("keyword_annotations must be a character vector.")
  }

  x <- unique(str_to_upper(trimws(keyword_annotations)))
  x <- x[nzchar(x)]
  if (length(x) == 0) return(NULL)
  if (!all(x %in% "KEYWORD_CONCEPT")) {
    gads_abort("Unsupported keyword_annotations: {setdiff(x, 'KEYWORD_CONCEPT')}. Supported value is 'KEYWORD_CONCEPT'.")
  }

  x
}

gads_kp_normalize_string <- function(x, arg) {
  if (is.null(x)) return(NULL)
  if (length(x) != 1L || is.na(x)) gads_abort("{arg} must be a single non-empty string.")
  x <- trimws(as.character(x))
  if (!nzchar(x)) gads_abort("{arg} must be a single non-empty string.")
  x
}

gads_kp_parse_keyword_ideas <- function(data) {
  results <- data$results %||% list()

  if (length(results) == 0) {
    res <- tibble()
  } else {
    rows <- lapply(results, function(item) {
      km <- item$keywordIdeaMetrics %||% list()
      close_variants <- unlist(item$closeVariants %||% list(), use.names = FALSE)

      concepts <- (item$keywordAnnotations %||% list())$concepts %||% list()
      concept_names <- vapply(concepts, function(x) as.character(x$name %||% NA_character_), character(1))
      concept_names <- concept_names[!is.na(concept_names) & nzchar(concept_names)]
      concept_groups <- vapply(concepts, function(x) {
        as.character((x$conceptGroup %||% list())$name %||% NA_character_)
      }, character(1))
      concept_groups <- concept_groups[!is.na(concept_groups) & nzchar(concept_groups)]

      monthly_volumes <- km$monthlySearchVolumes %||% list()
      monthly_volumes <- if (length(monthly_volumes) == 0) {
        tibble()
      } else {
        bind_rows(lapply(monthly_volumes, function(volume) {
          list(
            year             = as.integer(gads_kp_as_number(volume$year)),
            month            = as.character(volume$month %||% NA_character_),
            monthlySearches  = gads_kp_as_number(volume$monthlySearches)
          )
        })) %>%
          rename_with(getOption('gads.column.name.case.fun'))
      }

      row <- list(
        text                  = as.character(item$text %||% NA_character_),
        closeVariants         = if (length(close_variants) == 0) NA_character_ else paste(close_variants, collapse = ", "),
        avgMonthlySearches    = gads_kp_as_number(km$avgMonthlySearches),
        competition           = if (is.null(km$competition)) NA_character_ else as.character(km$competition),
        competitionIndex      = gads_kp_as_number(km$competitionIndex),
        lowTopOfPageBidMicros = gads_kp_as_number(km$lowTopOfPageBidMicros),
        highTopOfPageBidMicros = gads_kp_as_number(km$highTopOfPageBidMicros),
        concepts              = if (length(concept_names) == 0) NA_character_ else paste(unique(concept_names), collapse = ", "),
        conceptGroups         = if (length(concept_groups) == 0) NA_character_ else paste(unique(concept_groups), collapse = ", "),
        monthlySearchVolumes  = list(monthly_volumes)
      )
      if (!is.null(km$averageCpcMicros)) {
        row$averageCpcMicros <- gads_kp_as_number(km$averageCpcMicros)
      }
      row
    })

    res <- bind_rows(rows) %>%
      rename_with(getOption('gads.column.name.case.fun'))

    if (any(str_detect(str_to_lower(names(res)), 'micros'))) {
      res <- mutate(
        res,
        across(matches('micros', ignore.case = TRUE), function(x) round(as.numeric(x) / 1000000, 2))
      ) %>%
        rename_with(gads_fix_names_regexp, matches('micros', ignore.case = TRUE), regexp = "\\_micros|micros")
    }
  }

  attr(res, "next_page_token") <- if (is.null(data$nextPageToken)) NA_character_ else as.character(data$nextPageToken)
  attr(res, "total_size") <- gads_kp_as_number(data$totalSize)

  res
}

#' Generate keyword ideas
#'
#' Uses the Google Ads API \code{KeywordPlanIdeaService.GenerateKeywordIdeas}
#' method to get keyword suggestions with historical metrics and optional
#' annotations.
#'
#' @param keywords Optional character vector of seed keywords (from 1 to 20).
#'   Can be combined with \code{url}.
#' @param url Optional URL seed. Can be combined with \code{keywords}.
#' @param site Optional site domain seed (for example \code{"www.example.com"}).
#'   Cannot be combined with \code{keywords} or \code{url}.
#' @inheritParams gads_get_report
#' @param language Optional language resource name (\code{"languageConstants/1000"})
#'   or numeric language constant id (\code{"1000"}).
#' @param geo_target_constants Optional character or numeric vector of geo target
#'   resource names (\code{"geoTargetConstants/2840"}) or numeric geo target ids
#'   (\code{"2840"}). Maximum 10 locations.
#' @param keyword_plan_network Optional network, either
#'   \code{"GOOGLE_SEARCH_AND_PARTNERS"} or \code{"GOOGLE_SEARCH"}.
#' @param include_adult_keywords Logical, whether to include adult keywords.
#' @param keyword_annotations Optional character vector of annotations to request.
#'   Currently the API supports \code{"KEYWORD_CONCEPT"}.
#' @param page_size Optional page size from 1 to 10000.
#' @param page_token Optional pagination token from \code{attr(result, "next_page_token")}.
#'
#' @return tibble with keyword ideas. Pagination details are stored in the
#'   \code{next_page_token} and \code{total_size} attributes.
#' @export
#'
#' @examples
#' \dontrun{
#' # set client id
#' gads_set_customer_id('xxx-xxx-xxxx')
#'
#' ideas <- gads_get_keyword_ideas(
#'   keywords = c("running shoes", "trail shoes"),
#'   language = "languageConstants/1000",
#'   geo_target_constants = c("geoTargetConstants/2840"),
#'   keyword_plan_network = "GOOGLE_SEARCH",
#'   keyword_annotations = "KEYWORD_CONCEPT"
#' )
#'
#' # next page
#' ideas <- gads_get_keyword_ideas(
#'   keywords = c("running shoes", "trail shoes"),
#'   page_token = attr(ideas, "next_page_token")
#' )
#' }
gads_get_keyword_ideas <- function(
  keywords              = NULL,
  url                   = NULL,
  site                  = NULL,
  customer_id           = getOption('gads.customer.id'),
  login_customer_id     = getOption('gads.login.customer.id'),
  language              = NULL,
  geo_target_constants  = NULL,
  keyword_plan_network  = NULL,
  include_adult_keywords = FALSE,
  keyword_annotations   = NULL,
  page_size             = NULL,
  page_token            = NULL,
  verbose               = TRUE
) {

  if (is.null(customer_id) || length(customer_id) != 1L || is.na(customer_id)) {
    gads_abort('customer_id is required, please set it and retry your request.')
  }

  customer_id <- str_replace_all(as.character(customer_id), '-', '')
  login_customer_id <- if (length(login_customer_id) == 0 || is.null(login_customer_id)) {
    NULL
  } else {
    str_replace_all(as.character(login_customer_id), '-', '')
  }

  keywords <- if (is.null(keywords)) character() else trimws(as.character(keywords))
  if (anyNA(keywords) || any(!nzchar(keywords))) {
    gads_abort("keywords must not contain missing or empty values.")
  }
  keywords <- unique(keywords)
  if (length(keywords) > 20) {
    gads_abort("keywords supports at most 20 seed keywords.")
  }

  url <- gads_kp_normalize_string(url, "url")
  site <- gads_kp_normalize_string(site, "site")

  if (length(keywords) == 0 && is.null(url) && is.null(site)) {
    gads_abort("Provide at least one of keywords, url, or site.")
  }
  if (!is.null(site) && (length(keywords) > 0 || !is.null(url))) {
    gads_abort("site cannot be combined with keywords or url.")
  }
  if (!is.logical(include_adult_keywords) || length(include_adult_keywords) != 1L || is.na(include_adult_keywords)) {
    gads_abort("include_adult_keywords must be TRUE or FALSE.")
  }

  language <- gads_kp_normalize_language(language)
  geo_target_constants <- gads_kp_normalize_geo_targets(geo_target_constants)
  keyword_annotations <- gads_kp_normalize_annotations(keyword_annotations)

  if (!is.null(keyword_plan_network)) {
    keyword_plan_network <- str_to_upper(trimws(as.character(keyword_plan_network)))
    if (length(keyword_plan_network) != 1L || is.na(keyword_plan_network) ||
        !keyword_plan_network %in% c("GOOGLE_SEARCH", "GOOGLE_SEARCH_AND_PARTNERS")) {
      gads_abort("keyword_plan_network must be 'GOOGLE_SEARCH' or 'GOOGLE_SEARCH_AND_PARTNERS'.")
    }
  }

  if (!is.null(page_size)) {
    if (length(page_size) != 1L || is.na(page_size)) gads_abort("page_size must be a single integer from 1 to 10000.")
    page_size <- suppressWarnings(as.integer(page_size))
    if (is.na(page_size) || page_size < 1L || page_size > 10000L) {
      gads_abort("page_size must be a single integer from 1 to 10000.")
    }
  }

  if (!is.null(page_token)) {
    page_token <- gads_kp_normalize_string(page_token, "page_token")
  }

  gads_customer_id_to_env(customer_id)

  if (verbose) cli_alert_info(c('Loading data: ', str_replace(customer_id, '(\\d{3})(\\d{3})(\\d{4})', '\\1-\\2-\\3')))
  if (verbose) cli_alert_info('Send query')

  body <- list()

  if (!is.null(site)) {
    body$siteSeed <- list(site = site)
  } else if (!is.null(url) && length(keywords) > 0) {
    body$keywordAndUrlSeed <- list(url = url, keywords = I(keywords))
  } else if (!is.null(url)) {
    body$urlSeed <- list(url = url)
  } else {
    body$keywordSeed <- list(keywords = I(keywords))
  }

  if (!is.null(language)) body$language <- language
  if (length(geo_target_constants) > 0) body$geoTargetConstants <- I(geo_target_constants)
  if (!is.null(keyword_plan_network)) body$keywordPlanNetwork <- keyword_plan_network
  if (isTRUE(include_adult_keywords)) body$includeAdultKeywords <- TRUE
  if (!is.null(keyword_annotations)) body$keywordAnnotation <- I(keyword_annotations)
  if (!is.null(page_size)) body$pageSize <- page_size
  if (!is.null(page_token)) body$pageToken <- page_token

  body_json <- toJSON(body, auto_unbox = TRUE, pretty = TRUE)

  data <- gads_make_request(
    body              = body_json,
    api_method        = str_glue("customers/{customer_id}:generateKeywordIdeas"),
    customer_id       = customer_id,
    login_customer_id = login_customer_id,
    verbose           = verbose
  )

  if (verbose) cli_alert_info('Parsing result')

  res <- gads_kp_parse_keyword_ideas(data)

  if (verbose) cli_alert_success('Success! Loaded {nrow(res)} rows!')

  return(res)
}
