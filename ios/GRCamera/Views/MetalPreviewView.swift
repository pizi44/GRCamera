import CoreImage
import MetalKit
import SwiftUI

struct MetalPreviewView: UIViewRepresentable {
    var image: CIImage?
    var params: GRRecipeParams
    var lut: CubeLUT?
    var cropZoom: CGFloat = 1.0
    var targetAspect: CGFloat? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MTKView {
        let mtk = MTKView()
        mtk.device = GRFilterEngine.shared.mtlDevice
        mtk.framebufferOnly = false
        mtk.colorPixelFormat = .bgra8Unorm
        mtk.enableSetNeedsDisplay = false
        mtk.isPaused = false
        mtk.preferredFramesPerSecond = 60
        mtk.backgroundColor = UIColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 1)
        mtk.delegate = context.coordinator
        return mtk
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.sourceImage = image
        context.coordinator.params = params
        context.coordinator.lut = lut
        context.coordinator.cropZoom = cropZoom
        context.coordinator.targetAspect = targetAspect
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        var sourceImage: CIImage?
        var params = GRRecipeParams()
        var lut: CubeLUT?
        var cropZoom: CGFloat = 1.0
        var targetAspect: CGFloat?
        private let commandQueue = GRFilterEngine.shared.mtlDevice?.makeCommandQueue()

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            guard let src = sourceImage,
                  let drawable = view.currentDrawable,
                  let cmd = commandQueue?.makeCommandBuffer() else { return }

            // Preview fills edge-to-edge full-screen; aspect guides are drawn as subtle translucent overlays
            let processed = GRFilterEngine.shared.apply(
                to: src,
                params: params,
                lut: lut,
                cropZoom: cropZoom,
                targetAspect: nil
            )

            let drawSize = view.drawableSize
            let scaleX = drawSize.width / max(processed.extent.width, 1)
            let scaleY = drawSize.height / max(processed.extent.height, 1)
            let scale = max(scaleX, scaleY)
            let scaled = processed.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let tx = (drawSize.width - scaled.extent.width) / 2 - scaled.extent.minX
            let ty = (drawSize.height - scaled.extent.height) / 2 - scaled.extent.minY
            let centered = scaled.transformed(by: CGAffineTransform(translationX: tx, y: ty))

            GRFilterEngine.shared.ciContext.render(
                centered,
                to: drawable.texture,
                commandBuffer: cmd,
                bounds: CGRect(origin: .zero, size: drawSize),
                colorSpace: CGColorSpaceCreateDeviceRGB()
            )
            cmd.present(drawable)
            cmd.commit()
        }
    }
}
