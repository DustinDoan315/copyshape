import AppKit
import CoreImage
import FormatEngine
import Recognize

let args = CommandLine.arguments
if args[1] == "qr" {
    // qr <message> <out.png> <scale>
    let f = CIFilter(name: "CIQRCodeGenerator")!
    f.setValue(args[2].data(using: .ascii), forKey: "inputMessage")
    f.setValue("M", forKey: "inputCorrectionLevel")
    let s = CGFloat(Double(args[4])!)
    let img = f.outputImage!.transformed(by: CGAffineTransform(scaleX: s, y: s))
    let cg = CIContext().createCGImage(img, from: img.extent)!
    try! NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[3]))
    exit(0)
}
// ocr <image.png> [x y w h] (crop in pixels, top-left origin)
var cg = NSImage(contentsOfFile: args[2])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
if args.count >= 7 { cg = cg.cropping(to: CGRect(x: Double(args[3])!, y: Double(args[4])!, width: Double(args[5])!, height: Double(args[6])!))! }
// The app loads Vision's models at launch; do the same so the timing matches a normal capture.
_ = try await TextRecognizer().recognize(cg)
// The app loads Vision's models at launch; do the same so the timing matches a normal capture.
_ = try await TextRecognizer().recognize(cg)
let clock = ContinuousClock(); let start = clock.now
let text = try await TextRecognizer().recognize(cg)
let doc = FormatEngine().document(from: text, imageSize: CGSize(width: cg.width, height: cg.height))
let r = doc.rendered()
let ms = (clock.now - start).components
let json: [String: Any] = ["title": doc.title, "summary": doc.summary,
    "ms": Int(ms.seconds * 1000 + ms.attoseconds / 1_000_000_000_000_000), "plain": r.plainText]
print(String(data: try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]), encoding: .utf8)!)
