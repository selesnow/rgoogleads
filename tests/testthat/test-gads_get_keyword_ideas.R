keyword_ideas_response <- function() {
  list(
    results = list(
      list(
        text = "running shoes",
        closeVariants = list("running shoes", "running shoe"),
        keywordIdeaMetrics = list(
          avgMonthlySearches = "1200",
          competition = "HIGH",
          competitionIndex = "75",
          lowTopOfPageBidMicros = "1500000",
          highTopOfPageBidMicros = "4000000",
          averageCpcMicros = "850000",
          monthlySearchVolumes = list(
            list(year = "2026", month = "JANUARY", monthlySearches = "1000"),
            list(year = "2025", month = "DECEMBER", monthlySearches = "900")
          )
        ),
        keywordAnnotations = list(
          concepts = list(
            list(
              name = "Running",
              conceptGroup = list(name = "Sports", type = "OTHERS")
            )
          )
        )
      )
    ),
    totalSize = "1",
    nextPageToken = "next-token"
  )
}

test_that("gads_get_keyword_ideas sends request and parses response", {
  captured <- new.env(parent = emptyenv())
  captured$body <- NULL

  local_mocked_bindings(
    gads_make_request = function(body, api_method, ...) {
      captured$body <- jsonlite::fromJSON(body, simplifyVector = FALSE)
      expect_match(api_method, "customers/1234567890:generateKeywordIdeas$")
      keyword_ideas_response()
    }
  )

  res <- gads_get_keyword_ideas(
    keywords = c("running shoes", "trail shoes"),
    customer_id = "123-456-7890",
    login_customer_id = "999-888-7777",
    language = "1000",
    geo_target_constants = c("2840", "geoTargetConstants/2256"),
    keyword_plan_network = "GOOGLE_SEARCH",
    include_adult_keywords = TRUE,
    keyword_annotations = "KEYWORD_CONCEPT",
    page_size = 5,
    page_token = "token-1",
    verbose = FALSE
  )

  expect_identical(
    as.character(unlist(captured$body$keywordSeed$keywords)),
    c("running shoes", "trail shoes")
  )
  expect_identical(captured$body$language, "languageConstants/1000")
  expect_identical(
    as.character(unlist(captured$body$geoTargetConstants)),
    c("geoTargetConstants/2840", "geoTargetConstants/2256")
  )
  expect_identical(captured$body$keywordPlanNetwork, "GOOGLE_SEARCH")
  expect_true(captured$body$includeAdultKeywords)
  expect_identical(
    as.character(unlist(captured$body$keywordAnnotation)),
    "KEYWORD_CONCEPT"
  )
  expect_identical(captured$body$pageSize, 5L)
  expect_identical(captured$body$pageToken, "token-1")

  expect_setequal(
    names(res),
    c(
      "text", "close_variants", "avg_monthly_searches", "competition",
      "competition_index", "low_top_of_page_bid", "high_top_of_page_bid",
      "average_cpc", "concepts", "concept_groups", "monthly_search_volumes"
    )
  )
  expect_identical(res$text, "running shoes")
  expect_identical(res$close_variants, "running shoes, running shoe")
  expect_identical(res$avg_monthly_searches, 1200)
  expect_identical(res$competition, "HIGH")
  expect_identical(res$competition_index, 75)
  expect_identical(res$low_top_of_page_bid, 1.5)
  expect_identical(res$high_top_of_page_bid, 4)
  expect_identical(res$average_cpc, 0.85)
  expect_identical(res$concepts, "Running")
  expect_identical(res$concept_groups, "Sports")

  expect_identical(nrow(res$monthly_search_volumes[[1]]), 2L)
  expect_identical(
    names(res$monthly_search_volumes[[1]]),
    c("year", "month", "monthly_searches")
  )
  expect_identical(res$monthly_search_volumes[[1]]$monthly_searches, c(1000, 900))

  expect_identical(attr(res, "next_page_token"), "next-token")
  expect_identical(attr(res, "total_size"), 1)
})

test_that("gads_get_keyword_ideas supports url, keyword+url and site seeds", {
  captured <- new.env(parent = emptyenv())
  captured$bodies <- list()

  local_mocked_bindings(
    gads_make_request = function(body, api_method, ...) {
      captured$bodies[[length(captured$bodies) + 1L]] <- jsonlite::fromJSON(body, simplifyVector = FALSE)
      list(results = list())
    }
  )

  gads_get_keyword_ideas(
    keywords = "running shoes",
    url = "https://example.com/shoes",
    customer_id = "123-456-7890",
    verbose = FALSE
  )
  gads_get_keyword_ideas(
    url = "https://example.com/shoes",
    customer_id = "123-456-7890",
    verbose = FALSE
  )
  gads_get_keyword_ideas(
    site = "www.example.com",
    customer_id = "123-456-7890",
    verbose = FALSE
  )

  expect_identical(captured$bodies[[1]]$keywordAndUrlSeed$url, "https://example.com/shoes")
  expect_identical(
    as.character(unlist(captured$bodies[[1]]$keywordAndUrlSeed$keywords)),
    "running shoes"
  )
  expect_identical(captured$bodies[[2]]$urlSeed$url, "https://example.com/shoes")
  expect_identical(captured$bodies[[3]]$siteSeed$site, "www.example.com")
})

test_that("gads_get_keyword_ideas validates arguments", {
  plan <- function(...) {
    gads_get_keyword_ideas(..., customer_id = "123-456-7890", verbose = FALSE)
  }

  expect_error(plan(), "Provide at least one")
  expect_error(plan(keywords = "a", site = "www.example.com"), "cannot be combined")
  expect_error(plan(keywords = letters[1:21]), "at most 20")
  expect_error(plan(keywords = "a", geo_target_constants = as.character(1:11)), "at most 10")
  expect_error(plan(keywords = "a", language = "english"), "language must")
  expect_error(plan(keywords = "a", keyword_plan_network = "INVALID"), "keyword_plan_network")
  expect_error(plan(keywords = "a", keyword_annotations = "INVALID"), "Unsupported keyword_annotations")
  expect_error(plan(keywords = "a", page_size = 0), "page_size")
  expect_error(plan(keywords = "a", page_size = 10001), "page_size")
  expect_error(plan(keywords = "a", include_adult_keywords = NA), "TRUE or FALSE")
})

test_that("gads_get_keyword_ideas returns empty tibble for empty results", {
  local_mocked_bindings(
    gads_make_request = function(...) list(results = list(), totalSize = "0")
  )

  res <- gads_get_keyword_ideas(
    keywords = "running shoes",
    customer_id = "123-456-7890",
    verbose = FALSE
  )

  expect_s3_class(res, "tbl_df")
  expect_identical(nrow(res), 0L)
  expect_true(is.na(attr(res, "next_page_token")))
  expect_identical(attr(res, "total_size"), 0)
})
