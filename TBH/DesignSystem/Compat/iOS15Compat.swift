import SwiftUI
import PhotosUI
import UIKit

// The app supports iOS 15 (iPhone 6s/7 and up). These helpers wrap the iOS 16
// APIs the screens use (PhotosPicker, presentationDetents, ImageRenderer) so the
// same code runs on both.

// MARK: - Photo picker

/// Shows `label`; tapping it opens the system photo picker and hands back the
/// chosen image as JPEG data (resized to keep uploads small on slow networks).
public struct TBHPhotoPicker<Label: View>: View {
    private let maxDimension: CGFloat
    private let onPick: (Data) -> Void
    private let label: () -> Label
    @State private var isPresented = false

    public init(maxDimension: CGFloat = 1600,
                onPick: @escaping (Data) -> Void,
                @ViewBuilder label: @escaping () -> Label) {
        self.maxDimension = maxDimension
        self.onPick = onPick
        self.label = label
    }

    public var body: some View {
        Button(action: { isPresented = true }, label: label)
            .buttonStyle(.plain)
            .sheet(isPresented: $isPresented) {
                PHPickerSheet(maxDimension: maxDimension) { data in
                    isPresented = false
                    if let data = data { onPick(data) }
                }
                .ignoresSafeArea()
            }
    }
}

private struct PHPickerSheet: UIViewControllerRepresentable {
    let maxDimension: CGFloat
    let completion: (Data?) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let parent: PHPickerSheet
        init(_ parent: PHPickerSheet) { self.parent = parent }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self) else {
                parent.completion(nil)
                return
            }
            let maxDimension = parent.maxDimension
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                let data = (object as? UIImage).flatMap { $0.tbhResized(maxDimension: maxDimension).jpegData(compressionQuality: 0.82) }
                DispatchQueue.main.async { self.parent.completion(data) }
            }
        }
    }
}

extension UIImage {
    func tbhResized(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return self }
        let scale = maxDimension / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

// MARK: - Sheet height

public extension View {
    /// A fixed-height sheet on iOS 16+, a regular sheet on iOS 15.
    @ViewBuilder
    func tbhSheetHeight(_ height: CGFloat) -> some View {
        if #available(iOS 16.0, *) {
            self.presentationDetents([.height(height)])
        } else {
            self
        }
    }
}

public extension View {
    /// Hides the sheet grabber on iOS 16+ (iOS 15 sheets have none).
    @ViewBuilder
    func tbhHideDragIndicator() -> some View {
        if #available(iOS 16.0, *) {
            self.presentationDragIndicator(.hidden)
        } else {
            self
        }
    }
}

// MARK: - Render a view to an image

public enum TBHSnapshot {
    /// Renders a SwiftUI view to a UIImage (share cards, story stickers).
    @MainActor
    public static func render<V: View>(_ view: V, scale: CGFloat = 3) -> UIImage? {
        if #available(iOS 16.0, *) {
            let renderer = ImageRenderer(content: view)
            renderer.scale = scale
            return renderer.uiImage
        }
        let controller = UIHostingController(rootView: view.ignoresSafeArea())
        controller.view.backgroundColor = .clear
        let size = controller.sizeThatFits(in: UIView.layoutFittingExpandedSize)
        guard size.width > 0, size.height > 0 else { return nil }
        controller.view.bounds = CGRect(origin: .zero, size: size)
        controller.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
        }
    }
}
