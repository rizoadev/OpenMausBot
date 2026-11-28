#!/bin/bash
set -e
echo "=== Building OpenMausBot Android APK (maus.ikamai.com) ==="
echo ""

TOOLCHAIN_IMG="omb-android-toolchain:36"

# Pastikan web app sudah di-build
if [ ! -d "dist" ]; then
    echo "→ Building web app..."
    NODE_OPTIONS="--max-old-space-size=8192" pnpm build
fi

# Sync ke Android
echo "→ Syncing Capacitor..."
./node_modules/.bin/capacitor sync android

# Build image toolchain sekali (JDK21 + Android SDK 36; Capacitor 8 butuh Java 21)
if ! docker image inspect "$TOOLCHAIN_IMG" >/dev/null 2>&1; then
    echo "→ Building toolchain image (JDK21 + Android SDK 36)..."
    # Dockerfile punya konteks kosong (tanpa COPY): pakai dir temp biar ngga upload node_modules
    CTX="$(mktemp -d)"
    cp Dockerfile.android "$CTX/"
    docker build -f "$CTX/Dockerfile.android" -t "$TOOLCHAIN_IMG" "$CTX"
    rm -rf "$CTX"
fi

# Build APK dengan Docker; cache gradle persist di volume biar rebuild cepat
echo "→ Building APK via Docker..."
mkdir -p release
docker run --rm \
    -v "$(pwd)":/workspace \
    -w /workspace/android \
    -v omb-gradle-cache:/root/.gradle \
    -e ANDROID_HOME=/opt/android-sdk \
    "$TOOLCHAIN_IMG" \
    ./gradlew --no-daemon assembleDebug 2>&1 | tail -25

# Copy APK dengan nama beda biar gak bentrok sama build default
APK="$(pwd)/android/app/build/outputs/apk/debug/app-debug.apk"
if [ -f "$APK" ]; then
    cp "$APK" "$(pwd)/release/maus-ikamai.apk"
    echo "✅ APK berhasil dibuat!"
    ls -lh "$(pwd)/release/maus-ikamai.apk"
else
    echo "❌ APK tidak ditemukan"
    exit 1
fi
