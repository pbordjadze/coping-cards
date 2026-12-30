import CardKit
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

extension Pixels {
    /// Any photo, upright, in sRGB, no longer than `long`.
    init?(_ image: UIImage, long: CGFloat) {
        let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale), k = min(1, long / max(size.width, size.height))
        let w = Int((size.width * k).rounded()), h = Int((size.height * k).rounded())
        guard w > 0, h > 0 else { return nil }
        // drawn through UIKit, which turns the photo the way it was held
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let flat = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        guard let cg = flat.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var data = [UInt8](repeating: 255, count: w * h * 4)
        let drawn = data.withUnsafeMutableBytes { bytes -> Bool in
            guard let c = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.interpolationQuality = .high
            c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        for i in stride(from: 3, to: data.count, by: 4) { data[i] = 255 }
        self.init(data: data, width: w, height: h)
    }

    var image: UIImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!, provider = CGDataProvider(data: Data(data) as CFData)!
        let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        return UIImage(cgImage: cg)
    }
}

extension Tint {
    var color: Color { Color(.sRGB, red: Double(r), green: Double(g), blue: Double(b)) }
}

/// A QR code, one pixel a square, to be drawn without smoothing.
func qrCode(_ link: URL) -> UIImage? {
    let f = CIFilter.qrCodeGenerator()
    f.message = Data(link.absoluteString.utf8)
    f.correctionLevel = "M"
    guard let out = f.outputImage, let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
    return UIImage(cgImage: cg)
}
