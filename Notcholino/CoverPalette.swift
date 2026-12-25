// SPDX-License-Identifier: GPL-3.0-only
import CoreGraphics
import Foundation

/// The colors one remembers of a cover: up to three, far from each other, the most present first. None when it is black and white.
enum CoverPalette {
    struct Hue: Equatable { var hue: Double; var saturation: Double; var brightness: Double }

    static func hues(of image: CGImage) -> [Hue] {
        let side = 40
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return hues(rgba: pixels)
    }

    static func hues(rgba: [UInt8]) -> [Hue] {
        let count = 36
        var weight = [Double](repeating: 0, count: count), saturation = weight, brightness = weight, offset = weight
        for i in stride(from: 0, to: rgba.count - 3, by: 4) {
            let r = Double(rgba[i]) / 255, g = Double(rgba[i + 1]) / 255, b = Double(rgba[i + 2]) / 255
            let high = max(r, g, b), range = high - min(r, g, b)
            guard high > 0.12, range / high > 0.15 else { continue }
            var h = high == r ? (g - b) / range : (high == g ? (b - r) / range + 2 : (r - g) / range + 4)
            h = (h < 0 ? h + 6 : h) / 6
            let bin = Int(h * Double(count)) % count
            // Vivid pixels count more: they are what the eye goes to
            let w = range
            weight[bin] += w; saturation[bin] += w * range / high; brightness[bin] += w * high
            offset[bin] += w * (h * Double(count) - Double(bin))
        }
        let pixels = Double(rgba.count / 4)
        guard weight.reduce(0, +) > pixels * 0.012 else { return [] }

        var found: [Hue] = [], first = 0.0
        var left = weight
        while found.count < 3 {
            // A color is a bin with its two neighbours
            func around(_ i: Int, _ list: [Double]) -> Double { list[(i + count - 1) % count] + list[i] + list[(i + 1) % count] }
            guard let best = left.indices.max(by: { around($0, left) < around($1, left) }) else { break }
            let total = around(best, left)
            if found.isEmpty { first = total }
            guard total > first * 0.1, total > pixels * 0.004 else { break }
            var h = 0.0, s = 0.0, b = 0.0
            for step in -1...1 {
                let i = (best + step + count) % count
                guard left[i] > 0 else { continue }
                h += left[i] * Double(best + step) + offset[i]; s += saturation[i]; b += brightness[i]
            }
            let hue = h / total / Double(count)
            found.append(Hue(hue: hue - floor(hue), saturation: s / total, brightness: b / total))
            for step in -4...4 { left[(best + step + count) % count] = 0 }
        }
        return found
    }
}
