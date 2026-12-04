#!/usr/bin/env bash
# Destination-routing DMG. Requires a local Apple Development signing identity.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
IDENTITY="${NETPILOT_SIGNING_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  echo "Set NETPILOT_SIGNING_IDENTITY to a local Apple Development identity." >&2
  exit 2
fi

cd "$ROOT"
# A fresh checkout has no macos/Flutter/ephemeral input/output file lists.
# Generate Flutter's Xcode configuration before invoking xcodebuild directly.
flutter build macos --release --config-only --no-pub
if [[ -f macos/Podfile ]]; then
  (cd macos && pod install)
fi
touch macos/Flutter/ephemeral/FlutterInputs.xcfilelist \
      macos/Flutter/ephemeral/FlutterOutputs.xcfilelist
mkdir -p build/macos dist
xcodebuild \
  -workspace macos/Runner.xcworkspace \
  -scheme Runner \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath build/macos \
  CODE_SIGNING_ALLOWED=NO \
  build -quiet

STAGE="$(mktemp -d "$ROOT/build/macos/routes-package.XXXXXX")"
APP="$STAGE/NetPilot.app"
ditto build/macos/Build/Products/Release/netpilot_desktop.app "$APP"
if [[ -d "$APP/Contents/Library/SystemExtensions" ]] && \
   [[ -n "$(find "$APP/Contents/Library/SystemExtensions" -mindepth 1 -print -quit)" ]]; then
  echo "Unexpected System Extension in the destination-only macOS package." >&2
  exit 1
fi

# The normal helper build follows the host CPU. Add the other architecture so
# the test DMG can run on either supported macOS architecture.
SHARED="$ROOT/macos/Runner/NetPilotShared"
HELPER_SRC="$ROOT/macos/NetPilotHelper"
HELPER="$APP/Contents/MacOS/NetPilotHelper"
HOST_ARCH="$(lipo -archs "$HELPER")"
case "$HOST_ARCH" in
  arm64) EXTRA_ARCH=x86_64 ;;
  x86_64) EXTRA_ARCH=arm64 ;;
  *) echo "Unexpected helper architecture: $HOST_ARCH" >&2; exit 1 ;;
esac
EXTRA_HELPER="$STAGE/NetPilotHelper.$EXTRA_ARCH"
xcrun swiftc \
  -O -target "$EXTRA_ARCH-apple-macos14.0" -framework Foundation \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist \
  -Xlinker "$HELPER_SRC/Info.plist" \
  -o "$EXTRA_HELPER" \
  "$SHARED/NetPilotXPCProtocol.swift" \
  "$SHARED/RouteSpec.swift" \
  "$SHARED/ManagedHosts.swift" \
  "$SHARED/RouteManager.swift" \
  "$HELPER_SRC/HelperDelegate.swift" \
  "$HELPER_SRC/main.swift"
lipo -create "$HELPER" "$EXTRA_HELPER" -output "$STAGE/NetPilotHelper.universal"
mv "$STAGE/NetPilotHelper.universal" "$HELPER"
rm "$EXTRA_HELPER"

for framework in "$APP"/Contents/Frameworks/*.framework; do
  codesign --force --sign "$IDENTITY" --timestamp=none "$framework"
done
codesign --force --sign "$IDENTITY" \
  --identifier com.netpilot.netpilotDesktop.helper \
  --entitlements "$HELPER_SRC/NetPilotHelper.entitlements" \
  --timestamp=none "$HELPER"
codesign --force --sign "$IDENTITY" \
  --identifier com.netpilot.netpilotDesktop \
  --entitlements "$ROOT/macos/Runner/Release.entitlements" \
  --options runtime --timestamp=none "$APP"
codesign --verify --deep --strict "$APP"

ln -s /Applications "$STAGE/Applications"
if [[ "${NETPILOT_RELEASE_TAG:-}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  DMG="$ROOT/dist/NetPilot-${NETPILOT_RELEASE_TAG}-macos.dmg"
  VOLUME_NAME='NetPilot'
else
  STAMP="$(date +%Y%m%d-%H%M)"
  DMG="$ROOT/dist/NetPilot-Rules-Test-$STAMP.dmg"
  VOLUME_NAME='NetPilot Rules Test'
fi
hdiutil create -volname "$VOLUME_NAME" \
  -srcfolder "$STAGE" -format UDZO -ov "$DMG"
shasum -a 256 "$DMG"
python3 - "$STAGE" <<'PY'
from pathlib import Path
import shutil
import sys

stage = Path(sys.argv[1]).resolve()
expected_parent = (Path.cwd() / "build/macos").resolve()
if stage.parent == expected_parent and stage.name.startswith("routes-package."):
    shutil.rmtree(stage)
else:
    raise SystemExit(f"Refusing to remove unexpected staging path: {stage}")
PY
echo "macOS DMG: $DMG"
echo "Apple Development signing is not Developer ID notarization; Gatekeeper may reject this DMG on another Mac."
