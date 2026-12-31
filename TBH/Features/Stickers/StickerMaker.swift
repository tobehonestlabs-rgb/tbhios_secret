import UIKit
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins

/// What the editor shows and saves (Android StickerDesign). Offsets are fractions of the sticker's side.
struct StickerDesign {
    var image: UIImage
    /// The white shape of a cut-out, drawn around it to make the outline. Nil for a plain photo,
    /// which fills the square instead of being shown whole.
    var silhouette: UIImage?
    var zoom: CGFloat = 1
    var offset: CGSize = .zero
    var outline = true
    var text = ""
}

struct StickerCutout {
    let image: UIImage
    let silhouette: UIImage
}

enum StickerMaker {
    /// Side of the finished sticker, in pixels. The server stores the same size.
    static let side: CGFloat = 512
    static let textMax = 24

    /// The picked photo, upright, with one point per pixel, small enough to work on.
    static func loadPhoto(_ data: Data) -> UIImage? {
        guard let photo = UIImage(data: data), photo.size.width > 0, photo.size.height > 0 else { return nil }
        let scale = min(1, 1024 / max(photo.size.width, photo.size.height))
        let size = CGSize(width: max(1, (photo.size.width * scale).rounded()), height: max(1, (photo.size.height * scale).rounded()))
        return draw(size) { _ in photo.draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// The main subject without its background, cropped to it, or nil when none is found. Runs on
    /// the phone. iOS 17 finds any subject; iOS 15 and 16 only find people.
    static func cutOut(_ photo: UIImage) throws -> StickerCutout? {
        guard let input = photo.cgImage else { return nil }
        let subject: CGImage?
        if #available(iOS 17.0, *) {
            subject = try anySubject(input)
        } else {
            subject = try people(input)
        }
        guard let subject, let box = visibleBounds(subject), let cropped = subject.cropping(to: box) else { return nil }
        let image = UIImage(cgImage: cropped)
        let silhouette = draw(image.size) { context in
            let whole = CGRect(origin: .zero, size: image.size)
            image.draw(in: whole)
            context.setBlendMode(.sourceIn)
            context.setFillColor(UIColor.white.cgColor)
            context.fill(whole)
        }
        return StickerCutout(image: image, silhouette: silhouette)
    }

    @available(iOS 17.0, *)
    private static func anySubject(_ input: CGImage) throws -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: input)
        try handler.perform([request])
        guard let found = request.results?.first, !found.allInstances.isEmpty else { return nil }
        let pixels = try found.generateMaskedImage(ofInstances: found.allInstances, from: handler, croppedToInstancesExtent: false)
        let masked = CIImage(cvPixelBuffer: pixels)
        return CIContext().createCGImage(masked, from: masked.extent)
    }

    private static func people(_ input: CGImage) throws -> CGImage? {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .accurate
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try VNImageRequestHandler(cgImage: input).perform([request])
        guard let pixels = request.results?.first?.pixelBuffer else { return nil }
        let photo = CIImage(cgImage: input)
        let mask = CIImage(cvPixelBuffer: pixels)
        let blend = CIFilter.blendWithMask()
        blend.inputImage = photo
        blend.backgroundImage = CIImage.empty()
        blend.maskImage = mask.transformed(by: CGAffineTransform(scaleX: photo.extent.width / mask.extent.width,
                                                                 y: photo.extent.height / mask.extent.height))
        guard let output = blend.outputImage else { return nil }
        return CIContext().createCGImage(output, from: photo.extent)
    }

    /// The box around the visible pixels, or nil when almost nothing is visible.
    static func visibleBounds(_ image: CGImage) -> CGRect? {
        let width = image.width, height = image.height
        var alpha = [UInt8](repeating: 0, count: width * height)
        let drawn = alpha.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        var left = width, top = height, right = -1, bottom = -1
        for y in 0..<height {
            for x in 0..<width where alpha[y * width + x] > 32 {
                left = min(left, x); right = max(right, x)
                top = min(top, y); bottom = max(bottom, y)
            }
        }
        // A few stray pixels are not a subject.
        guard right - left >= 16, bottom - top >= 16 else { return nil }
        return CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
    }

    /// Draws `design` in a square of `side` pixels. The editor preview and the saved file both use it.
    static func render(_ design: StickerDesign, side: CGFloat = StickerMaker.side, outlineSteps: Int = 24) -> UIImage {
        let square = CGRect(x: 0, y: 0, width: side, height: side)
        let border = design.outline ? side * 0.02 : 0
        return draw(square.size) { context in
            if let silhouette = design.silhouette {
                let frame = placed(design, side: side, fit: min(side / design.image.size.width, side / design.image.size.height) * 0.86)
                if border > 0 {
                    for i in 0..<outlineSteps {
                        let angle = 2 * CGFloat.pi * CGFloat(i) / CGFloat(outlineSteps)
                        silhouette.draw(in: frame.offsetBy(dx: cos(angle) * border, dy: sin(angle) * border))
                    }
                }
                design.image.draw(in: frame)
            } else {
                let radius = side * 0.12
                if border > 0 {
                    UIColor.white.setFill()
                    UIBezierPath(roundedRect: square, cornerRadius: radius).fill()
                }
                context.saveGState()
                UIBezierPath(roundedRect: square.insetBy(dx: border, dy: border), cornerRadius: radius - border).addClip()
                design.image.draw(in: placed(design, side: side, fit: max(side / design.image.size.width, side / design.image.size.height)))
                context.restoreGState()
            }
            drawText(design.text.trimmingCharacters(in: .whitespacesAndNewlines), side: side)
        }
    }

    /// The finished sticker. Drawing it anew leaves out the photo's metadata (place, device).
    static func png(_ design: StickerDesign) -> Data? { render(design).pngData() }

    private static func placed(_ design: StickerDesign, side: CGFloat, fit: CGFloat) -> CGRect {
        let width = design.image.size.width * fit * design.zoom
        let height = design.image.size.height * fit * design.zoom
        return CGRect(x: side / 2 + design.offset.width * side - width / 2,
                      y: side / 2 + design.offset.height * side - height / 2, width: width, height: height)
    }

    private static func drawText(_ text: String, side: CGFloat) {
        guard !text.isEmpty else { return }
        var font = UIFont.systemFont(ofSize: side * 0.14, weight: .bold)
        let natural = (text as NSString).size(withAttributes: [.font: font]).width
        if natural > side * 0.9 { font = font.withSize(font.pointSize * side * 0.9 / natural) }
        let size = (text as NSString).size(withAttributes: [.font: font])
        let origin = CGPoint(x: (side - size.width) / 2, y: side * 0.93 - font.ascender)
        // strokeWidth is a percentage of the font size, centred on the letter's edge.
        (text as NSString).draw(at: origin, withAttributes: [.font: font, .strokeColor: UIColor.black, .strokeWidth: 18])
        (text as NSString).draw(at: origin, withAttributes: [.font: font, .foregroundColor: UIColor.white])
    }

    /// A transparent image with one point per pixel.
    private static func draw(_ size: CGSize, _ body: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { body($0.cgContext) }
    }
}
