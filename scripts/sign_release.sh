#!/bin/bash
# Signs Hyperlink.app with the project's own certificate:  scripts/sign_release.sh path/to/Hyperlink.app
#
# macOS ties the Accessibility permission to the app's signature. An ad-hoc signature is
# different in every build, so users would lose the permission with each update.
set -euo pipefail

IDENTITY="A240F68C4C9309BEEAFBBE99E81ED068496D2E20" # "Hyperlink Release Signing", in the keychain
APP="${1:?usage: sign_release.sh path/to/Hyperlink.app}"
ENTITLEMENTS="$(cd "$(dirname "$0")/.." && pwd)/Hyperlink/URLGrabber.entitlements"
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"

if ! security find-identity -p codesigning | grep -q "$IDENTITY"; then
    echo "The certificate \"Hyperlink Release Signing\" isn't in the keychain" >&2
    exit 1
fi

sign() { codesign --force --options runtime --sign "$IDENTITY" "$@"; }

# From the inside out: each signature covers what it contains.
for item in XPCServices/Downloader.xpc XPCServices/Installer.xpc Autoupdate Updater.app; do
    sign --preserve-metadata=entitlements "$SPARKLE/Versions/B/$item"
done
sign "$SPARKLE"
sign --entitlements "$ENTITLEMENTS" "$APP"

codesign --verify --deep --strict "$APP"
lowercase_identity="$(tr '[:upper:]' '[:lower:]' <<< "$IDENTITY")"
codesign --display --requirements - "$APP" 2>&1 | grep -q "$lowercase_identity" || {
    echo "The signature doesn't refer to the certificate" >&2
    exit 1
}
echo "Signed $APP"
