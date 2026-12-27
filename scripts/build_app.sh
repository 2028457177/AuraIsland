#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="AuraIsland"
BUNDLE_ID="com.auraisland.macos"
VERSION="1.0.0"
BUILD_NUMBER="100"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "▸ Building ${APP_NAME} v${VERSION} (release)..."
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/${APP_NAME}"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: Built binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "▸ Assembling ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/${APP_NAME}"
chmod +x "$MACOS_DIR/${APP_NAME}"

# Generate Midnight Rose flagship procedural AppIcon.icns using Swift + iconutil
ICONSET_DIR="$DIST_DIR/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

if command -v iconutil >/dev/null 2>&1; then
    echo "▸ Generating Liquid Titanium flagship AppIcon.icns..."
    swift - "$ICONSET_DIR" <<'SWIFT'
import AppKit
import Foundation

let iconsetPath = CommandLine.arguments[1]
let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

func renderIcon(pixelSize: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let rect = NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize)
    let s = CGFloat(pixelSize)

    // Deep obsidian titanium squircle background
    let inset = s * 0.08
    let bgRect = rect.insetBy(dx: inset, dy: inset)
    let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: s * 0.225, yRadius: s * 0.225)

    let bgGrad = NSGradient(colors: [
        NSColor(calibratedRed: 0.095, green: 0.110, blue: 0.145, alpha: 1.0),
        NSColor(calibratedRed: 0.045, green: 0.052, blue: 0.072, alpha: 1.0),
        NSColor(calibratedRed: 0.022, green: 0.025, blue: 0.036, alpha: 1.0)
    ])
    bgGrad?.draw(in: bgPath, angle: -65)

    // Subtle cool silver-ice optical refraction behind the island emblem
    NSGraphicsContext.current?.cgContext.saveGState()
    bgPath.addClip()
    if let silverAura = NSGradient(colors: [
        NSColor(calibratedRed: 0.58, green: 0.77, blue: 0.99, alpha: 0.28),
        NSColor(calibratedRed: 0.88, green: 0.92, blue: 0.98, alpha: 0.12),
        NSColor.clear
    ]) {
        silverAura.draw(
            in: NSRect(x: s * 0.08, y: s * 0.22, width: s * 0.84, height: s * 0.58),
            relativeCenterPosition: NSPoint(x: 0.0, y: 0.06)
        )
    }
    NSGraphicsContext.current?.cgContext.restoreGState()

    // Crisp platinum optical hairline border on squircle
    NSColor(calibratedRed: 0.92, green: 0.95, blue: 1.0, alpha: 0.24).setStroke()
    bgPath.lineWidth = max(1.0, s * 0.012)
    bgPath.stroke()

    // Pure black hardware-fused Dynamic Island pill
    let pillW = s * 0.64
    let pillH = s * 0.245
    let pillRect = NSRect(
        x: (s - pillW) / 2,
        y: (s - pillH) / 2,
        width: pillW,
        height: pillH
    )
    let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: pillH / 2, yRadius: pillH / 2)
    NSColor(calibratedRed: 0.0, green: 0.0, blue: 0.0, alpha: 1.0).setFill()
    pillPath.fill()

    // Titanium specular rim on the island pill
    NSColor(calibratedRed: 0.88, green: 0.93, blue: 1.0, alpha: 0.34).setStroke()
    pillPath.lineWidth = max(1.0, s * 0.011)
    pillPath.stroke()

    // Left luminous platinum-ice jewel orb
    let dotR = pillH * 0.27
    let dotRect = NSRect(
        x: pillRect.minX + pillH * 0.28,
        y: pillRect.midY - dotR,
        width: dotR * 2,
        height: dotR * 2
    )
    let dotPath = NSBezierPath(ovalIn: dotRect)
    let dotGrad = NSGradient(colors: [
        NSColor(calibratedRed: 0.98, green: 0.99, blue: 1.0, alpha: 1.0),
        NSColor(calibratedRed: 0.58, green: 0.77, blue: 0.99, alpha: 1.0),
        NSColor(calibratedRed: 0.38, green: 0.52, blue: 0.72, alpha: 1.0)
    ])
    dotGrad?.draw(in: dotPath, angle: -45)

    // Right miniature titanium-ice waveform bars
    let barHeights: [CGFloat] = [0.28, 0.54, 0.36, 0.48]
    let barW = max(1.2, pillH * 0.085)
    let gap = max(1.0, pillH * 0.075)
    let totalBarsW = CGFloat(barHeights.count) * barW + CGFloat(barHeights.count - 1) * gap
    let startX = pillRect.maxX - pillH * 0.30 - totalBarsW
    for (idx, hRatio) in barHeights.enumerated() {
        let bh = pillH * hRatio
        let bx = startX + CGFloat(idx) * (barW + gap)
        let by = pillRect.midY - bh / 2
        let barPath = NSBezierPath(
            roundedRect: NSRect(x: bx, y: by, width: barW, height: bh),
            xRadius: barW / 2,
            yRadius: barW / 2
        )
        let barColor = idx % 2 == 1
            ? NSColor(calibratedRed: 0.96, green: 0.98, blue: 1.0, alpha: 0.95)
            : NSColor(calibratedRed: 0.58, green: 0.77, blue: 0.99, alpha: 0.92)
        barColor.setFill()
        barPath.fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for (px, filename) in sizes {
    if let data = renderIcon(pixelSize: px) {
        let url = URL(fileURLWithPath: iconsetPath).appendingPathComponent(filename)
        try? data.write(to: url)
    }
}
SWIFT
    iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns" || true
fi
rm -rf "$ICONSET_DIR"

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSAudioCaptureUsageDescription</key>
    <string>AuraIsland 在本机分析播放器的音频以显示实时波形，不录制或上传音频。</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>AuraIsland 需要控制并同步 Apple Music、Spotify 等音乐播放器的曲目信息与播放状态。</string>
</dict>
</plist>
PLIST

# Seal the audio permission description into the local app bundle.
codesign --force --sign - "$APP_BUNDLE"

echo "▸ Done! AuraIsland v${VERSION} bundle created at: ${APP_BUNDLE}"
echo "  Run with: open \"${APP_BUNDLE}\""
