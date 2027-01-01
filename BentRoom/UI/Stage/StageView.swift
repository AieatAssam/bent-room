#if os(iOS)

import BentRender
import MetalKit
import SwiftUI
import UIKit

/// The full-screen stage. An `MTKView` asks for a frame on every display refresh, at 60 frames a
/// second at most, and presents what `content` returns for the view's size. The first drawing error is
/// reported once, and then drawing stops.
public struct StageView: UIViewRepresentable {
    /// Frames per second the view asks for: the refresh rate that keeps walking smooth.
    static let framesPerSecond = 60

    private let renderer: StageRenderer
    private let content: @MainActor (CGSize) -> StageContent
    private let onError: @MainActor (String) -> Void

    /// `renderer` is made beforehand, so the caller can prepare its meshes before the level starts.
    public init(renderer: StageRenderer,
                content: @escaping @MainActor (CGSize) -> StageContent,
                onError: @escaping @MainActor (String) -> Void) {
        self.renderer = renderer
        self.content = content
        self.onError = onError
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(renderer: renderer, content: content, onError: onError)
    }

    public func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: renderer.device)
        view.colorPixelFormat = MetalRenderer.drawableFormat
        view.framebufferOnly = true
        view.enableSetNeedsDisplay = false
        view.isPaused = false
        view.preferredFramesPerSecond = StageView.framesPerSecond
        view.delegate = context.coordinator
        return view
    }

    public func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.update(content: content, onError: onError)
    }

    @MainActor
    public final class Coordinator: NSObject, MTKViewDelegate {
        private let renderer: StageRenderer
        private var content: @MainActor (CGSize) -> StageContent
        private var onError: @MainActor (String) -> Void
        /// Set after the first error, so that the error is reported once and drawing stops.
        private var failed = false

        init(renderer: StageRenderer,
             content: @escaping @MainActor (CGSize) -> StageContent,
             onError: @escaping @MainActor (String) -> Void) {
            self.renderer = renderer
            self.content = content
            self.onError = onError
        }

        func update(content: @escaping @MainActor (CGSize) -> StageContent,
                    onError: @escaping @MainActor (String) -> Void) {
            self.content = content
            self.onError = onError
        }

        public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        public func draw(in view: MTKView) {
            guard !failed else { return }
            let size = view.bounds.size
            guard size.width > 0, size.height > 0 else { return }
            // The drawable first: it can block until the GPU frees one, and `content` reads the latest pose.
            guard let drawable = view.currentDrawable else { return }
            let frame = content(size)
            CameraReport.active?.frameDrawn(in: view)
            renderer.scale = Double(view.drawableSize.width / size.width)
            do {
                try renderer.draw(frame, to: drawable)
            } catch {
                failed = true
                view.isPaused = true
                onError(error.localizedDescription)
            }
        }
    }
}

#endif
