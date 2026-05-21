# Helper: write a small CSV to a temp file for a single test.
write_tx_csv <- function(lines) {
  tmp <- tempfile(fileext = ".csv")
  writeLines(lines, tmp)
  tmp
}

test_that("import_transactions reads the bundled sample file", {
  path <- system.file("extdata", "sample_transactions.csv", package = "mpt")
  expect_true(nzchar(path))

  tx <- import_transactions(path)

  expect_s3_class(tx, "tbl_df")
  expect_equal(nrow(tx), nrow(sample_transactions))
  expect_named(
    tx,
    c("ticker", "asset_class", "quantity", "buy_date",
      "buy_price", "sell_date", "sell_price")
  )
  expect_s3_class(tx$buy_date, "Date")
  expect_s3_class(tx$sell_date, "Date")
  expect_true(all(tx$quantity > 0))
  expect_true(all(tx$buy_price > 0))

  # A lot is open iff both sell fields are NA.
  open_lot <- is.na(tx$sell_date)
  expect_equal(open_lot, is.na(tx$sell_price))
  expect_equal(sum(open_lot), sum(is.na(sample_transactions$sell_date)))
})

test_that("a missing file is rejected", {
  expect_error(import_transactions("does-not-exist.csv"), "File not found")
})

test_that("missing required columns are reported", {
  tmp <- write_tx_csv(c("ticker,quantity", "AAA,10"))
  on.exit(unlink(tmp))
  expect_error(import_transactions(tmp), "Missing required column")
})

test_that("non-positive quantity is rejected", {
  tmp <- write_tx_csv(c(
    "ticker,quantity,buy_date,buy_price",
    "AAA,-5,2024-01-02,100"
  ))
  on.exit(unlink(tmp))
  expect_error(import_transactions(tmp), "quantity")
})

test_that("a half-specified lot (sell_date without sell_price) is rejected", {
  tmp <- write_tx_csv(c(
    "ticker,quantity,buy_date,buy_price,sell_date,sell_price",
    "AAA,10,2024-01-02,100,2024-06-01,"
  ))
  on.exit(unlink(tmp))
  expect_error(import_transactions(tmp), "BOTH sell_date and sell_price")
})

test_that("sell_date before buy_date is rejected", {
  tmp <- write_tx_csv(c(
    "ticker,quantity,buy_date,buy_price,sell_date,sell_price",
    "AAA,10,2024-06-01,100,2024-01-02,120"
  ))
  on.exit(unlink(tmp))
  expect_error(import_transactions(tmp), "on or after")
})

test_that("an invalid asset_class is rejected", {
  tmp <- write_tx_csv(c(
    "ticker,asset_class,quantity,buy_date,buy_price",
    "AAA,banana,10,2024-01-02,100"
  ))
  on.exit(unlink(tmp))
  expect_error(import_transactions(tmp), "asset_class")
})

test_that("a missing asset_class column warns and defaults to equity", {
  tmp <- write_tx_csv(c(
    "ticker,quantity,buy_date,buy_price",
    "AAA,10,2024-01-02,100"
  ))
  on.exit(unlink(tmp))
  expect_warning(tx <- import_transactions(tmp), "asset_class")
  expect_equal(unique(tx$asset_class), "equity")
})
