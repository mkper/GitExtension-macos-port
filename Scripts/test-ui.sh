#!/bin/zsh
set -eu
cd "${0:A:h}/.."

platform="$(uname -m)"
case "$platform" in
    arm64|x86_64) ;;
    *) print -u2 "Неподдерживаемая архитектура macOS $platform"; exit 64 ;;
esac

output="$PWD/out/bin/$platform"
fixtures="$PWD/.tmp/ui-fixtures"
mkdir -p "$output" "$fixtures"
export TMPDIR="$PWD/.tmp/"
export CLANG_MODULE_CACHE_PATH="$PWD/.tmp/clang"
export TEST_RUNNER_GITCLIENT_TEST_GIT="$(xcrun --find git)"

staging="$(mktemp -d "$fixtures/TestResults.XXXXXX")"
trap 'rm -rf -- "$staging"' EXIT
mkdir -p "$staging/Results/Screenshots"
export TEST_RUNNER_GITCLIENT_TEST_ARTIFACTS="$staging/Results/Screenshots"
result="$staging/Results/GitClientUI.xcresult"

test_status=0
xcodebuild -project ./GitClient.xcodeproj -scheme GitClient -destination "platform=macOS,arch=$platform" \
    -derivedDataPath "$PWD/.tmp/ui-build" \
    -resultBundlePath "$result" -parallel-testing-enabled NO test "$@" || test_status=$?

if [[ -d "$result" ]]; then
    if [[ -e "$output/TestResults" ]]; then mv "$output/TestResults" "$staging/PreviousResults"; fi
    if ! mv "$staging/Results" "$output/TestResults"; then
        if [[ -e "$staging/PreviousResults" ]]; then mv "$staging/PreviousResults" "$output/TestResults"; fi
        exit 1
    fi
    print -r -- "XCResult: $output/TestResults/GitClientUI.xcresult"
    print -r -- "Screenshots: $output/TestResults/Screenshots"
fi
if (( test_status == 0 )); then
    swift -swift-version 6 ./Scripts/CheckLocalization.swift
fi
exit "$test_status"
