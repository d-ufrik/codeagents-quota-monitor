#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Generates a crisp macOS AppIcon.icns and 1024px preview PNG for codeagents-quota-monitor.
func drawIcon(size: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
        guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let s = size / 1024.0
        ctx.scaleBy(x: s, y: s)

        // macOS squircle inset (standard 100px margin around 1024px canvas)
        let iconRect = CGRect(x: 96, y: 96, width: 832, height: 832)
        let squircle = CGPath(roundedRect: iconRect, cornerWidth: 186, cornerHeight: 186, transform: nil)

        // Subtle outer drop shadow
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: NSColor.black.withAlphaComponent(0.45).cgColor)
        ctx.setFillColor(NSColor(calibratedRed: 0.06, green: 0.075, blue: 0.105, alpha: 1.0).cgColor)
        ctx.addPath(squircle)
        ctx.fillPath()
        ctx.restoreGState()

        // Clip inside squircle for background gradients + glow
        ctx.saveGState()
        ctx.addPath(squircle)
        ctx.clip()

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bgColors = [
            NSColor(calibratedRed: 0.11, green: 0.135, blue: 0.19, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.055, green: 0.065, blue: 0.095, alpha: 1.0).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0, 1]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 512, y: 928),
                end: CGPoint(x: 512, y: 96),
                options: []
            )
        }

        // Top-right cyan ambient radial glow
        let cyanGlowColors = [
            NSColor(calibratedRed: 0.09, green: 0.78, blue: 0.88, alpha: 0.30).cgColor,
            NSColor(calibratedRed: 0.09, green: 0.78, blue: 0.88, alpha: 0.0).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: cyanGlowColors, locations: [0, 1]) {
            ctx.drawRadialGradient(
                grad,
                startCenter: CGPoint(x: 780, y: 800),
                startRadius: 0,
                endCenter: CGPoint(x: 780, y: 800),
                endRadius: 520,
                options: []
            )
        }

        // Bottom-left violet ambient radial glow
        let violetGlowColors = [
            NSColor(calibratedRed: 0.54, green: 0.48, blue: 1.0, alpha: 0.26).cgColor,
            NSColor(calibratedRed: 0.54, green: 0.48, blue: 1.0, alpha: 0.0).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: violetGlowColors, locations: [0, 1]) {
            ctx.drawRadialGradient(
                grad,
                startCenter: CGPoint(x: 240, y: 210),
                startRadius: 0,
                endCenter: CGPoint(x: 240, y: 210),
                endRadius: 480,
                options: []
            )
        }

        // Inner gauge frame (echoes the Single Icon 2x2 matrix emblem)
        let gaugeRect = CGRect(x: 216, y: 288, width: 592, height: 448)
        let gaugePath = CGPath(roundedRect: gaugeRect, cornerWidth: 84, cornerHeight: 84, transform: nil)
        ctx.setFillColor(NSColor(calibratedRed: 0.05, green: 0.06, blue: 0.085, alpha: 0.72).cgColor)
        ctx.addPath(gaugePath)
        ctx.fillPath()

        ctx.setStrokeColor(NSColor(calibratedRed: 0.09, green: 0.78, blue: 0.88, alpha: 0.70).cgColor)
        ctx.setLineWidth(18)
        ctx.addPath(gaugePath)
        ctx.strokePath()

        // Vertical center divider (5h left | 7d right)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
        ctx.setLineWidth(10)
        ctx.move(to: CGPoint(x: 512, y: 342))
        ctx.addLine(to: CGPoint(x: 512, y: 682))
        ctx.strokePath()

        func drawBar(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, fillFrac: CGFloat, c1: NSColor, c2: NSColor) {
            let track = CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: h / 2, cornerHeight: h / 2, transform: nil)
            ctx.setFillColor(NSColor.white.withAlphaComponent(0.11).cgColor)
            ctx.addPath(track)
            ctx.fillPath()

            let fw = max(h, w * fillFrac)
            let fillRect = CGRect(x: x, y: y, width: fw, height: h)
            let fillPath = CGPath(roundedRect: fillRect, cornerWidth: h / 2, cornerHeight: h / 2, transform: nil)
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 24, color: c1.withAlphaComponent(0.55).cgColor)
            ctx.addPath(fillPath)
            ctx.clip()
            let gColors = [c1.cgColor, c2.cgColor] as CFArray
            if let g = CGGradient(colorsSpace: colorSpace, colors: gColors, locations: [0, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: x, y: y), end: CGPoint(x: x + fw, y: y), options: [])
            }
            ctx.restoreGState()
        }

        let cyan1 = NSColor(calibratedRed: 0.09, green: 0.78, blue: 0.88, alpha: 1.0)
        let cyan2 = NSColor(calibratedRed: 0.32, green: 0.89, blue: 0.96, alpha: 1.0)
        let violet1 = NSColor(calibratedRed: 0.45, green: 0.37, blue: 0.92, alpha: 1.0)
        let violet2 = NSColor(calibratedRed: 0.62, green: 0.55, blue: 1.0, alpha: 1.0)
        let green1 = NSColor(calibratedRed: 0.14, green: 0.76, blue: 0.44, alpha: 1.0)
        let green2 = NSColor(calibratedRed: 0.24, green: 0.88, blue: 0.54, alpha: 1.0)

        let barW: CGFloat = 204
        let barH: CGFloat = 94

        // Row 1 (top): Antigravity 5h (cyan, 58%) | 7d (violet, 84%)
        drawBar(x: 274, y: 552, w: barW, h: barH, fillFrac: 0.58, c1: cyan1, c2: cyan2)
        drawBar(x: 546, y: 552, w: barW, h: barH, fillFrac: 0.84, c1: violet1, c2: violet2)

        // Row 2 (bottom): Codex 5h (emerald, 96%) | 7d (emerald, 92%)
        drawBar(x: 274, y: 378, w: barW, h: barH, fillFrac: 0.96, c1: green1, c2: green2)
        drawBar(x: 546, y: 378, w: barW, h: barH, fillFrac: 0.92, c1: green1, c2: green2)

        ctx.restoreGState()

        // Crisp rim highlight on squircle
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
        ctx.setLineWidth(8)
        ctx.addPath(squircle)
        ctx.strokePath()

        return true
    }
    return img
}

func savePNG(_ image: NSImage, pixels: Int, to url: URL) throws {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pixels, height: pixels)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()

    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 1)
    }
    try data.write(to: url)
}

let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-resources-dir>\n", stderr)
    exit(1)
}

let outDir = URL(fileURLWithPath: args[1])
let iconsetDir = outDir.appendingPathComponent("AppIcon.iconset")
let fm = FileManager.default
try? fm.removeItem(at: iconsetDir)
try fm.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

let master = drawIcon(size: 1024)
let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in specs {
    try savePNG(master, pixels: px, to: iconsetDir.appendingPathComponent(filename))
}

let icnsURL = outDir.appendingPathComponent("AppIcon.icns")
let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsURL.path]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0 else {
    fputs("iconutil failed\n", stderr)
    exit(1)
}

// Keep a 512px preview PNG in /tmp for visual inspection and remove temporary iconset
try savePNG(master, pixels: 512, to: URL(fileURLWithPath: "/tmp/codeagents-appicon-preview.png"))
try? fm.removeItem(at: iconsetDir)
print("Generated \(icnsURL.path)")
