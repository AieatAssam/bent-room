// Draws the app icon: doorways cut from layers of card, one behind another, that plainly do not line up.
// Run: xcrun swift Tools/make-icon.swift App/Assets.xcassets/AppIcon.appiconset/AppIcon.png
import CoreGraphics
import Foundation
import ImageIO

let side = 1024.0

/// A card colour from `Looks.swift`, in linear light. `light` is how much of the room's light falls on it.
struct Card {
    let linear: SIMD3<Double>
    let light: Double

    func colour(shade: Double = 1) -> CGColor {
        let srgb = (0..<3).map { index -> CGFloat in
            let value = min(max(linear[index] * light, 0), 1)
            return CGFloat((value <= 0.0031308 ? 12.92 * value : 1.055 * pow(value, 1 / 2.4) - 0.055) * shade)
        }
        return CGColor(srgbRed: srgb[0], green: srgb[1], blue: srgb[2], alpha: 1)
    }
}

/// A doorway: the middle of its threshold, its size, and its turn in degrees, clockwise.
struct Doorway {
    let x: Double, y: Double, width: Double, height: Double, turn: Double

    func path(movedBy offset: CGVector = .zero) -> CGPath {
        var frame = CGAffineTransform(translationX: x + offset.dx, y: y + offset.dy).rotated(by: turn * .pi / 180)
        return CGPath(rect: CGRect(x: -width / 2, y: -height, width: width, height: height), transform: &frame)
    }
}

// Every doorway runs off the bottom of the one in front, so it stands on a floor and does not hang like a picture.
let layers: [(card: Card, doorway: Doorway)] = [
    (Card(linear: SIMD3(0.20, 0.55, 0.55), light: 0.36), Doorway(x: 512, y: 1100, width: 720, height: 980, turn: 0)),
    (Card(linear: SIMD3(0.84, 0.66, 0.22), light: 0.95), Doorway(x: 470, y: 1120, width: 440, height: 830, turn: 10)),
    (Card(linear: SIMD3(0.86, 0.45, 0.38), light: 0.8), Doorway(x: 610, y: 1120, width: 205, height: 600, turn: -7)),
]
let furthest = Card(linear: SIMD3(0.45, 0.50, 0.56), light: 0.05)
let accent = Card(linear: SIMD3(0.95, 0.45, 0.12), light: 0.9)
/// The card's thickness, seen on the left and top of each cut, and the hard shadow it throws on the card behind.
let thickness = CGVector(dx: 20, dy: 20)
let shadow = CGVector(dx: 52, dy: 46)

let context = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// The origin at the top left, y down.
context.translateBy(x: 0, y: side)
context.scaleBy(x: 1, y: -1)

func fill(_ path: CGPath, _ colour: CGColor) {
    context.addPath(path)
    context.setFillColor(colour)
    context.fillPath()
}

fill(CGPath(rect: CGRect(x: 0, y: 0, width: side, height: side), transform: nil), layers[0].card.colour())
for (index, layer) in layers.enumerated() {
    let next = index + 1 < layers.count ? layers[index + 1].card : furthest
    // Each doorway is seen only through those in front of it, so the clips add up.
    context.addPath(layer.doorway.path())
    context.clip()
    let all = layer.doorway.path()
    fill(all, layer.card.colour(shade: 0.7))
    // The cut's thickness covers the left and the top. What is behind it starts inside that.
    context.addPath(layer.doorway.path(movedBy: thickness))
    context.clip()
    fill(all, next.colour(shade: 0.72))
    fill(layer.doorway.path(movedBy: shadow), next.colour())
}
// The beacon, in the last room.
fill(CGPath(ellipseIn: CGRect(x: 528, y: 745, width: 112, height: 112), transform: nil), accent.colour())

let output = URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL
let file = CGImageDestinationCreateWithURL(output, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(file, context.makeImage()!, nil)
precondition(CGImageDestinationFinalize(file), "could not write the icon")
