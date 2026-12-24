#!/bin/bash
# 全香港鐵路實時ETA (HK Rail ETA) — manual AAB build (no Gradle):
# aapt2 -> javac -> d8 -> bundletool. Runs on GitHub Actions (ubuntu) and locally.
#
# Signing (env):
#   KS_PATH   path to keystore        (default: android/release.jks if present)
#   KS_PASS   keystore/key password   (required when KS_PATH / release.jks is used)
#   KS_ALIAS  key alias               (default: hkrail)
# If no keystore is available, a TEMPORARY one is generated and the build log
# says so loudly — those artifacts are for test installs only, never Play upload.
#
# HARD RULE (learned the hard way on a previous project): never swallow a
# javac error. This script runs with `set -euo pipefail` and javac/d8 output
# is NOT piped through `|| true` or grep filters, so a compile failure stops
# the build. Before declaring success it also verifies with dexdump that
# com.yautin.hkrail.MainActivity really is inside the dex.
set -euo pipefail
cd "$(dirname "$0")/.."          # repo root
ROOT=$(pwd)
A=$ROOT/android
PKG=com.yautin.hkrail
PKG_PATH=com/yautin/hkrail

ANDROID_HOME=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
if [ -z "$ANDROID_HOME" ]; then echo "ERROR: ANDROID_HOME not set" >&2; exit 1; fi
if [ -z "${JAVA_HOME:-}" ]; then
  JAVA_HOME=$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")
fi
export PATH="$JAVA_HOME/bin:$PATH"   # d8 and other build-tools scripts call plain `java`
BT=$ANDROID_HOME/build-tools/37.0.0
AJAR=$ANDROID_HOME/platforms/android-37.0/android.jar
L=$A/libs
mkdir -p "$L" "$A/work"

# --- bundletool (only external dependency) ---
if [ ! -f "$L/bundletool.jar" ]; then
  if [ -f "$HOME/workspace/hkbus-care-build/bundletool.jar" ]; then
    cp "$HOME/workspace/hkbus-care-build/bundletool.jar" "$L/bundletool.jar"
  else
    curl -sL -o "$L/bundletool.jar" \
      https://github.com/google/bundletool/releases/download/1.18.3/bundletool-all-1.18.3.jar
  fi
fi

# --- launcher icons (generated; not committed) ---
if [ ! -f "$A/res/mipmap-xxxhdpi/ic_launcher.png" ]; then
  if command -v python3 >/dev/null 2>&1; then
    python3 "$A/make_icon.py" "$ROOT" || echo "WARNING: icon generation failed; aapt2 will fail below if res is incomplete" >&2
  fi
fi

W=$A/work
cd "$W"
rm -rf classes dexdir mod gen base-res.zip res.zip base.zip app-unsigned.aab app.aab app.apks apkout

# --- resources ---
"$BT/aapt2" compile --dir "$A/res" -o res.zip
"$BT/aapt2" link --proto-format -o base-res.zip -I "$AJAR" \
  --manifest "$A/AndroidManifest.xml" \
  --java gen res.zip

# --- java + dex (javac output is deliberately NOT filtered: errors stop the build) ---
mkdir -p classes dexdir
"$JAVA_HOME/bin/javac" -source 8 -target 8 -cp "$AJAR" -d classes \
  "$A/MainActivity.java" "gen/$PKG_PATH/R.java"
"$BT/d8" --lib "$AJAR" --min-api 26 --output dexdir \
  $(find classes -name '*.class')

