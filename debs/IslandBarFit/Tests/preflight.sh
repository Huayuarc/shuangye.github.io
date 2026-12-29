#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
THEOS=${THEOS:-/opt/theos}
SDK=${SDK:-$THEOS/sdks/iPhoneOS16.5.sdk}
CLANG=${CLANG:-clang}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
${CC:-cc} -std=c11 -Wall -Wextra -Werror -ISources Tests/HuayuarcIslandBarFitTests.c -lm -o "$temp/test"
"$temp/test"
"$THEOS/bin/logos.pl" Hooks/HuayuarcIslandBarFitMain.xm > "$temp/HuayuarcIslandBarFitMain.mm"
for arch in arm64 arm64e; do
    for scheme in ROOTLESS ROOTHIDE; do
        "$CLANG" -fsyntax-only -target "$arch-apple-ios15.0" -isysroot "$SDK" -fobjc-arc \
            -Wall -Wextra -Werror -IHeaders -ISources -isystem "$THEOS/vendor/include" \
            -F"$THEOS/vendor/lib" -D"THEOS_PACKAGE_SCHEME_$scheme" "$temp/HuayuarcIslandBarFitMain.mm"
        printf '%s / %s: syntax OK\n' "$arch" "$scheme"
    done
done
python3 -c 'import plistlib; f=plistlib.load(open("HuayuarcIslandBarFit.plist","rb")); assert f == {"Filter":{"Bundles":["com.apple.springboard"]}}; print("SpringBoard-only filter OK.")'
