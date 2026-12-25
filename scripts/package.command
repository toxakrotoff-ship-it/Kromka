#!/bin/zsh
# Package the result of ./build.command --release. No uploads or git changes.
set -euo pipefail
cd "${0:A:h:h}"
app="build/Кромка.app"
plist="$app/Contents/Info.plist"
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
account=toxakrotoff-ship-it.Kromka.Releases
repo=https://github.com/toxakrotoff-ship-it/Kromka
zip=Kromka-macOS-universal.zip
out="$PWD/build/releases/$version"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/Kromka-package.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT

cmp Resources/Info.plist "$plist"
test -d "$app/Contents/Frameworks/Sparkle.framework"
for arch in arm64 x86_64; do
    lipo "$app/Contents/MacOS/Kromka" -verify_arch "$arch"
done
./scripts/sparkle.sh "$tmp/deps"
bin="$tmp/deps/bin"
key=$("$bin/generate_keys" --account "$account" -p)
if [[ "$key" != "$(plutil -extract SUPublicEDKey raw "$plist")" ]]; then
    echo "Sparkle key does not match SUPublicEDKey" >&2
    exit 1
fi
mkdir "$tmp/files"
ditto -c -k --keepParent --norsrc --noextattr "$app" "$tmp/files/$zip"
ditto -x -k "$tmp/files/$zip" "$tmp/check"
codesign --verify --deep --strict --all-architectures "$tmp/check/Кромка.app"
"$bin/generate_appcast" --account "$account" --download-url-prefix "$repo/releases/download/v$version/" "$tmp/files"
cd "$tmp/files"
"$bin/sign_update" --account "$account" --verify appcast.xml
signature=$(xmllint --xpath 'string(//enclosure/@*[local-name()="edSignature"])' appcast.xml)
"$bin/sign_update" --account "$account" --verify "$zip" "$signature"
[[ "$(xmllint --xpath 'string(//enclosure/@url)' appcast.xml)" == "$repo/releases/download/v$version/$zip" ]]
shasum -a 256 "$zip" > SHA256SUMS
cat > kromka.rb <<CASK
cask "kromka" do
  version "$version"
  sha256 "$(cut -d ' ' -f 1 SHA256SUMS)"

  url "$repo/releases/download/v#{version}/$zip"
  name "Кромка"
  name "Kromka"
  desc "Menu bar sidebar with shortcuts, reminders and developer tools"
  homepage "$repo"

  auto_updates true
  depends_on macos: :sonoma

  app "Кромка.app"
end
CASK
mkdir -p "$out"
cp "$zip" SHA256SUMS appcast.xml kromka.rb "$out/"
echo "Verified artifacts and Homebrew cask: $out"
