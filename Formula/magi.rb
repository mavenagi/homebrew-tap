require "formula"
require_relative "../magi_download_strategy.rb"

class Magi < Formula
  homepage "https://docs.mavenagi.com"
  url "https://github.com/mavenagi/highlander/releases/download/magi-v2.16.2/magi-2.16.2-macos.tar.gz", :using => MagiDownloadStrategy
  sha256 "8f7b1a1c01f68b287906c73fdd8f30dc6d343759673b50162febd461bce06b3b"
  
  def install
    bin.install "magi"
  end
  
  test do
      system "#{bin}/magi --help"
  end
end
