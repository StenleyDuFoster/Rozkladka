cask "rozkladka" do
  version "0.3.0"
  sha256 "3d65715a168039fc2be69636d7729f9b280e6bcaddfc6ad2de28133c8560064e"

  url "https://github.com/StenleyDuFoster/Rozkladka/releases/download/v#{version}/Rozkladka-#{version}.zip"
  name "Rozkladka"
  desc "Fix text typed in the wrong keyboard layout with a shortcut"
  homepage "https://github.com/StenleyDuFoster/Rozkladka"

  depends_on macos: :ventura

  app "Rozkladka.app"
end