# --- verify the dex really contains our MainActivity BEFORE bundling ---
echo "Verifying dex contains $PKG.MainActivity ..."
found=0
for dex in dexdir/*.dex; do
  if "$BT/dexdump" -f "$dex" 2>/dev/null | grep -q "L$PKG_PATH/MainActivity;"; then
    found=1
  fi
done
if [ "$found" != "1" ]; then
  echo "ERROR: $PKG.MainActivity NOT found in dex — refusing to ship a broken build" >&2
  exit 1
fi
echo "Dex verification OK."

# --- module + bundle ---
mkdir -p mod/manifest mod/dex mod/assets
cd mod
unzip -q -o ../base-res.zip
mv AndroidManifest.xml manifest/AndroidManifest.xml
cp ../dexdir/*.dex dex/
# web app assets: index.html is required; manifest.json / icons are copied when present
cp "$ROOT/index.html" assets/index.html
[ -f "$ROOT/manifest.json" ] && cp "$ROOT/manifest.json" assets/manifest.json || true
for icon in "$ROOT"/icon-512.png "$ROOT"/icon.png "$ROOT"/icon-192.png; do
  [ -f "$icon" ] && cp "$icon" assets/ || true
done
if [ -d "$ROOT/images" ]; then cp -r "$ROOT/images" assets/; fi
cd ..
(cd mod && zip -q -r ../base.zip .)
"$JAVA_HOME/bin/java" -jar "$L/bundletool.jar" build-bundle --modules=base.zip --output=app-unsigned.aab

# --- signing ---
KS_ALIAS=${KS_ALIAS:-hkrail}
TEMP_KS=0
if [ -n "${KS_PATH:-}" ]; then
  : # use caller-provided keystore
elif [ -f "$A/release.jks" ]; then
  KS_PATH=$A/release.jks
else
  KS_PATH=$W/temp-signing.jks
  TEMP_KS=1
fi
if [ "$TEMP_KS" = "1" ]; then
  KS_PASS=$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)
  "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$KS_PATH" -alias "$KS_ALIAS" \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass "$KS_PASS" -keypass "$KS_PASS" \
    -dname "CN=YauTin Studio" >/dev/null 2>&1
  echo "=================================================================="
  echo "WARNING: 臨時簽名，只供試裝 (temporary keystore generated)."
  echo "These artifacts must NOT be uploaded to Google Play."
  echo "Set KS_PATH/KS_PASS/KS_ALIAS (or GitHub Secrets) for a release build."
  echo "=================================================================="
else
  if [ -z "${KS_PASS:-}" ]; then echo "ERROR: KS_PASS env required when using $KS_PATH" >&2; exit 1; fi
  if [ ! -f "$KS_PATH" ]; then echo "ERROR: keystore not found: $KS_PATH" >&2; exit 1; fi
fi

cp app-unsigned.aab app.aab
"$JAVA_HOME/bin/jarsigner" -keystore "$KS_PATH" -storepass "$KS_PASS" -keypass "$KS_PASS" app.aab "$KS_ALIAS"

# --- universal test APK ---
"$JAVA_HOME/bin/java" -jar "$L/bundletool.jar" build-apks --bundle=app.aab \
  --output=app.apks --mode=universal \
  --ks="$KS_PATH" --ks-pass=pass:"$KS_PASS" --ks-key-alias="$KS_ALIAS" --key-pass=pass:"$KS_PASS"
mkdir -p "$ROOT/dist"
cp app.aab "$ROOT/dist/app.aab"
unzip -o -q app.apks universal.apk -d apkout
cp apkout/universal.apk "$ROOT/dist/app-test.apk"

# --- final check: the shipped APK must contain MainActivity too ---
tmpdex=$(mktemp -d)
unzip -o -q "$ROOT/dist/app-test.apk" 'classes*.dex' -d "$tmpdex"
apkfound=0
for dex in "$tmpdex"/classes*.dex; do
  if "$BT/dexdump" -f "$dex" 2>/dev/null | grep -q "L$PKG_PATH/MainActivity;"; then
    apkfound=1
  fi
done
rm -rf "$tmpdex"
if [ "$apkfound" != "1" ]; then
  echo "ERROR: MainActivity missing from final APK — build is broken" >&2
  exit 1
fi

echo "BUILD_OK -> dist/app.aab + dist/app-test.apk (MainActivity verified in dex)"
