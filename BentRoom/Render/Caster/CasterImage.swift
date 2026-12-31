import Foundation

/// A rendered frame from the reference caster, kept as bytes so it can be compared and saved.
public struct CasterImage {
    public let width: Int
    public let height: Int
    /// RGBA8, four bytes per pixel, row 0 at the top. Colours are sRGB-encoded; alpha is always 255.
    public var pixels: [UInt8]

    /// The frame as a binary PPM (P6) file, which image viewers open. PPM has no alpha channel,
    /// so only red, green and blue are written.
    public func ppmData() -> Data {
        var data = Data("P6\n\(width) \(height)\n255\n".utf8)
        data.reserveCapacity(data.count + width * height * 3)
        for pixel in stride(from: 0, to: pixels.count, by: 4) {
            data.append(contentsOf: pixels[pixel..<pixel + 3])
        }
        return data
    }
}

/// Encodes one linear colour channel as an 8-bit sRGB value (IEC 61966-2-1).
/// Values outside 0...1 are clamped first, so out-of-range shading cannot wrap around.
func casterSRGBByte(_ linear: Float) -> UInt8 {
    let clamped = min(max(linear, 0), 1)
    let encoded = clamped <= CasterConstants.srgbLinearLimit
        ? clamped * CasterConstants.srgbLinearSlope
        : CasterConstants.srgbPowerScale * pow(clamped, CasterConstants.srgbExponent) - CasterConstants.srgbPowerOffset
    return UInt8((min(max(encoded, 0), 1) * CasterConstants.byteMax).rounded())
}
