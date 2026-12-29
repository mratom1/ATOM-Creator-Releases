#!/bin/bash
set -euo pipefail
adb shell getprop ro.product.cpu.abilist | tee android-qa-results/abi.txt
adb shell getprop ro.dalvik.vm.native.bridge | tee -a android-qa-results/abi.txt
if adb shell getprop ro.product.cpu.abilist | grep -q arm64-v8a; then
  echo 'Published release, translated ARM64 ABI' | tee android-qa-results/mode.txt
  adb install --abi arm64-v8a release.apk
else
  echo 'TEST ONLY: identical release dex/assets with x86_64 ORT and Sherpa, re-signed; no llama native library' | tee android-qa-results/mode.txt
  adb install --abi x86_64 qa-x86_64.apk
fi
python3 qa/android_smoke.py
ffprobe -v error -show_streams -show_format -of json android-qa-results/montage.mp4 | tee android-qa-results/montage-probe.json
ffmpeg -hide_banner -v error -i android-qa-results/montage.mp4 -f null -
python3 -c 'import json;d=json.load(open("android-qa-results/montage-probe.json"));assert any(s["codec_type"]=="video" for s in d["streams"]);assert 1<float(d["format"]["duration"])<=32;print("Decoded and verified montage duration",d["format"]["duration"])'
