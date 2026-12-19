#!/bin/bash
set -euo pipefail

if [[ $# != 3 || ! "$1" =~ ^[a-zA-Z0-9][a-zA-Z0-9-]*/[a-zA-Z0-9_.-]+$ ||
      ! "$2" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || ! -f "$3" ]]; then
    echo "Usage: $0 OWNER/REPO MAJOR.MINOR.PATCH PATH/TO/RELEASE.zip" >&2
    exit 2
fi
repository="$1"
version="$2"
archive="$3"
if [[ "${archive##*/}" != "Rozkladka-$version.zip" ]]; then
    echo "Expected a file named Rozkladka-$version.zip." >&2
    exit 2
fi
digest="$(shasum -a 256 < "$archive")"
digest="${digest%% *}"

cat <<CASK
cask "rozkladka" do
  version "$version"
  sha256 "$digest"

  url "https://github.com/$repository/releases/download/v#{version}/Rozkladka-#{version}.zip"
  name "Rozkladka"
  desc "Fix text typed in the wrong keyboard layout with a shortcut"
  homepage "https://github.com/$repository"

  depends_on macos: :ventura

  app "Rozkladka.app"
end
CASK
