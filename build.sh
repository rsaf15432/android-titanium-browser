#!/bin/bash
set -e
source common.sh
set_keys

git config --global user.name "ToksDesk Builder"
git config --global user.email "builder@toksdesk.local"

git -C vanadium fetch --tags --force
export VERSION=$(git -C vanadium describe --tags --abbrev=0 2>/dev/null | grep -m1 -o '^[0-9]\+\(\.[0-9]\+\)\{3\}')
if [ -z "$VERSION" ]; then
    export VERSION=$(git -C vanadium tag --sort=-v:refname | grep -m1 -o '^[0-9]\+\(\.[0-9]\+\)\{3\}')
fi
echo "Detected Chromium VERSION: $VERSION"
if [ -z "$VERSION" ]; then
    echo "ERROR: Could not detect Chromium version!"
    exit 1
fi

export CHROMIUM_SOURCE=https://chromium.googlesource.com/chromium/src.git
export DEBIAN_FRONTEND=noninteractive
sudo apt-get update
sudo apt-get install -y sudo lsb-release file nano git curl python3 python3-pillow imagemagick librsvg2-bin ccache
sudo dpkg --add-architecture i386; sudo apt-get update; sudo apt-get install -y libgcc-s1:i386

export CCACHE_DIR="$HOME/.ccache"
ccache -M 9G

git clone --depth 1 https://chromium.googlesource.com/chromium/tools/depot_tools.git
export PATH="$PWD/depot_tools:$PATH"
mkdir -p chromium/src/out/Default; cd chromium/src
git init
git remote add origin $CHROMIUM_SOURCE
git fetch --depth 1 $CHROMIUM_SOURCE +refs/tags/$VERSION:chromium_$VERSION
git checkout $VERSION
cp $SCRIPT_DIR/.gclient ../.gclient

rm -rf $SCRIPT_DIR/vanadium/patches/*trichrome-{apk-build-targets,browser-apk-targets}.patch
rm -rf $SCRIPT_DIR/vanadium/patches/*{detailed,supported}-language*.patch
rm -rf $SCRIPT_DIR/vanadium/patches/*javascript-optimizer-{site-setting,settings-UI}.patch
rm -rf $SCRIPT_DIR/vanadium/patches/*component-updates.patch
rm -rf $SCRIPT_DIR/vanadium/patches/*{pdf,PDF,for-content-public,toolbar-button,configs-from-config-app,config-app-parsing,new-tab-card,predictive-back}*.patch
replace "$SCRIPT_DIR/vanadium/patches" "VANADIUM" "TITANIUM"
replace "$SCRIPT_DIR/vanadium/patches" "Vanadium" "Titanium"
replace "$SCRIPT_DIR/vanadium/patches" "vanadium" "titanium"
git am --whitespace=nowarn --keep-non-patch $SCRIPT_DIR/vanadium/patches/*.patch

gclient sync -D --no-history --nohooks
gclient runhooks
./build/install-build-deps.sh --no-prompt

set +e
source $SCRIPT_DIR/patch.sh
find chrome/android/java/res_titanium_base chrome/browser/ui/android/strings -type f \( -name "*.xml" -o -name "*.grd" \) -exec sed -i 's/Titanium/ToksDesk/g' {} + 2>/dev/null || true
set -e

cp $SCRIPT_DIR/args.gn out/Default/args.gn
sed -i -E '/^[[:space:]]*(cc_wrapper|symbol_level|blink_symbol_level|v8_symbol_level|use_thin_lto|chrome_pgo_phase|target_cpu)[[:space:]]*=/d' out/Default/args.gn
echo "" >> out/Default/args.gn
cat << 'EOF' >> out/Default/args.gn
cc_wrapper = "ccache"
symbol_level = 0
blink_symbol_level = 0
v8_symbol_level = 0
use_thin_lto = false
chrome_pgo_phase = 0
target_cpu = "arm64"
EOF

gn gen out/Default
mkdir -p out/tmp out/release

autoninja -C out/Default chrome_public_apk
ccache -s
mv $(find out/Default/apks -name 'Chrome*.apk') out/tmp/ToksDesk-$VERSION-arm64-v8a.apk

export PATH=$PWD/third_party/jdk/current/bin/:$PATH
export ANDROID_HOME=$PWD/third_party/android_sdk/public
sign_apk out/tmp/ToksDesk-$VERSION-arm64-v8a.apk out/release/ToksDesk-$VERSION-arm64-v8a.apk
rm -rf $SCRIPT_DIR/keys
