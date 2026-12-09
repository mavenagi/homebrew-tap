require "formula"
require_relative "../magi_download_strategy.rb"

class Magi < Formula
  homepage "https://docs.mavenagi.com"
  url "https://github.com/mavenagi/highlander/releases/download/magi-v2.15.0/magi-2.15.0-macos.tar.gz", :using => MagiDownloadStrategy
  sha256 "c29e1fca3a82a3dfa26bed5a9555e70227d5bd2bcc94d20ec5376316ca94ca38"
  
  def install
    bin.install "magi"
  end
  
  test do
      system "#{bin}/magi --help"
  end
end
