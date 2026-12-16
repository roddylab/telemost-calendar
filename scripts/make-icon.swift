#!/usr/bin/env swift
// Рисует иконку приложения и картинки для DMG и README.
// Запуск из корня репозитория: swift scripts/make-icon.swift
// Результат: App/Resources/Assets.xcassets/AppIcon.appiconset/*, docs/icon.png,
// scripts/dmg/VolumeIcon.icns, scripts/dmg/background.tiff.

import AppKit
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// Draws the icon on a 1024-point canvas scaled to `size` pixels.
/// Flat style in the app's own palette: a white video camera on deep navy says "video meetings",
/// the red arch bridge inside it stands for "most" in "Telemost".
func drawIcon(size: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)

    let navy = color(0x1C2554)
    let red = color(0xF2362F)
    let white = NSColor.white

    // Body: the macOS icon grid leaves 100 points around an 824-point rounded square.
    let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
    shadow.shadowBlurRadius = 20
    shadow.shadowOffset = NSSize(width: 0, height: -8)
    shadow.set()
    navy.setFill()
    body.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Camera body.
    white.setFill()
    let camera = NSRect(x: 190, y: 318, width: 474, height: 388)
    NSBezierPath(roundedRect: camera, xRadius: 100, yRadius: 100).fill()

    // Camera lens hood: a trapezoid with rounded corners.
    let hood = NSBezierPath()
    hood.move(to: NSPoint(x: 700, y: 446))
    hood.line(to: NSPoint(x: 820, y: 368))
    hood.line(to: NSPoint(x: 820, y: 656))
    hood.line(to: NSPoint(x: 700, y: 578))
    hood.close()
    hood.lineJoinStyle = .round
    hood.lineWidth = 56
    white.setStroke()
    hood.stroke()
    hood.fill()

    // Red arch bridge inside the camera body.
    let center = NSPoint(x: 427, y: 468)
    let radius: CGFloat = 150
    let stroke: CGFloat = 40

    let hangers = NSBezierPath()
    hangers.lineWidth = 22
    for x in [355.0, 427.0, 499.0] {
        let dx = x - center.x
        let inner = center.y + sqrt(pow(radius - stroke / 2, 2) - dx * dx)
        hangers.move(to: NSPoint(x: x, y: 470))
        hangers.line(to: NSPoint(x: x, y: inner + 4))
    }
    red.setStroke()
    hangers.stroke()

    let arch = NSBezierPath()
    arch.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 180)
    arch.lineWidth = stroke
    arch.lineCapStyle = .round
    arch.stroke()

    red.setFill()
    NSBezierPath(roundedRect: NSRect(x: 252, y: 444, width: 350, height: 46), xRadius: 23, yRadius: 23).fill()
    for x in [296.0, 526.0] {
        NSBezierPath(roundedRect: NSRect(x: x, y: 380, width: 32, height: 90), xRadius: 16, yRadius: 16).fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func writePNG(_ rep: NSBitmapImageRep, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try rep.representation(using: .png, properties: [:])!.write(to: url)
}

// App icon set.
let iconSet = root.appendingPathComponent("App/Resources/Assets.xcassets/AppIcon.appiconset")
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try writePNG(drawIcon(size: pixels), to: iconSet.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: iconSet.appendingPathComponent("Contents.json"))

// README icon.
try writePNG(drawIcon(size: 256), to: root.appendingPathComponent("docs/icon.png"))

// Volume icon for the DMG.
let dmgDir = root.appendingPathComponent("scripts/dmg")
let iconsetDir = FileManager.default.temporaryDirectory.appendingPathComponent("VolumeIcon.iconset")
try? FileManager.default.removeItem(at: iconsetDir)
for points in [16, 32, 128, 256, 512] {
    try writePNG(drawIcon(size: points), to: iconsetDir.appendingPathComponent("icon_\(points)x\(points).png"))
    try writePNG(drawIcon(size: points * 2), to: iconsetDir.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
try FileManager.default.createDirectory(at: dmgDir, withIntermediateDirectories: true)
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconsetDir.path, "-o", dmgDir.appendingPathComponent("VolumeIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()

// DMG window background, 660x400 points, at 1x and 2x.
func drawBackground(scale: Int) -> NSBitmapImageRep {
    let width = 660 * scale, height = 400 * scale
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: 660, height: 400)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGradient(colors: [color(0xFFFFFF), color(0xF1F2F7)])!.draw(in: NSRect(x: 0, y: 0, width: 660, height: 400), angle: -90)

    // Arrow between the app (x=170) and Applications (x=490), icon centers at y=200 from the top.
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 262, y: 200))
    arrow.line(to: NSPoint(x: 386, y: 200))
    arrow.lineWidth = 6
    arrow.lineCapStyle = .round
    color(0xF2362F, 0.85).setStroke()
    arrow.stroke()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: 400, y: 200))
    head.line(to: NSPoint(x: 378, y: 216))
    head.line(to: NSPoint(x: 378, y: 184))
    head.close()
    color(0xF2362F, 0.85).setFill()
    head.fill()

    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let title: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 17, weight: .semibold),
        .foregroundColor: color(0x1C2554),
        .paragraphStyle: paragraph,
    ]
    let subtitle: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 13),
        .foregroundColor: color(0x1C2554, 0.7),
        .paragraphStyle: paragraph,
    ]
    NSAttributedString(string: "Перетащите в «Программы»", attributes: title)
        .draw(in: NSRect(x: 0, y: 78, width: 660, height: 24))
    NSAttributedString(string: "Drag to Applications", attributes: subtitle)
        .draw(in: NSRect(x: 0, y: 56, width: 660, height: 20))
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let tmp = FileManager.default.temporaryDirectory
let bg1 = tmp.appendingPathComponent("dmg-background.png")
let bg2 = tmp.appendingPathComponent("dmg-background@2x.png")
try writePNG(drawBackground(scale: 1), to: bg1)
try writePNG(drawBackground(scale: 2), to: bg2)
let tiffutil = Process()
tiffutil.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
tiffutil.arguments = ["-cathidpicheck", bg1.path, bg2.path, "-out", dmgDir.appendingPathComponent("background.tiff").path]
try tiffutil.run()
tiffutil.waitUntilExit()

print("Icon, README icon, DMG volume icon and background written.")
