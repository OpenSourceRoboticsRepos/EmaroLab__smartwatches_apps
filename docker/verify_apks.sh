#!/bin/bash
# Static checks of the APKs built in the image (aapt of build-tools 23.0.2).
# Exit 0 if all checks pass.
set -u
AAPT=$ANDROID_HOME/build-tools/23.0.2/aapt
APK=/opt/NepWearAmi
fail=0
chk() { if eval "$2"; then echo "[apk] OK   $1"; else echo "[apk] FAIL $1"; fail=1; fi; }
for a in mobile/build/outputs/apk/mobile-debug.apk mobile/build/outputs/apk/mobile-release-unsigned.apk \
         wear/build/outputs/apk/wear-debug.apk wear/build/outputs/apk/wear-release-unsigned.apk; do
  echo "== $a ($(stat -c %s $APK/$a) bytes)"
  $AAPT dump badging $APK/$a | grep -E "^(package|sdkVersion|targetSdkVersion|uses-permission|uses-feature|launchable-activity|application-label:)" | sed 's/^/   /'
done
B() { $AAPT dump badging $APK/$1; }
chk "mobile package com.unige.enrique_coronado.nepwearami, minSdk 15, target 23" \
    "B mobile/build/outputs/apk/mobile-debug.apk | grep -q \"package: name='com.unige.enrique_coronado.nepwearami'\" && B mobile/build/outputs/apk/mobile-debug.apk | grep -q \"sdkVersion:'15'\" && B mobile/build/outputs/apk/mobile-debug.apk | grep -q \"targetSdkVersion:'23'\""
chk "wear minSdk 21, feature android.hardware.type.watch, BODY_SENSORS permission" \
    "B wear/build/outputs/apk/wear-debug.apk | grep -q \"sdkVersion:'21'\" && B wear/build/outputs/apk/wear-debug.apk | grep -q 'android.hardware.type.watch' && B wear/build/outputs/apk/wear-debug.apk | grep -q 'android.permission.BODY_SENSORS'"
chk "mobile declares ListenerService with BIND_LISTENER intent filter" \
    "$AAPT dump xmltree $APK/mobile/build/outputs/apk/mobile-debug.apk AndroidManifest.xml | grep -q 'com.google.android.gms.wearable.BIND_LISTENER'"
chk "mobile release APK embeds the wear micro-app (res/raw/android_wear_micro_apk.apk)" \
    "$AAPT list $APK/mobile/build/outputs/apk/mobile-release-unsigned.apk | grep -q 'res/raw/android_wear_micro_apk.apk'"
chk "mobile has INTERNET permission (needed for the TCP socket to the PC)" \
    "B mobile/build/outputs/apk/mobile-debug.apk | grep -q 'android.permission.INTERNET'"
exit $fail
