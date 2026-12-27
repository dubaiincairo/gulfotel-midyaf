#!/bin/sh
# The two libraries of the video meetings, fetched from npm and Google and checked against known fingerprints (not kept in git: 10 MB).
# Run it in this folder on the server after an upload. background.js is built once and is in git: see build-background.md.
set -eu
cd "$(dirname "$0")"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
get() { curl -fsSL -m 120 -o "$T/f" "$1"; echo "$2  $T/f" | sha256sum -c - >/dev/null; }
get https://registry.npmjs.org/livekit-client/-/livekit-client-2.26.3.tgz b6a855c72ebdb865d02c50f7d82ade5df1515ad31dc3039f5cc425860ae936c9
tar xzf "$T/f" -C "$T" package/dist/livekit-client.umd.js; sed '/^\/\/# sourceMappingURL/d' "$T/package/dist/livekit-client.umd.js" > livekit-client.umd.js
get https://registry.npmjs.org/@mediapipe/tasks-vision/-/tasks-vision-0.10.14.tgz 3122ba7a70d414ffbb3a1bd194c370594a1bf1c90e467c375a5b8bd25be2c004
mkdir -p wasm; tar xzf "$T/f" -C "$T" package/wasm; cp "$T"/package/wasm/vision_wasm_* wasm/
get https://storage.googleapis.com/mediapipe-models/image_segmenter/selfie_segmenter/float16/1/selfie_segmenter.tflite 191ac9529ae506ee0beefa6b2c945a172dab9d07d1e802a290a4e4038226658b
cp "$T/f" selfie_segmenter.tflite; chmod -R a+rX .; ls -la . wasm
