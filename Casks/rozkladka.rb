cask "rozkladka" do
  version "0.3.5"
  sha256 "1ceacebe556d308d9eeda75f8f06c8862cf257f01c106168dd10e296704bee60"

  url "https://github.com/StenleyDuFoster/Rozkladka/releases/download/v#{version}/Rozkladka-#{version}.zip"
  name "Rozkladka"
  desc "Fix text typed in the wrong keyboard layout with a shortcut"
  homepage "https://github.com/StenleyDuFoster/Rozkladka"

  depends_on macos: :ventura

  app "Rozkladka.app"
end
