#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

native=$(uname -m)
case "${1:-}" in
    ""|--qa|--test) archs=("$native") ;;
    --universal|--release) archs=(arm64 x86_64) ;;
    *) echo "Usage: ./build.command [--universal | --release | --test | --qa]" >&2; exit 2 ;;
esac
mkdir -p build
# Synced folders can add FinderInfo to unsigned bundles and break codesign.
temp=$(mktemp -d "${TMPDIR:-/tmp}/Kromka.XXXXXXXX")
trap 'rm -rf -- "$temp"' EXIT
minimum=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
flags=(-swift-version 5 -module-cache-path "$PWD/build/cache")
# Keep test and release entry points out of ordinary builds.
core=(Sources/Core/**/*.swift)
sources=("${core[@]}" Sources/App/**/*.swift)

plutil -lint Resources/Info.plist Resources/*.lproj/*.strings
# Standalone tests and UI checks look for resources beside the executable.
cp -RX Resources/*.lproj "$temp/"
swiftc "${flags[@]}" -target "$native-apple-macos$minimum" "${core[@]}" Tests/Unit/**/*.swift -o "$temp/tests"
"$temp/tests"
if [[ "${1:-}" == --test ]]; then exit 0; fi

if [[ "${1:-}" == --qa ]]; then
    swiftc "${flags[@]}" -target "$native-apple-macos$minimum" -D QA "${sources[@]}" Tests/UI/**/*.swift -o "$temp/check"
    mkdir -p build/qa
    "$temp/check" "$PWD/build/qa/preview.png"
    exit
fi

bundle="$temp/Кромка.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$temp/Kromka.iconset"
swiftc "${flags[@]}" scripts/Icon.swift -o "$temp/icon"
"$temp/icon" "$temp/Kromka.iconset"
iconutil -c icns "$temp/Kromka.iconset" -o "$bundle/Contents/Resources/Kromka.icns"
cp -X Resources/Info.plist "$bundle/Contents/"
cp -RX Resources/*.lproj "$bundle/Contents/Resources/"
cp -X LICENSE "$bundle/Contents/Resources/"

if [[ "${1:-}" == --release ]]; then
    ./scripts/sparkle.sh "$temp/deps"
    mkdir -p "$bundle/Contents/Frameworks"
    ditto --norsrc --noextattr "$temp/deps/Sparkle.framework" "$bundle/Contents/Frameworks/Sparkle.framework"
    cp -X "$temp/deps/LICENSE" "$bundle/Contents/Resources/Sparkle-LICENSE"
    flags+=(-D KROMKA_RELEASE -F "$temp/deps" -framework Sparkle -Xlinker -rpath -Xlinker "@executable_path/../Frameworks")
    sources+=(Sources/Updates/**/*.swift)
fi

binaries=()
for cpu in "${archs[@]}"; do
    echo "Building Kromka ($cpu)…"
    swiftc "${flags[@]}" -target "$cpu-apple-macos$minimum" -O "${sources[@]}" -o "$temp/Kromka-$cpu"
    binaries+=("$temp/Kromka-$cpu")
done
executable="$bundle/Contents/MacOS/Kromka"
lipo -create "${binaries[@]}" -output "$executable"
for cpu in "${archs[@]}"; do
    lipo "$executable" -verify_arch "$cpu"
done

# Sign only after merging architectures. "-" selects ad hoc signing.
identity="${KROMKA_SIGN_IDENTITY:--}"
codesign --force --timestamp=none --sign "$identity" "$bundle"
codesign --verify --deep --strict --all-architectures --verbose=2 "$bundle"

output="$PWD/build/Кромка.app"
if [[ -e "$output" || -L "$output" ]]; then
    previous=$(mktemp -d "$PWD/build/previous.XXXXXXXX")
    mv "$output" "$previous/"
    echo "Previous build: $previous/Кромка.app"
fi
ditto --norsrc --noextattr "$bundle" "$output"
codesign --verify --all-architectures "$output"
echo "Built: $output"
