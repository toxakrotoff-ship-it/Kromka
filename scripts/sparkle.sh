#!/bin/zsh
# Unpack only the pinned distribution. Never execute binaries from the cache directly.
set -euo pipefail
cd "${0:A:h:h}"
version=2.11.1
sha256=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
name="Sparkle-$version.tar.xz"
cache="$PWD/build/deps/$name"
mkdir -p build/deps "$1"
if [[ ! -f "$cache" ]]; then
    curl -qfsSL --retry 2 --proto '=https' \
        "https://github.com/sparkle-project/Sparkle/releases/download/$version/$name" -o "$1/$name"
    echo "$sha256  $1/$name" | shasum -a 256 -c -
    cp "$1/$name" "$cache"
else
    cp "$cache" "$1/$name"
    echo "$sha256  $1/$name" | shasum -a 256 -c -
fi
tar -xf "$1/$name" -C "$1" Sparkle.framework LICENSE bin
codesign --verify --deep --strict --all-architectures "$1/Sparkle.framework"
