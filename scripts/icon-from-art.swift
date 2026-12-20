// Turns square artwork (e.g. a ComfyUI render) into a macOS app icon: 1024 px canvas,
// 824 px squircle body on Apple's grid, soft drop shadow, thin top highlight.
// Usage: swift scripts/icon-from-art.swift art.png out.png [cropX cropY cropSize]
//   crop values are fractions of the artwork (0...1), top-left origin; default = whole image.
import AppKit
import CoreGraphics

let args = CommandLine.arguments
let art = NSImage(contentsOfFile: args[1])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let f = args.count >= 6 ? args[3...5].map { CGFloat(Double($0)!) } : [0, 0, 1]
let aw = CGFloat(art.width)
let crop = art.cropping(to: CGRect(x: f[0] * aw, y: f[1] * aw, width: f[2] * aw, height: f[2] * aw))!

let S: CGFloat = 1024
let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.interpolationQuality = .high
func gray(_ w: CGFloat, _ a: CGFloat) -> CGColor { CGColor(gray: w, alpha: a) }

let body = CGRect(x: 100, y: S - 92 - 824, width: 824, height: 824)
let path = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

// drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: gray(0, 0.35))
ctx.addPath(path); ctx.setFillColor(gray(0, 1)); ctx.fillPath()
ctx.restoreGState()

// artwork clipped to the squircle
ctx.saveGState()
ctx.addPath(path); ctx.clip()
ctx.draw(crop, in: body)
// soft light from the top, slight darkening at the bottom
let sheen = CGGradient(colorsSpace: nil, colors: [gray(1, 0.10), gray(1, 0), gray(0, 0), gray(0, 0.12)] as CFArray,
                       locations: [0, 0.35, 0.7, 1])!
ctx.drawLinearGradient(sheen, start: CGPoint(x: 512, y: body.maxY), end: CGPoint(x: 512, y: body.minY), options: [])
ctx.restoreGState()

// hairline rim
ctx.addPath(path); ctx.setStrokeColor(gray(1, 0.18)); ctx.setLineWidth(2); ctx.strokePath()

let out = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! out.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
print("icon:", args[2])
