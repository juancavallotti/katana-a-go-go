#!/bin/bash
#
# Builds the installer people download.
#
#   scripts/build_installer.sh                                  signed, not notarized. Only good to try it.
#   NOTARY_PROFILE=<profile> scripts/build_installer.sh         signed and notarized, this is the one we share.
#
# Nothing secret lives here: the certificate and the notary profile stay in the keychain of whoever runs it.

set -euo pipefail
cd "$(dirname "$0")/.."

SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"

#the name lives with the app, so we only change it there.
NAME="$(sed -n 's/^ *PRODUCT_NAME: *//p' Apps/macOS/project.yml)"
BUILD=.build/installer
APP="$BUILD/stage/$NAME.app"
#an installer that isn't notarized never lands in dist, so we can't share it by accident.
#no spaces in this one, it ends up in a link.
DMG="$BUILD/${NAME// /-}.dmg"

rm -rf "$BUILD/stage" "$DMG"
mkdir -p "$BUILD/stage"

echo "Building the app for Apple silicon and Intel..."
(cd Apps/macOS && xcodegen -q)
#we sign by hand later, because we still have to put the licenses inside.
xcodebuild -quiet -project Apps/macOS/Katana.xcodeproj -scheme Katana -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$BUILD/xcode" -skipMacroValidation \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build
ditto "$BUILD/xcode/Build/Products/Release/$NAME.app" "$APP"

echo "Adding the licenses..."
#ours and the ones of the packages, they all ask to travel with the app.
LICENSES="$APP/Contents/Resources/Licenses"
mkdir -p "$LICENSES"
cp LICENSE "$LICENSES/$NAME.txt"
for package in "$BUILD"/xcode/SourcePackages/checkouts/*/; do
    cp "$package"LICENSE* "$LICENSES/$(basename "$package").txt"
done

echo "Signing..."
#from the inside out, the app can only be signed once everything in it is. For now it's only a swift library.
find "$APP/Contents/Frameworks" -name '*.dylib' -exec \
    codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" {} \;
#the hardened runtime is a must for notarizing, and with it the tuner needs the entitlement to hear the amp.
codesign --force --timestamp --options runtime --entitlements Apps/macOS/Katana.entitlements \
    --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"

echo "Packing the installer..."
ln -s /Applications "$BUILD/stage/Applications"
hdiutil create -quiet -volname "$NAME" -srcfolder "$BUILD/stage" -format UDZO "$DMG"
codesign --timestamp --sign "$SIGN_IDENTITY" "$DMG"

if [ -z "$NOTARY_PROFILE" ]; then
    echo "Done, but not notarized: macOS will warn people about it. It's in $DMG"
    exit 0
fi

echo "Asking Apple to notarize it, this takes a few minutes..."
xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
#the ticket goes with the installer, so it opens without internet too.
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature --verbose "$DMG"

mkdir -p dist
cp "$DMG" dist/
echo "Done, the installer is in dist/$(basename "$DMG")"
