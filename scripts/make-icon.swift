// Renders the WS Show app icon (macOS squircle grid, 1024 px) from the Wondersound logo.
// Usage: swift scripts/make-icon.swift assets/wondersound_logo.png out.png
import AppKit
import CoreGraphics

let args = CommandLine.arguments
let logo = NSImage(contentsOfFile: args[1])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let S: CGFloat = 1024
let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func rgb(_ h: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
// top-left coordinates helper
func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: S - y - h, width: w, height: h) }

// 1. squircle body (Apple grid: 824 px body, ~22% corner) with soft drop shadow
let body = r(100, 92, 824, 824)
let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0x000000, 0.35))
ctx.addPath(bodyPath); ctx.setFillColor(rgb(0x2B4BA0)); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(bodyPath); ctx.clip()
let grad = CGGradient(colorsSpace: nil, colors: [rgb(0x4467CF), rgb(0x2B4BA0), rgb(0x1C3478)] as CFArray, locations: [0, 0.55, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 512, y: body.maxY), end: CGPoint(x: 512, y: body.minY), options: [])
ctx.restoreGState()

// 2. the screen (16:9) — white, rounded, slight shadow
let screen = r(196, 250, 632, 356)
let screenPath = CGPath(roundedRect: screen, cornerWidth: 54, cornerHeight: 54, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0x0A1640, 0.45))
ctx.addPath(screenPath); ctx.setFillColor(rgb(0xFFFFFF)); ctx.fillPath()
ctx.restoreGState()

// 3. the green wavy W, cropped from the logo
let lw = CGFloat(logo.width) / 1364
let wCrop = logo.cropping(to: CGRect(x: 18 * lw, y: 10 * lw, width: 340 * lw, height: 208 * lw))!
let wH: CGFloat = 214, wW = wH * 340 / 208
ctx.draw(wCrop, in: r(512 - wW / 2 - 40, 250 + (356 - wH) / 2, wW, wH))

// 4. amber play badge on the screen's lower-right corner
let c = CGPoint(x: 768, y: S - 590)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: rgb(0x0A1640, 0.4))
ctx.setFillColor(rgb(0xF0A020)); ctx.fillEllipse(in: CGRect(x: c.x - 92, y: c.y - 92, width: 184, height: 184))
ctx.restoreGState()
ctx.setStrokeColor(rgb(0xFFFFFF)); ctx.setLineWidth(10); ctx.strokeEllipse(in: CGRect(x: c.x - 92, y: c.y - 92, width: 184, height: 184))
let tri = CGMutablePath()
tri.move(to: CGPoint(x: c.x - 26, y: c.y + 44)); tri.addLine(to: CGPoint(x: c.x + 50, y: c.y)); tri.addLine(to: CGPoint(x: c.x - 26, y: c.y - 44)); tri.closeSubpath()
ctx.addPath(tri); ctx.setFillColor(rgb(0xFFFFFF)); ctx.setLineJoin(.round); ctx.setLineWidth(18); ctx.setStrokeColor(rgb(0xFFFFFF))
ctx.drawPath(using: .fillStroke)

// 5. pink sound swoosh under the screen (the logo's S tail)
let wave = CGMutablePath()
wave.move(to: CGPoint(x: 236, y: S - 742))
wave.addCurve(to: CGPoint(x: 512, y: S - 742), control1: CGPoint(x: 320, y: S - 690), control2: CGPoint(x: 420, y: S - 690))
wave.addCurve(to: CGPoint(x: 788, y: S - 742), control1: CGPoint(x: 604, y: S - 794), control2: CGPoint(x: 704, y: S - 794))
ctx.addPath(wave); ctx.setStrokeColor(rgb(0xFF8DBB)); ctx.setLineWidth(46); ctx.setLineCap(.round); ctx.strokePath()

let out = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! out.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
print("icon:", args[2])
