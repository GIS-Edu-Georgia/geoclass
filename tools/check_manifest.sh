#!/usr/bin/env bash
# Fails when the APK asks for any permission beyond the ones GeoClass VR needs.
#
#   tools/check_manifest.sh Builds/GeoClassVR-0.1.0.apk
#
# Privacy rule from geoclass/docs/geoclass-vr-architecture.md (section 9): no microphone, no camera, no storage,
# no hand or scene data. Uses aapt from the Android SDK that Unity installs.
set -euo pipefail

APK="${1:?usage: tools/check_manifest.sh <apk>}"
AAPT=$(ls -d "$HOME"/Unity/Hub/Editor/*/Editor/Data/PlaybackEngines/AndroidPlayer/SDK/build-tools/*/aapt 2>/dev/null | sort -V | tail -1)
[ -x "$AAPT" ] || { echo "aapt not found under ~/Unity/Hub/Editor/*/.../SDK/build-tools" >&2; exit 2; }

# Allowed:
# - INTERNET: the GeoClass API (later phases);
# - the Khronos OpenXR loader's OPENXR and OPENXR_SYSTEM: they let the app find the headset's OpenXR runtime; no user data;
# - the app's own internal receiver permission that AndroidX adds.
ALLOWED='^(android\.permission\.INTERNET|org\.khronos\.openxr\.permission\.OPENXR(_SYSTEM)?|ge\.qgis\.geoclass\.vr\.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION)$'

# A required feature the Quest 3 lacks would hide the app from it; eye tracking is also a privacy rule.
FORBIDDEN_FEATURES='oculus\.software\.eye_tracking|android\.hardware\.camera|android\.hardware\.microphone'

echo "== Permissions in $APK"
PERMS=$("$AAPT" dump permissions "$APK" | sed -n "s/^uses-permission: name='\([^']*\)'.*/\1/p")
echo "$PERMS"

echo "== Features"
BADGING=$("$AAPT" dump badging "$APK")
echo "$BADGING" | grep -E "uses-feature|uses-gl-es|sdkVersion|targetSdkVersion|package:" || true
if echo "$BADGING" | grep -E "uses-feature.*name='($FORBIDDEN_FEATURES)'" >&2; then
  echo "== NOT ALLOWED: the features above" >&2
  exit 1
fi

BAD=$(echo "$PERMS" | grep -Ev "$ALLOWED" || true)
if [ -n "$BAD" ]; then
  echo "== NOT ALLOWED:" >&2
  echo "$BAD" >&2
  exit 1
fi
echo "== OK: only allowed permissions"
