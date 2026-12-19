cask "rozkladka" do
  version "0.3.4"
  sha256 "ad6515f80ade2c5d6cac7e4aa07b8980b459e91e0d3dc88f9f2186998ea4f19f"

  url "https://github.com/StenleyDuFoster/Rozkladka/releases/download/v#{version}/Rozkladka-#{version}.zip"
  name "Rozkladka"
  desc "Fix text typed in the wrong keyboard layout with a shortcut"
  homepage "https://github.com/StenleyDuFoster/Rozkladka"

  depends_on macos: :ventura

  app "Rozkladka.app"
end
