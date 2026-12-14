test_that("the exported app doubles its input", {
  driver <- shinytest2::AppDriver$new(app, name = "app", load_timeout = 60000)
  withr::defer(driver$stop())
  driver$set_inputs(number = 21)
  driver$expect_values(output = "doubled", screenshot_args = FALSE)
})
