#!/usr/bin/env bash
# =============================================================================
# HNS TV — Android App (APK) banane ka script   (Linux / Mac)
# -----------------------------------------------------------------------------
# Zaroorat:
#   • JDK 17                (JAVA_HOME ya PATH mein `javac` / `keytool`)
#   • Android SDK           (ANDROID_HOME) → "platforms;android-34" aur "build-tools;34.0.0"
#   • Website ki copy:      assets/web/index.html
#       (project root par:  VITE_SHELL=android npx vite build --outDir hnstv-python/android-app/assets/web)
#
# Chalayein:   bash build_apk.sh
# Nateeja:     HNS-TV.apk  (aur ../static/app/HNS-TV.apk — website ka "APK Download" button)
#
# ⚠ hnstv.keystore sambhaal kar rakhein — isi key se banai gayi nayi APK purani app
#   ko update kar sakti hai. Key gum ho gayi to log purani app hata kar nayi install karein.
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")"

SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"
BT="$SDK/build-tools/34.0.0"
JAR="$SDK/platforms/android-34/android.jar"
OUT="build"
VERSION_CODE="${VERSION_CODE:-1}"
VERSION_NAME="${VERSION_NAME:-1.0}"

[ -f "$JAR" ] || { echo "[X] android.jar nahi mila: $JAR  (ANDROID_HOME sahi set karein)"; exit 1; }
[ -f assets/web/index.html ] || { echo "[X] assets/web/index.html nahi mili — pehle website ki copy banayein"; exit 1; }

rm -rf "$OUT" && mkdir -p "$OUT/classes" "$OUT/dex"

echo "[1/6] Resources (icons, rang)…"
"$BT/aapt2" compile --dir res -o "$OUT/res.zip"
"$BT/aapt2" link -o "$OUT/base.apk" -I "$JAR" --manifest AndroidManifest.xml -A assets "$OUT/res.zip" \
  --min-sdk-version 21 --target-sdk-version 34 --version-code "$VERSION_CODE" --version-name "$VERSION_NAME"

echo "[2/6] Java code compile…"
javac -source 8 -target 8 -bootclasspath "$JAR" -encoding UTF-8 -Xlint:-options -d "$OUT/classes" \
  $(find src -name '*.java')

echo "[3/6] Android format (dex)…"
"$BT/d8" --release --min-api 21 --lib "$JAR" --output "$OUT/dex" $(find "$OUT/classes" -name '*.class')

echo "[4/6] APK mein code daal rahe hain…"
python3 - "$OUT/base.apk" "$OUT/dex/classes.dex" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "a", zipfile.ZIP_DEFLATED) as apk:
    apk.write(sys.argv[2], "classes.dex")
PY

echo "[5/6] Align…"
"$BT/zipalign" -p -f 4 "$OUT/base.apk" "$OUT/aligned.apk"

echo "[6/6] Sign…"
# Key ki text copy (hnstv.keystore.b64): binary key gum ho jaye to isi se wapas ban jati hai
if [ ! -f hnstv.keystore ] && [ -f hnstv.keystore.b64 ]; then
  python3 -c "import base64; open('hnstv.keystore','wb').write(base64.b64decode(open('hnstv.keystore.b64').read()))"
fi
if [ ! -f hnstv.keystore ]; then
  keytool -genkeypair -keystore hnstv.keystore -alias hnstv -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass hnstv123 -keypass hnstv123 -dname "CN=HNS TV, O=HNS TV, C=PK" >/dev/null 2>&1
fi
[ -f hnstv.keystore.b64 ] || python3 -c "import base64; open('hnstv.keystore.b64','w').write(base64.encodebytes(open('hnstv.keystore','rb').read()).decode())"
"$BT/apksigner" sign --v4-signing-enabled false --ks hnstv.keystore --ks-key-alias hnstv --ks-pass pass:hnstv123 --key-pass pass:hnstv123 \
  --out HNS-TV.apk "$OUT/aligned.apk"
"$BT/apksigner" verify HNS-TV.apk

mkdir -p ../static/app && cp HNS-TV.apk ../static/app/HNS-TV.apk
echo "✅ HNS-TV.apk ban gayi ($(du -h HNS-TV.apk | cut -f1)) → static/app/HNS-TV.apk"
