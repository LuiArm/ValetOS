import SwiftUI
import CoreImage.CIFilterBuiltins

/// Renders a QR code with CoreImage. In live mode the payload is the customer's real ticket link
/// (secure and revocable, spec principle 6), never a database ID. Demo mode uses a placeholder.
struct QRCodeView: View {
    let payload: String
    let name: String

    var body: some View {
        if let image = makeImage() {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .accessibilityLabel("QR code for ticket \(name)")
        }
    }

    private func makeImage() -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)) else {
            return nil
        }
        let context = CIContext()
        guard let cgImage = context.createCGImage(output, from: output.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}
