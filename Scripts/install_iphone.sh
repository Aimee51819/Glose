#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${GLOSE_BUILD_DIR:-$PWD/build/iphone}"
mkdir -p "$OUT"
if [ $# -gt 0 ]; then
  python3 -c 'import json,sys; assert isinstance(json.load(open(sys.argv[1])), list)' "$1"
  rm -f TranslateMeApp/Preset/*.json
  cp "$1" TranslateMeApp/Preset/
fi
TEAM="${GLOSE_TEAM:-$(security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject -nameopt multiline | awk -F'= ' '/organizationalUnitName/{print $2; exit}')}"
[ -n "$TEAM" ] || { echo "No Apple Development certificate. Add your Apple ID in Xcode > Settings > Accounts."; exit 1; }
rm -rf Personal.xcodeproj
cp -R TranslateMe.xcodeproj Personal.xcodeproj
trap 'rm -rf Personal.xcodeproj' EXIT
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
python3 - "$TEAM" "$SDK" <<'P'
import os, re, sys
team, sdk = sys.argv[1:]
path = "Personal.xcodeproj/project.pbxproj"
text = open(path).read()
text = text.replace("com.zonghangfu.translateme", f"local.{team.lower()}.glose")
text = re.sub(r"DEVELOPMENT_TEAM = [^;]*;", f"DEVELOPMENT_TEAM = {team};", text)
text = re.sub(r"\t*CODE_SIGN_ENTITLEMENTS = [^;]*;\n", "", text)
if not os.path.isdir(sdk + "/System/Library/Frameworks/ScreenCaptureKit.framework"):
    text = re.sub(r'\t*"-weak_framework",\n\t*ScreenCaptureKit,\n', "", text)
open(path, "w").write(text)
P
sed -i '' 's/container:TranslateMe.xcodeproj/container:Personal.xcodeproj/' Personal.xcodeproj/xcshareddata/xcschemes/*.xcscheme
EXTRA=()
xcrun metal --version >/dev/null 2>&1 || EXTRA+=("EXCLUDED_SOURCE_FILE_NAMES=*.metal")
build() { xcodebuild -project Personal.xcodeproj -scheme TranslateMe -configuration Release -derivedDataPath "$OUT/DerivedData" \
  -skipMacroValidation ${EXTRA[@]+"${EXTRA[@]}"} "$@" build > "$OUT/build.log" 2>&1 \
  || { grep -E "error:" "$OUT/build.log" | sort -u | head -20; echo "Build failed. Full log: $OUT/build.log"; exit 1; }; }
APP="$OUT/DerivedData/Build/Products/Release-iphoneos/Translate Me.app"
if [ "${GLOSE_CHECK_ONLY:-}" = 1 ]; then
  build -destination generic/platform=iOS CODE_SIGNING_ALLOWED=NO; echo "Builds for iPhone (unsigned): $APP"; exit 0
fi
xcrun devicectl list devices --json-output "$OUT/devices.json" >/dev/null
PHONES="$(python3 - "$OUT/devices.json" <<'P'
import json, sys
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    h, c = d["hardwareProperties"], d["connectionProperties"]
    if h.get("platform") == "iOS" and c.get("tunnelState") != "unavailable":
        if d["deviceProperties"].get("developerModeStatus") == "disabled":
            print("Developer Mode is off on", h.get("marketingName"), "- skipped", file=sys.stderr)
        else: print(h["udid"])
P
)"
[ -n "$PHONES" ] || { echo "No iPhone is ready. Connect it by cable, unlock it, tap Trust, and turn on Developer Mode."; exit 1; }
for PHONE in $PHONES; do
  build -destination "id=$PHONE" -allowProvisioningUpdates -allowProvisioningDeviceRegistration
  xcrun devicectl device install app --device "$PHONE" "$APP" >/dev/null && echo "Installed on $PHONE"
done
