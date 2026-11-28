#!/bin/zsh
# Builds the downloadable app: a universal Release build signed with your Developer ID,
# packed in a DMG (drag to Applications), notarized by Apple and stapled, so it opens
# on any Mac without warnings.
#
#   make release                 # version from project.yml
#   NOTARY_PROFILE=name make release
#
# One-time setup (stores an App Store Connect API key in your keychain; see README › Releasing):
#   xcrun notarytool store-credentials copyshape-notary --key AuthKey_<KEYID>.p8 --key-id <KEYID> --issuer <ISSUER-ID>
set -euo pipefail
cd "${0:A:h}/.."

APP_NAME="Copyshape Community"
NOTARY_PROFILE="${NOTARY_PROFILE:-copyshape-notary}"
VERSION=$(sed -nE 's/^ *MARKETING_VERSION: "([^"]+)".*/\1/p' project.yml)
OUT=build/release
ARCHIVE=$OUT/Copyshape.xcarchive
DMG="$OUT/Copyshape-Community-$VERSION.dmg"

IDENTITY=$(security find-identity -v -p codesigning | sed -nE 's/.*"(Developer ID Application: [^"]+)".*/\1/p' | head -1)
[[ -n "$IDENTITY" ]] || { echo "No \"Developer ID Application\" certificate in your keychain. Create one in Xcode › Settings › Accounts › Manage Certificates."; exit 1; }
TEAM_ID=$(sed -nE 's/.*\(([A-Z0-9]{10})\)$/\1/p' <<< "$IDENTITY")

echo "▸ Copyshape Community $VERSION, signed by $IDENTITY"
rm -rf "$OUT" && mkdir -p "$OUT"
xcodegen generate --quiet

echo "▸ Building a universal Release archive…"
xcodebuild -project Copyshape.xcodeproj -scheme Copyshape -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$ARCHIVE" \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$IDENTITY" DEVELOPMENT_TEAM="$TEAM_ID" \
  OTHER_CODE_SIGN_FLAGS="--timestamp" archive -quiet

APP="$ARCHIVE/Products/Applications/$APP_NAME.app"
codesign --verify --deep --strict "$APP"
echo "  $(lipo -archs "$APP/Contents/MacOS/$APP_NAME")"

echo "▸ Making the DMG…"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "$APP_NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"
codesign --sign "$IDENTITY" --timestamp "$DMG"

if xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
  echo "▸ Notarizing (usually a few minutes)…"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
  spctl --assess --type open --context context:primary-signature -v "$DMG"
  NOTARIZED=yes
else
  echo "⚠ No notarization profile \"$NOTARY_PROFILE\" in your keychain, so the DMG is signed but NOT notarized."
  echo "  Run the one-time setup at the top of this script, then run make release again."
  NOTARIZED=no
fi

(cd "$OUT" && shasum -a 256 "${DMG:t}" | tee "${DMG:t}.sha256")
# Same file under a fixed name, so releases/latest/download/Copyshape-Community.dmg always works.
cp "$DMG" "$OUT/Copyshape-Community.dmg"
echo "✔ $DMG (notarized: $NOTARIZED)"

# Homebrew: point the cask in a local checkout of DustinDoan315/homebrew-tap at this build.
TAP_DIR="${TAP_DIR:-../homebrew-tap}"
CASK="$TAP_DIR/Casks/copyshape-community.rb"
if [[ -f "$CASK" && "$NOTARIZED" == yes ]]; then
  SHA=$(shasum -a 256 "$DMG" | cut -d' ' -f1)
  sed -i '' -E "s/^  version \".*\"/  version \"$VERSION\"/; s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$CASK"
  echo "▸ Updated $CASK to $VERSION. After you publish the GitHub release, push it:"
  echo "  git -C $TAP_DIR commit -am \"copyshape-community $VERSION\" && git -C $TAP_DIR push"
fi
