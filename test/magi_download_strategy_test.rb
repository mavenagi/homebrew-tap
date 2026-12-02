# Run from the tap root with HOMEBREW_NO_INSTALL_FROM_API=1 brew ruby test/magi_download_strategy_test.rb

require "tmpdir"
require_relative "../magi_download_strategy"

module MagiDownloadTest
  URL = "https://github.com/mavenagi/highlander/releases/download/magi-v2.14.1/magi-fixture.tar.gz"
  SIGNED_URL = "https://release-assets.githubusercontent.com/private/fixture?signature=fixture"
  ARCHIVE = "\x1f\x8barchive fixture".b
  TOKEN = "fixture-token"

  def self.check(condition, message)
    raise message unless condition
  end

  class Strategy < MagiDownloadStrategy
    attr_reader :temporary_path, :curl_urls

    def initialize(directory)
      super(URL, "magi", "2.14.1")
      @temporary_path = Pathname(directory)/"asset.incomplete"
      @curl_urls = []
    end

    # Intercept the final curl command so assertions cover the inherited curl arguments.
    def system_command(executable, args:, input: nil, **)
      curl_urls << args.last
      MagiDownloadTest.check(args.last == SIGNED_URL, "Expected curl to request the signed URL")
      curl_options = (args + Array(input)).join("\n")
      MagiDownloadTest.check(!curl_options.match?(/Authorization:|#{TOKEN}/i), "Token reached curl")
      temporary_path.binwrite(ARCHIVE)
      _, status = Process.wait2(Process.spawn("/usr/bin/true"))
      SystemCommand::Result.new([executable.to_s, *args], [], status, secrets: [])
    end
  end

  def self.with_github_response(asset_response)
    original_start = Net::HTTP.method(:start)
    Net::HTTP.define_singleton_method(:start) do |host, port, use_ssl:, &block|
      MagiDownloadTest.check([host, port, use_ssl] == ["api.github.com", 443, true], "Unexpected API origin")
      http = Object.new
      http.define_singleton_method(:request) do |request, &read_response|
        MagiDownloadTest.check(request["Authorization"] == "token #{TOKEN}", "Missing GitHub authorization")

        if request.path.end_with?("/releases/tags/magi-v2.14.1")
          response = Net::HTTPOK.new("1.1", "200", "OK")
          response.define_singleton_method(:body) do
            { assets: [{ id: 42, name: File.basename(URL), size: ARCHIVE.bytesize, updated_at: "2026-01-01T00:00:00Z" }] }.to_json
          end
          response
        else
          MagiDownloadTest.check(request.path.end_with?("/releases/assets/42"), "Unexpected asset URL")
          MagiDownloadTest.check(request["Accept"] == "application/octet-stream", "Expected binary asset request")
          read_response.call(asset_response)
          asset_response
        end
      end
      block.call(http)
    end
    yield
  ensure
    Net::HTTP.define_singleton_method(:start, original_start)
  end

  def self.download(response)
    Dir.mktmpdir("magi-download-test") do |directory|
      with_github_response(response) do
        strategy = Strategy.new(directory)
        resolved_url, = strategy.send(:resolve_url_basename_time_file_size, URL)
        strategy.send(:_fetch, url: URL, resolved_url:, timeout: 5)
        check(strategy.temporary_path.binread == ARCHIVE, "Incorrect download bytes")
        strategy.curl_urls
      end
    end
  end

  def self.run
    ENV["HOMEBREW_GITHUB_ACCESS_TOKEN"] = TOKEN

    redirect = Net::HTTPFound.new("1.1", "302", "Found")
    redirect["Location"] = SIGNED_URL
    check(download(redirect) == [SIGNED_URL], "Expected one signed download")

    temporary_redirect = Net::HTTPTemporaryRedirect.new("1.1", "307", "Temporary Redirect")
    temporary_redirect["Location"] = SIGNED_URL
    check(download(temporary_redirect) == [SIGNED_URL], "Expected the 307 to download the signed URL")

    direct = Net::HTTPOK.new("1.1", "200", "OK")
    direct.define_singleton_method(:read_body) { |file| file << ARCHIVE }
    check(download(direct).empty?, "Expected direct API download to finish without curl")

    redirect["Location"] = "http://api.github.com:80/fixture"
    begin
      download(redirect)
      raise "Expected the insecure redirect to fail"
    rescue CurlDownloadStrategyError => e
      check(e.message.include?("invalid HTTPS redirect"), "Wrong redirect error")
    end

    puts "Magi download strategy regression checks passed"
  end
end

MagiDownloadTest.run
