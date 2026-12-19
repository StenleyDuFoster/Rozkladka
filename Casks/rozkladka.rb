cask "rozkladka" do
  version "0.3.2"
  sha256 "ceed9afa16330ff50241e5d79b09fd43819104f40a7640ab7b93c7e95ccb623d"

  url "https://github.com/StenleyDuFoster/Rozkladka/releases/download/v#{version}/Rozkladka-#{version}.zip"
  name "Rozkladka"
  desc "Fix text typed in the wrong keyboard layout with a shortcut"
  homepage "https://github.com/StenleyDuFoster/Rozkladka"

  depends_on macos: :ventura

  app "Rozkladka.app"
end
