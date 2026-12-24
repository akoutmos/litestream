# The S3 integration tests need an S3 compatible server. CI starts one and points the
# tests at it with the LITESTREAM_TEST_S3_* environment variables (see test/litestream/s3_test.exs).
s3_configured? = System.get_env("LITESTREAM_TEST_S3_ENDPOINT", "") != ""

Litestream.TestHelpers.ensure_litestream_bin!()

# So that the output of Litestream is shown for tests that fail
:ok = Litestream.DefaultLogger.attach()

ExUnit.start(capture_log: true, exclude: if(s3_configured?, do: [], else: [:s3]))
