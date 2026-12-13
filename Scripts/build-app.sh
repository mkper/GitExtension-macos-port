#!/bin/zsh
set -eu
cd "${0:A:h}/.."

type="${1:-universal}"
case "$type" in
    arm64|x86_64|universal) ;;
    *) print -u2 "Использование: $0 [arm64|x86_64|universal]"; exit 64 ;;
esac
if (( $# > 1 )); then
    print -u2 "Использование: $0 [arm64|x86_64|universal]"
    exit 64
fi

output="./out/bin/$type"
mkdir -p ./.tmp "$output"
export TMPDIR="$PWD/.tmp/"
export CLANG_MODULE_CACHE_PATH="$PWD/.tmp/clang"
build_flags=(--disable-sandbox --cache-path ./.tmp/swiftpm --config-path ./.tmp/swiftpm-config
             --security-path ./.tmp/swiftpm-security -c release -debug-info-format none)
architectures=("$type")
if [[ "$type" == universal ]]; then architectures=(arm64 x86_64); fi

typeset -A products
for arch in "${architectures[@]}"; do
    triple="$arch-apple-macosx26.0"
    scratch="./.tmp/release-$arch"
    swift build "${build_flags[@]}" --scratch-path "$scratch" --triple "$triple"
    products[$arch]="$(swift build "${build_flags[@]}" --scratch-path "$scratch" --triple "$triple" --show-bin-path)"
done

name="Git для macOS"
app="$output/$name.app"
staging="$(mktemp -d ./.tmp/app-build.XXXXXX)"
trap 'rm -rf -- "$staging"' EXIT
bundle="$staging/$name.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
swift ./Scripts/RenderIcon.swift "$bundle/Contents/Resources/AppIcon.icns"
for executable in GitClient GitEditor; do
    slices=()
    for arch in "${architectures[@]}"; do slices+=("${products[$arch]}/$executable"); done
    if [[ "$type" == universal ]]; then
        lipo -create "${slices[@]}" -output "$bundle/Contents/MacOS/$executable"
    else
        cp "${slices[1]}" "$bundle/Contents/MacOS/$executable"
    fi
    binary_archs="$(lipo -archs "$bundle/Contents/MacOS/$executable")"
    case "$type:$binary_archs" in
        arm64:arm64|x86_64:x86_64|universal:"arm64 x86_64"|universal:"x86_64 arm64") ;;
        *) print -u2 "Неверная архитектура $executable: $binary_archs"; exit 1 ;;
    esac
done
cp ./Scripts/Info.plist "$bundle/Contents/Info.plist"
for localization in ./Sources/GitClient/Resources/*.lproj; do
    ditto "$localization" "$bundle/Contents/Resources/${localization:t}"
done
signing_identity="${GITCLIENT_SIGN_IDENTITY:--}"
sign_flags=(--force --sign "$signing_identity")
if [[ "$signing_identity" != "-" ]]; then sign_flags+=(--options runtime --timestamp); fi
codesign "${sign_flags[@]}" "$bundle/Contents/MacOS/GitEditor"
codesign "${sign_flags[@]}" "$bundle"
codesign --verify --deep --strict --all-architectures "$bundle"
if [[ -e "$app" ]]; then mv "$app" "$staging/Previous.app"; fi
if ! mv "$bundle" "$app"; then
    if [[ -e "$staging/Previous.app" ]]; then mv "$staging/Previous.app" "$app"; fi
    exit 1
fi
print -r -- "$app"
