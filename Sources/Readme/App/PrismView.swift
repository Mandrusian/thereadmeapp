import SwiftUI
import MetalKit

/// Draws the prism shader behind the text. The beam fans toward the pointer, eased like the website.
struct PrismView: NSViewRepresentable {
    var tracking: Bool
    var intensity: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeCoordinator() -> PrismRenderer {
        PrismRenderer()
    }

    func makeNSView(context: Context) -> MTKView {
        let view = SoftMTKView()
        view.device = context.coordinator.device
        view.delegate = context.coordinator
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.autoResizeDrawable = false
        view.preferredFramesPerSecond = 60
        context.coordinator.view = view
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {
        let r = context.coordinator
        r.tracking = tracking
        r.intensity = Float(intensity)
        r.frozen = reduceMotion
        view.isPaused = reduceMotion && !tracking
        if view.isPaused { view.draw() }
    }
}

/// Renders below the screen's pixel grid, the light is soft and it keeps the GPU cool.
final class SoftMTKView: MTKView {
    override func layout() {
        super.layout()
        resizeDrawable()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        resizeDrawable()
    }

    private func resizeDrawable() {
        let scale = (window?.backingScaleFactor ?? 2) * 0.5
        let size = CGSize(width: max(bounds.width * scale, 2), height: max(bounds.height * scale, 2))
        if drawableSize != size { drawableSize = size }
    }
}

@MainActor
final class PrismRenderer: NSObject, MTKViewDelegate {
    struct Uniforms {
        var res = SIMD2<Float>(1, 1)
        var time: Float = 0
        var scroll: Float = 0
        var mouse = SIMD2<Float>(0.55, 0.5)
        var intensity: Float = 0.8
        var pad: Float = 0
    }

    let device = MTLCreateSystemDefaultDevice()
    weak var view: MTKView?
    var tracking = true
    var intensity: Float = 0.8
    var frozen = false

    private lazy var queue = device?.makeCommandQueue()
    private lazy var pipeline: MTLRenderPipelineState? = {
        guard let device, let library = try? device.makeLibrary(source: PrismShader.source, options: nil) else { return nil }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: "prismVertex")
        d.fragmentFunction = library.makeFunction(name: "prismFragment")
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        return try? device.makeRenderPipelineState(descriptor: d)
    }()

    private let start = CACurrentMediaTime()
    private var last = CACurrentMediaTime()
    private var mouse = SIMD2<Float>(0.55, 0.5)

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let pipeline, let queue,
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }

        let now = CACurrentMediaTime()
        let dt = Float(min(max(now - last, 0.001), 0.05))
        last = now
        let target = tracking ? pointer(in: view) : SIMD2<Float>(0.55, 0.5)
        mouse += (target - mouse) * (1 - exp(-dt / 0.25))

        var u = Uniforms(res: SIMD2(Float(view.drawableSize.width), Float(view.drawableSize.height)),
                         time: frozen ? 0 : Float(now - start), scroll: 0, mouse: mouse, intensity: intensity)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    /// Pointer position inside the window, 0 to 1, y up. Read straight from the window so no event monitor is needed.
    private func pointer(in view: MTKView) -> SIMD2<Float> {
        guard let window = view.window, let content = window.contentView, content.bounds.width > 0, content.bounds.height > 0 else { return mouse }
        let p = window.mouseLocationOutsideOfEventStream
        return SIMD2(Float(min(max(p.x / content.bounds.width, 0), 1)), Float(min(max(p.y / content.bounds.height, 0), 1)))
    }
}
