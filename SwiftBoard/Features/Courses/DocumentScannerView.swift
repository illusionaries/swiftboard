#if os(iOS)
import SwiftUI
import UIKit
import VisionKit

struct DocumentScannerView: UIViewControllerRepresentable {
    let onFinish: (VNDocumentCameraScan) -> Void
    let onCancel: () -> Void
    let onError: (Error) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        private let parent: DocumentScannerView

        init(_ parent: DocumentScannerView) {
            self.parent = parent
        }

        func documentCameraViewController(
            _ controller: VNDocumentCameraViewController,
            didFinishWith scan: VNDocumentCameraScan
        ) {
            parent.onFinish(scan)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.onCancel()
        }

        func documentCameraViewController(
            _ controller: VNDocumentCameraViewController,
            didFailWithError error: Error
        ) {
            parent.onError(error)
        }
    }
}

enum ScannedDocumentPDF {
    struct Output: Sendable {
        let url: URL
        let pageCount: Int
        let size: Int64
    }

    @MainActor
    static func extractImages(from scan: VNDocumentCameraScan) throws -> [UIImage] {
        guard scan.pageCount > 0 else {
            throw ScanError.noPages
        }
        return (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
    }

    /// Renders scanned pages into a temporary PDF off the main thread while
    /// preserving each page's original aspect ratio and dimensions.
    static func make(from images: [UIImage]) async throws -> Output {
        guard !images.isEmpty else {
            throw ScanError.noPages
        }
        return try await Task.detached(priority: .userInitiated) {
            let firstSize = images[0].size
            let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: firstSize))
            let data = renderer.pdfData { context in
                for image in images {
                    let pageBounds = CGRect(origin: .zero, size: image.size)
                    context.beginPage(withBounds: pageBounds, pageInfo: [:])
                    image.draw(in: pageBounds)
                }
            }

            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("SwiftBoardScans", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("scan.pdf")
            do {
                try data.write(to: url, options: .atomic)
                return Output(url: url, pageCount: images.count, size: Int64(data.count))
            } catch {
                try? FileManager.default.removeItem(at: directory)
                throw error
            }
        }.value
    }

    enum ScanError: Error, LocalizedError {
        case noPages

        var errorDescription: String? {
            switch self {
            case .noPages: "没有扫描到任何页面"
            }
        }
    }
}
#endif
