#!/bin/sh
set -eu

repo_root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
test_dir=$(mktemp -d "${TMPDIR:-/tmp}/smartify-phone-alarm.XXXXXX")
trap 'rm -rf "$test_dir"' EXIT
target="$test_dir/Sources/PhoneAlarmChecks"
mkdir -p "$target"
ln -s "$repo_root/apps/ios/Smartify" "$test_dir/Smartify"
ln -s "$repo_root/apps/ios/Smartify/App/BraceletTransport.swift" "$target/"
ln -s "$repo_root/apps/ios/Smartify/App/BraceletStore.swift" "$target/"
ln -s "$repo_root/apps/ios/phone_alarm_sync.swift" "$target/"

cat > "$test_dir/Package.swift" <<'SWIFT'
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PhoneAlarmChecks",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "Smartify")],
    targets: [.executableTarget(
        name: "PhoneAlarmChecks",
        dependencies: [.product(name: "SmartifyCore", package: "Smartify")]
    )]
)
SWIFT
swift run --package-path "$test_dir" PhoneAlarmChecks
