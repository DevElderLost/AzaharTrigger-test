#!/bin/bash -ex

# Builds an "anylinux" AppImage (sharun + uruntime, bundles glibc so it runs on
# any distro) for Linux aarch64. Intended to run inside an Arch Linux (ARM)
# container on an arm64 runner, see the `linux-aarch64-anylinux` job in
# .github/workflows/build.yml.

export ARCH="$(uname -m)"
OUTPUT_NAME="azahar-anylinux-${ARCH}.AppImage"

if [ "$GITHUB_REF_TYPE" == "tag" ]; then
    export EXTRA_CMAKE_FLAGS=(-DENABLE_QT_UPDATE_CHECKER=ON)
else
    export EXTRA_CMAKE_FLAGS=()
fi

# --- Build ------------------------------------------------------------------

mkdir -p build
cd build
# - USE_SYSTEM_QT: the bundled (downloaded) Qt is not available for aarch64.
# - CMAKE_CXX_SCAN_FOR_MODULES=OFF + GCC: with clang on Arch, CMake tries to
#   synthesize the C++ `std` module (bits/std.cc) and fails at generate time.
# - ENABLE_FFMPEG=OFF: the build requires exactly FFmpeg 7.x, rolling distros
#   ship a different major version.
cmake .. -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_C_COMPILER=gcc \
    -DCMAKE_CXX_COMPILER=g++ \
    -DCMAKE_CXX_SCAN_FOR_MODULES=OFF \
    -DCMAKE_C_COMPILER_LAUNCHER=ccache \
    -DCMAKE_CXX_COMPILER_LAUNCHER=ccache \
    -DUSE_SYSTEM_QT=ON \
    -DENABLE_FFMPEG=OFF \
    -DENABLE_QT_TRANSLATION=ON \
    -DENABLE_ROOM_STANDALONE=OFF \
    -DENABLE_TESTS=OFF \
    -DUSE_DISCORD_PRESENCE=ON \
    -DCITRA_WARNINGS_AS_ERRORS=OFF \
    "${EXTRA_CMAKE_FLAGS[@]}"
ninja
strip -s bin/Release/azahar
ninja install
ccache -s -v || ccache -s
cd ..

# --- Package (anylinux AppImage) ---------------------------------------------

if [ -f GIT-TAG ]; then
    export VERSION="$(cat GIT-TAG)"
else
    export VERSION="dev"
fi

export ICON=/usr/share/icons/hicolor/512x512/apps/org.azahar_emu.Azahar.png
export DESKTOP=/usr/share/applications/org.azahar_emu.Azahar.desktop
export OUTPATH="$PWD/artifacts"
export OUTNAME="$OUTPUT_NAME"
export DEPLOY_QT=1
export DEPLOY_OPENGL=1
export DEPLOY_VULKAN=1
export DEPLOY_SDL=1
export DEPLOY_PIPEWIRE=1
# Stock Arch mesa's libgallium links libLLVM (llvmpipe); quick-sharun aborts on
# that unless told otherwise. Accept the larger AppImage.
export I_WANT_FAT_APPIMAGE=1

mkdir -p "$OUTPATH"

wget --retry-connrefused --tries=30 \
    "https://raw.githubusercontent.com/pkgforge-dev/Anylinux-AppImages/refs/heads/main/useful-tools/quick-sharun.sh" \
    -O ./quick-sharun
chmod +x ./quick-sharun

# Bundle the binary together with all of its libraries (including glibc) and
# the Qt/Mesa/Vulkan plugins, then turn the result into an AppImage.
./quick-sharun /usr/bin/azahar
./quick-sharun --make-appimage

# Normalise the output name in case the tool picked a different one.
if [ ! -f "$OUTPATH/$OUTPUT_NAME" ]; then
    GENERATED="$(find "$OUTPATH" -maxdepth 1 -name '*.AppImage' | head -n1)"
    [ -n "$GENERATED" ] && mv "$GENERATED" "$OUTPATH/$OUTPUT_NAME"
fi
ls -lh "$OUTPATH"
