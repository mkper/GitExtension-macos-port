#!/bin/zsh
set -euo pipefail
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

./Scripts/build-app.sh "$type"

output="$PWD/out/bin/$type"
app="$output/Git для macOS.app"
staging="$(mktemp -d "$PWD/.tmp/dmg-build.XXXXXX")"
mountpoint="$staging/mount"
mounted=0
cleanup() {
    if (( mounted )); then
        hdiutil detach "$mountpoint" >/dev/null || return
    fi
    rm -rf -- "$staging"
}
trap cleanup EXIT

mkdir -p "$staging/distribution" "$mountpoint"
ditto "$app" "$staging/distribution/${app:t}"
ln -s /Applications "$staging/distribution/Applications"
image="$staging/GitClient-$type.dmg"
hdiutil create -srcfolder "$staging/distribution" \
    -volname "Git для macOS ($type)" -format UDZO "$image"
hdiutil verify "$image"
hdiutil attach -readonly -nobrowse -mountpoint "$mountpoint" "$image"
mounted=1
codesign --verify --deep --strict --all-architectures "$mountpoint/${app:t}"
[[ -L "$mountpoint/Applications" && "$(readlink "$mountpoint/Applications")" == /Applications ]]
for executable in GitClient GitEditor; do
    binary_archs="$(lipo -archs "$mountpoint/${app:t}/Contents/MacOS/$executable")"
    case "$type:$binary_archs" in
        arm64:arm64|x86_64:x86_64|universal:"arm64 x86_64"|universal:"x86_64 arm64") ;;
        *) print -u2 "Неверная архитектура $executable: $binary_archs"; exit 1 ;;
    esac
done
hdiutil detach "$mountpoint"
mounted=0
mv -f "$image" "$output/${image:t}"
print -r -- "$output/${image:t}"
