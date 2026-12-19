cask "rozkladka" do
  version "0.3.3"
  sha256 "eba7c8319847b77c026a550d280af71443334eeca85953470b525b0ae2ffc84d"

  url "https://github.com/StenleyDuFoster/Rozkladka/releases/download/v#{version}/Rozkladka-#{version}.zip"
  name "Rozkladka"
  desc "Fix text typed in the wrong keyboard layout with a shortcut"
  homepage "https://github.com/StenleyDuFoster/Rozkladka"

  depends_on macos: :ventura

  app "Rozkladka.app"
end
