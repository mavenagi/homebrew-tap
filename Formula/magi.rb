require "formula"
require_relative "../magi_download_strategy.rb"

class Magi < Formula
  homepage "https://docs.mavenagi.com"
  url "https://github.com/mavenagi/highlander/releases/download/magi-v2.16.0/magi-2.16.0-macos.tar.gz", :using => MagiDownloadStrategy
  sha256 "9ba9c32d0a3d7f4c738297697914c4c2e096e568b5f8a1690dedfa2f1473a2fe"
  
  def install
    bin.install "magi"
  end
  
  test do
      system "#{bin}/magi --help"
  end
end
