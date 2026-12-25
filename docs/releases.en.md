# Publishing a Kromka release

**English** · [Русский](releases.md) · [Build from source](../README.md#build-from-source)

Sparkle downloads `appcast.xml` from the latest stable GitHub release. The feed points to the ZIP for a specific tag. Keep the bundle identifier and signing key unchanged so installed copies can verify the update.

## Prepare and sign

1. Increase **both** version fields in `Resources/Info.plist`. For example, 2.2.0 (build 18) could be followed by 2.2.1 (build 19). Sparkle compares `CFBundleVersion`. Homebrew uses `CFBundleShortVersionString`.
2. Review the changes, run the tests and check that your working tree is clean. You need a Mac with Xcode, GitHub CLI and access to the Sparkle release key in Keychain under `toxakrotoff-ship-it.Kromka.Releases`.
3. Run the following commands from the repository root. On the first run, the script downloads Sparkle from GitHub, verifies its SHA-256 and caches it in `build/deps`. If macOS prompts for Keychain access, check which Sparkle tool is requesting it.

```sh
./build.command --release
./scripts/package.command
```

The packaging script compares the public key against `SUPublicEDKey`, checks both architectures and verifies the embedded framework after extraction. It signs the feed and archive, verifies both signatures and writes the files to `build/releases/<version>/`. The scripts do not upload these files.

## GitHub Releases

Push the reviewed commit to `main` and prepare the release notes in `build/release-notes.md`. From the repository root, tag that commit and create a draft.

```sh
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
tag="v$version"
dir="build/releases/$version"
git tag -a "$tag" -m "Кромка $version"
git push origin "$tag"
gh release create "$tag" --draft --verify-tag --title "Кромка $version" \
  --notes-file build/release-notes.md \
  "$dir/Kromka-macOS-universal.zip" "$dir/SHA256SUMS" "$dir/appcast.xml"
```

Check the tag and all three attachments. To publish the draft as the latest stable release, run this in the same shell.

```sh
gh release edit "$tag" --draft=false --latest
```

Download `appcast.xml` and the ZIP through `releases/latest/download/` and compare them with the local files. Any change to the archive or feed requires a new signature. Leave published tags and archives unchanged.

## Homebrew

Copy the generated `kromka.rb` into `Casks/kromka.rb` in the separate [homebrew-tap repository](https://github.com/toxakrotoff-ship-it/homebrew-tap). Check the version, URL and SHA-256, push the commit and test installation or upgrade with Homebrew. The cask declares `auto_updates true` because Kromka can update itself.

## Keys and forks

Keep the private key out of Git, app bundles, update feeds and build logs. Store a protected backup separately from the project following the [Sparkle documentation](https://sparkle-project.org/documentation/). Forks need their own bundle identifier, signing key and repository URLs.

This project requires a signed feed and verifies the archive before extraction. If you lose the signing key, users will need to install a new trusted build manually.
