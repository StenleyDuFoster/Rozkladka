cask "rozkladka" do
  version "0.3.1"
  sha256 "93b108794ba48bc8f097ecc2eaabef5234a7ff28bf469df0cec9c3c7147a55e0"

  url "https://github.com/StenleyDuFoster/Rozkladka/releases/download/v#{version}/Rozkladka-#{version}.zip"
  name "Rozkladka"
  desc "Fix text typed in the wrong keyboard layout with a shortcut"
  homepage "https://github.com/StenleyDuFoster/Rozkladka"

  depends_on macos: :ventura

  app "Rozkladka.app"
end
