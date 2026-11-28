import CoreGraphics
import Foundation
import Vision

/// A QR code or barcode found in a capture, with what it says.
public struct Barcode: Sendable, Equatable {
    public var payload: String
    /// "QR code", "EAN-13", "Code 128"…
    public var kind: String
    /// Normalized (0...1) box in Vision coordinates: origin bottom-left, y up.
    public var boundingBox: CGRect

    public init(payload: String, kind: String, boundingBox: CGRect) {
        self.payload = payload
        self.kind = kind
        self.boundingBox = boundingBox
    }

    public var isQR: Bool { kind == "QR code" }

    static func kind(of symbology: VNBarcodeSymbology) -> String {
        switch symbology {
        case .qr, .microQR: "QR code"
        case .ean13: "EAN-13"
        case .ean8: "EAN-8"
        case .upce: "UPC-E"
        case .code128: "Code 128"
        case .code39, .code39Checksum, .code39FullASCII, .code39FullASCIIChecksum: "Code 39"
        case .code93, .code93i: "Code 93"
        case .pdf417, .microPDF417: "PDF417"
        case .aztec: "Aztec code"
        case .dataMatrix: "Data Matrix"
        case .itf14, .i2of5, .i2of5Checksum: "ITF"
        case .codabar: "Codabar"
        default: "Barcode"
        }
    }

    /// Text Vision also read from the code itself: anything inside it, and the digits printed
    /// under a barcode (they repeat the payload).
    func covers(_ line: RecognizedLine) -> Bool {
        let box = boundingBox.insetBy(dx: -boundingBox.width * 0.1, dy: -boundingBox.height * 0.1)
        if box.contains(CGPoint(x: line.boundingBox.midX, y: line.boundingBox.midY)) { return true }
        // Only a line of digits counts: "menu" under a QR code for ".../menu" is a real caption.
        let digits = line.text.filter { !$0.isWhitespace }
        guard digits.allSatisfy(\.isNumber) else { return false }
        let below = line.boundingBox.maxY <= boundingBox.minY + boundingBox.height * 0.1
            && boundingBox.minY - line.boundingBox.maxY < boundingBox.height
        let overlapsHorizontally = line.boundingBox.minX < boundingBox.maxX && line.boundingBox.maxX > boundingBox.minX
        return below && overlapsHorizontally && digits.count >= 4 && payload.contains(digits)
    }
}
