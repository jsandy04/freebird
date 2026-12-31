#!/bin/sh
# Builds "Freebird.app" and the zip people download. Needs only Apple's Command Line Tools.
set -eu
cd "$(dirname "$0")/.."
VERSION=$(cat VERSION)
OUT=build; APP="$OUT/Freebird.app"; ID=uk.jsandy.freebird
swift build -c release --product Freebird
rm -rf "$OUT"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Freebird "$APP/Contents/MacOS/Freebird"
strip -S -x "$APP/Contents/MacOS/Freebird"      # leaves out folder names from the Mac it was built on
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Freebird</string>
<key>CFBundleDisplayName</key><string>Freebird</string>
<key>CFBundleIdentifier</key><string>$ID</string>
<key>CFBundleExecutable</key><string>Freebird</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSMicrophoneUsageDescription</key><string>So you can talk to it. What you say goes to your ChatGPT so it understands you.</string>
<key>NSDesktopFolderUsageDescription</key><string>So it can find and tidy files on your Desktop when you ask.</string>
<key>NSDocumentsFolderUsageDescription</key><string>So it can find and tidy your documents when you ask.</string>
<key>NSDownloadsFolderUsageDescription</key><string>So it can find and tidy your downloads when you ask.</string>
<key>NSSpeechRecognitionUsageDescription</key><string>So it understands what you say. This happens on this Mac.</string>
</dict></plist>
P
# No paid Apple signature yet. The fixed identity lets macOS remember the microphone permission across updates.
codesign --force --sign - --identifier "$ID" --requirements "=designated => identifier \"$ID\"" "$APP"
codesign --verify --strict "$APP"
(cd "$OUT" && ditto -c -k --keepParent "Freebird.app" Freebird.zip && shasum -a 256 Freebird.zip > SHA256SUMS)
swift scripts/sign.swift "$VERSION" "$OUT/Freebird.zip"        # without this, nobody's Freebird will accept it as an update
echo "Built $APP and $OUT/Freebird.zip ($VERSION)"
