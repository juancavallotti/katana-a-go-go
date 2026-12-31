#!/bin/bash
#
# Builds the installer people download.
#
#   scripts/build_installer.sh               signed, not notarized. Only good to try it.
#   scripts/build_installer.sh --notarize    signed and notarized by Apple, this is the one we share.
#
# Nothing secret lives here: the certificate is in the keychain of whoever runs it, and the Apple account in their Xcode.

set -euo pipefail
cd "$(dirname "$0")/.."

SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application}"
NOTARIZE="${1:-}"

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
#from the inside out, the app can only be signed once everything in it is.
find "$APP/Contents/Frameworks" -name '*.dylib' -exec \
    codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" {} \;
codesign --force --timestamp --options runtime --identifier com.juancavallotti.katana-a-go-go.mcp \
    --sign "$SIGN_IDENTITY" "$APP/Contents/MacOS/katana-mcp"
#the hardened runtime is a must for notarizing, and with it the tuner needs the entitlement to hear the amp.
codesign --force --timestamp --options runtime --entitlements Apps/macOS/Katana.entitlements \
    --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"

if [ "$NOTARIZE" = "--notarize" ]; then

    echo "Sending the app to Apple, they look for malware..."
    #xcode only uploads archives, and an archive is a folder with the app and a plist that describes it.
    ARCHIVE="$BUILD/$NAME.xcarchive"
    rm -rf "$ARCHIVE" "$BUILD/notarized"
    mkdir -p "$ARCHIVE/Products/Applications"
    ditto "$APP" "$ARCHIVE/Products/Applications/$NAME.app"

    #the team comes from the certificate, so this works for whoever signs.
    TEAM="$(codesign -dvv "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
    from_app() { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Contents/Info.plist"; }
    describe() { /usr/libexec/PlistBuddy -c "Add :$1" "$ARCHIVE/Info.plist" > /dev/null; }
    describe "ArchiveVersion integer 2"
    describe "Name string $NAME"
    describe "SchemeName string Katana"
    describe "CreationDate date $(date)"
    describe "ApplicationProperties dict"
    describe "ApplicationProperties:ApplicationPath string Applications/$NAME.app"
    describe "ApplicationProperties:CFBundleIdentifier string $(from_app CFBundleIdentifier)"
    describe "ApplicationProperties:CFBundleShortVersionString string $(from_app CFBundleShortVersionString)"
    describe "ApplicationProperties:CFBundleVersion string $(from_app CFBundleVersion)"
    describe "ApplicationProperties:SigningIdentity string $SIGN_IDENTITY"
    describe "ApplicationProperties:Team string $TEAM"

    OPTIONS="$BUILD/upload.plist"
    rm -f "$OPTIONS"
    plutil -create xml1 "$OPTIONS"
    plutil -insert method -string developer-id "$OPTIONS"
    plutil -insert destination -string upload "$OPTIONS"
    plutil -insert signingStyle -string manual "$OPTIONS"
    plutil -insert signingCertificate -string "$SIGN_IDENTITY" "$OPTIONS"
    plutil -insert teamID -string "$TEAM" "$OPTIONS"
    xcodebuild -quiet -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OPTIONS" \
        -exportPath "$BUILD/upload"

    echo "Waiting for Apple, it usually takes a few minutes..."
    #it fails until Apple answers. After half an hour something is wrong, and Xcode's organizer says what.
    for attempt in {1..60}; do
        xcodebuild -quiet -exportNotarizedApp -archivePath "$ARCHIVE" -exportPath "$BUILD/notarized" \
            > "$BUILD/notarize.log" 2>&1 && break
        [ "$attempt" = 60 ] && { cat "$BUILD/notarize.log"; exit 1; }
        sleep 30
    done
    rm -rf "$APP"
    ditto "$BUILD/notarized/$NAME.app" "$APP"
    #the ticket travels inside of the app, so it opens without internet too.
    xcrun stapler validate "$APP"
    spctl --assess --type execute --verbose "$APP"
fi

echo "Packing the installer..."
ln -s /Applications "$BUILD/stage/Applications"
hdiutil create -quiet -volname "$NAME" -srcfolder "$BUILD/stage" -format UDZO "$DMG"
codesign --timestamp --sign "$SIGN_IDENTITY" "$DMG"

if [ "$NOTARIZE" != "--notarize" ]; then
    echo "Done, but not notarized: macOS will warn people about it. It's in $DMG"
    exit 0
fi

mkdir -p dist
cp "$DMG" dist/
echo "Done, the installer is in dist/$(basename "$DMG")"
