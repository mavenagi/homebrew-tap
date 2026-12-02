require "download_strategy"
require "net/http"
require "json"
require "time"
require "timeout"

class MagiDownloadStrategy < CurlDownloadStrategy
  def initialize(url, name, version, **meta)
    super
    parse_url_pattern
    set_github_token
  end

  def parse_url_pattern
    url_pattern = %r{https://github.com/([^/]+)/([^/]+)/releases/download/([^/]+)/(\S+)}
    unless @url =~ url_pattern
      raise CurlDownloadStrategyError, "Invalid url pattern for GitHub Release."
    end

    _, @owner, @repo, @tag, @filename = *@url.match(url_pattern)
  end

  private

  def resolve_url_basename_time_file_size(_url, timeout: nil)
    asset = release_asset(timeout:)
    download_url = "https://api.github.com/repos/#{@owner}/#{@repo}/releases/assets/#{asset.fetch("id")}"
    @asset_updated_at ||= Time.iso8601(asset.fetch("updated_at"))
    [download_url, @filename, @asset_updated_at, asset.fetch("size"), "application/octet-stream", true]
  end

  def _fetch(url:, resolved_url:, timeout:)
    deadline = Time.now + timeout if timeout
    redirect_url = nil
    github_request(URI(resolved_url).request_uri, accept: "application/octet-stream", timeout:) do |response|
      redirect_url = case response
      when Net::HTTPOK
        temporary_path.dirname.mkpath
        temporary_path.open("wb") { |file| response.read_body(file) }
        if temporary_path.size != @release_asset.fetch("size")
          raise CurlDownloadStrategyError, "#{url}\nGitHub returned an incomplete release asset"
        end
      when Net::HTTPRedirection
        asset_redirect_url(response["Location"]) ||
          raise(CurlDownloadStrategyError, "#{url}\nGitHub returned an invalid HTTPS redirect for the release asset")
      else
        raise CurlDownloadStrategyError, "#{url}\nGitHub API #{response.code} #{response.message} fetching the release asset"
      end
    end

    result = super(url:, resolved_url: redirect_url, timeout: Utils::Timer.remaining!(deadline)) if redirect_url
    File.utime(Time.now, @asset_updated_at, temporary_path)
    result
  end

  def asset_redirect_url(location)
    uri = URI(location.to_s)
    uri.to_s if uri.is_a?(URI::HTTPS) && uri.host && !uri.userinfo
  rescue URI::InvalidURIError
    nil
  end

  def set_github_token
    @github_token = ENV["HOMEBREW_GITHUB_ACCESS_TOKEN"]
    return if @github_token

    raise CurlDownloadStrategyError, "Environment variable HOMEBREW_GITHUB_ACCESS_TOKEN is required."
  end

  def release_asset(timeout:)
    @release_asset ||= fetch_release_metadata(timeout:)["assets"].find { |asset| asset["name"] == @filename }
    @release_asset || raise(CurlDownloadStrategyError, "#{@url}\nAsset file not found.")
  end

  def fetch_release_metadata(timeout:)
    path = "/repos/#{@owner}/#{@repo}/releases/tags/#{@tag}"
    res = github_request(path, accept: "application/vnd.github+json", timeout:)

    case res
    when Net::HTTPSuccess
      JSON.parse(res.body)
    when Net::HTTPNotFound
      raise CurlDownloadStrategyError, <<~EOS
        Release not found: #{@owner}/#{@repo}@#{@tag}
        Check that HOMEBREW_GITHUB_ACCESS_TOKEN has access to the repository and the release exists.
      EOS
    else
      raise CurlDownloadStrategyError, "GitHub API #{res.code} #{res.message} fetching https://api.github.com#{path}"
    end
  end

  # Net::HTTP does not follow redirects. Only this API connection gets the token.
  def github_request(path, accept:, timeout:, &block)
    headers = {
      "Authorization" => "token #{@github_token}",
      "Accept" => accept,
      "Accept-Encoding" => "identity"
    }
    request = Net::HTTP::Get.new(path, headers)
    Timeout.timeout(timeout) do
      Net::HTTP.start("api.github.com", 443, use_ssl: true) { |http| http.request(request, &block) }
    end
  end
end
