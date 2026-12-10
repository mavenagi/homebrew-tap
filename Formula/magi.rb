require "formula"
require_relative "../magi_download_strategy.rb"

class Magi < Formula
  homepage "https://docs.mavenagi.com"
  url "https://github.com/mavenagi/highlander/releases/download/magi-v2.16.1/magi-2.16.1-macos.tar.gz", :using => MagiDownloadStrategy
  sha256 "e404676456af3e68b94f65c2dbc7c8d756d032d3aad2cae0ca6217aa4bf805e8"
  
  def install
    bin.install "magi"
  end
  
  test do
      system "#{bin}/magi --help"
  end
end
