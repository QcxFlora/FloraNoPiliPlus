#!/usr/bin/env bash
set -euo pipefail

apk=${1:?Pass the release APK path}
sdk=${ANDROID_SDK_ROOT:-${ANDROID_HOME:?Android SDK is required}}
aapt=''
for candidate in "$sdk"/build-tools/*/aapt; do
  if [[ -x "$candidate" ]]; then aapt=$candidate; fi
done
[[ -n "$aapt" ]] || { echo 'Android build-tools aapt not found' >&2; exit 1; }

permissions=$("$aapt" dump permissions "$apk")
for permission in CAMERA INTERNET CHANGE_NETWORK_STATE POST_NOTIFICATIONS WAKE_LOCK \
  FOREGROUND_SERVICE FOREGROUND_SERVICE_CONNECTED_DEVICE FOREGROUND_SERVICE_MEDIA_PLAYBACK; do
  if [[ "$permissions" != *"name='android.permission.$permission'"* ]]; then
    echo "Release APK is missing android.permission.$permission" >&2
    exit 1
  fi
done

badging=$("$aapt" dump badging "$apk")
if [[ ! "$badging" =~ sdkVersion:\'([0-9]+)\' ]] || (( BASH_REMATCH[1] < 23 )); then
  echo 'Release APK has minSdk below the camera plugin minimum (23)' >&2
  exit 1
fi
manifest=$("$aapt" dump xmltree "$apk" AndroidManifest.xml)
if [[ ! "$manifest" =~ usesCleartextTraffic.*\(type\ 0x12\)0xffffffff ]]; then
  echo 'Release APK does not allow LAN HTTP for the TV pairing service' >&2
  exit 1
fi
# aapt prints the foreground-service flags as connectedDevice (0x10) | mediaPlayback (0x2).
if [[ "$manifest" != *'.PairingKeepAliveService'* || ! "$manifest" =~ foregroundServiceType.*\(type\ 0x11\)0x12($|[[:space:]]) ]]; then
  echo 'Release APK is missing the pairing/media foreground service' >&2
  exit 1
fi
echo 'Phone release APK has scanner, LAN, and foreground media-service permissions.'
