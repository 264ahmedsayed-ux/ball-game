#!/usr/bin/env bash
# CI only: installs Godot, and with "android" also the export templates and the Gradle project.
set -euo pipefail
cd "$RUNNER_TEMP"
fetch() {
	curl -fsSL --retry 3 -o "$1" "$GODOT_RELEASE/$1"
	grep "  $1\$" SHA512-SUMS.txt | sha512sum -c -
}
curl -fsSL --retry 3 -o SHA512-SUMS.txt "$GODOT_RELEASE/SHA512-SUMS.txt"
fetch "${GODOT_NAME}_linux.x86_64.zip"
unzip -q "${GODOT_NAME}_linux.x86_64.zip"
sudo install "${GODOT_NAME}_linux.x86_64" /usr/local/bin/godot
[ "${1:-}" = android ] || exit 0

fetch "${GODOT_NAME}_export_templates.tpz"
templates="$HOME/.local/share/godot/export_templates/4.8.stable"
mkdir -p "$templates"
unzip -qj "${GODOT_NAME}_export_templates.tpz" 'templates/android_*' templates/version.txt -d "$templates"
rm "${GODOT_NAME}_export_templates.tpz"

mkdir -p "$GITHUB_WORKSPACE/android/build"
unzip -q "$templates/android_source.zip" -d "$GITHUB_WORKSPACE/android/build"
touch "$GITHUB_WORKSPACE/android/build/.gdignore"
echo "4.8.stable" > "$GITHUB_WORKSPACE/android/.build_version"
chmod +x "$GITHUB_WORKSPACE/android/build/gradlew"

mkdir -p "$HOME/.config/godot"
cat > "$HOME/.config/godot/editor_settings-4.8.tres" <<SETTINGS
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$ANDROID_HOME"
SETTINGS
