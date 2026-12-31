// Draws icon.json (SF Symbol on a gradient) into App/Assets.xcassets/AppIcon.appiconset.
import AppKit

struct IconSpec: Decodable {
    let symbol: String
    let colors: [String]
}

func fail(_ message: String) -> Never {
    print("error: \(message)")
    exit(1)
}

func color(_ hex: String) -> CGColor {
    guard let value = UInt32(hex.replacingOccurrences(of: "#", with: ""), radix: 16) else {
        fail("invalid color \(hex)")
    }
    return CGColor(
        srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
        green: CGFloat((value >> 8) & 0xFF) / 255,
        blue: CGFloat(value & 0xFF) / 255,
        alpha: 1
    )
}

let side = 1024
let canvas = CGFloat(side)
let spec = try JSONDecoder().decode(IconSpec.self, from: Data(contentsOf: URL(fileURLWithPath: "icon.json")))

// App icons must be opaque, so the bitmap has no alpha channel.
guard
    let space = CGColorSpace(name: CGColorSpace.sRGB),
    let context = CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ),
    let gradient = CGGradient(
        colorsSpace: space, colors: spec.colors.map(color) as CFArray, locations: nil
    )
else { fail("could not create the drawing context") }

context.drawLinearGradient(
    gradient, start: CGPoint(x: 0, y: canvas), end: CGPoint(x: 0, y: 0), options: []
)

let configuration = NSImage.SymbolConfiguration(pointSize: 500, weight: .semibold)
    .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor.white]))
guard let symbol = NSImage(systemSymbolName: spec.symbol, accessibilityDescription: nil)?
    .withSymbolConfiguration(configuration)
else { fail("unknown SF Symbol \(spec.symbol)") }

let scale = canvas * 0.58 / max(symbol.size.width, symbol.size.height)
let width = symbol.size.width * scale
let height = symbol.size.height * scale

NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
symbol.draw(in: NSRect(x: (canvas - width) / 2, y: (canvas - height) / 2, width: width, height: height))
NSGraphicsContext.current = nil

guard
    let image = context.makeImage(),
    let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
else { fail("could not encode the icon") }

let catalog = URL(fileURLWithPath: "App/Assets.xcassets")
let iconSet = catalog.appendingPathComponent("AppIcon.appiconset")
try FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)

let info = #""info":{"author":"xcode","version":1}"#
let images = #""images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}]"#
try Data("{\(info)}".utf8).write(to: catalog.appendingPathComponent("Contents.json"))
try Data("{\(images),\(info)}".utf8).write(to: iconSet.appendingPathComponent("Contents.json"))
try png.write(to: iconSet.appendingPathComponent("icon.png"))
print("Wrote \(iconSet.path)")
