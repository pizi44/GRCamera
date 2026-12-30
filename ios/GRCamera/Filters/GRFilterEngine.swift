import CoreImage
import CoreImage.CIFilterBuiltins
import Metal
import UIKit

final class GRFilterEngine {
    static let shared = GRFilterEngine()

    let mtlDevice: MTLDevice?
    let ciContext: CIContext
    private let srgbSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private var cachedNoiseImage: CIImage?

    private init() {
        let device = MTLCreateSystemDefaultDevice()
        self.mtlDevice = device
        if let device {
            self.ciContext = CIContext(mtlDevice: device, options: [
                .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                .outputPremultiplied: false,
                .cacheIntermediates: false
            ])
        } else {
            self.ciContext = CIContext(options: [.useSoftwareRenderer: false])
        }
    }

    func apply(
        to inputImage: CIImage,
        params: GRRecipeParams,
        lut: CubeLUT? = nil,
        cropZoom: CGFloat = 1.0,
        targetAspect: CGFloat? = nil
    ) -> CIImage {
        var img = inputImage

        // 1. Optional aspect-ratio center crop (keep cropZoom = 1.0 for native optical lenses!)
        if let targetAspect {
            img = centerCrop(img, targetAspect: targetAspect, zoom: cropZoom)
        } else if cropZoom > 1.005 {
            img = centerCrop(img, targetAspect: img.extent.width / max(img.extent.height, 1), zoom: cropZoom)
        }

        let extent = img.extent
        // Scale spatial filter radii proportionally so 48MP (8064x6048) matches live preview aesthetics 1:1
        let resScale = max(0.7, Float(max(extent.width, extent.height) / 1600.0))

        // 2. Clarity (resolution-aware local contrast via unsharp mask)
        if abs(params.clarity) > 0.01 {
            let unsharp = CIFilter.unsharpMask()
            unsharp.inputImage = img
            unsharp.radius = 2.6 * resScale
            unsharp.intensity = Float(params.clarity * 0.9)
            if let out = unsharp.outputImage { img = out }
        }

        // 3. Exposure EV
        if abs(params.ev) > 0.005 {
            let exp = CIFilter.exposureAdjust()
            exp.inputImage = img
            exp.ev = Float(params.ev)
            if let out = exp.outputImage { img = out }
        }

        // 4. White Balance Temperature & Tint
        if abs(params.temperature) > 0.005 || abs(params.tint) > 0.005 {
            let wb = CIFilter.temperatureAndTint()
            wb.inputImage = img
            wb.neutral = CIVector(x: 6500, y: 0)
            wb.targetNeutral = CIVector(
                x: 6500 - params.temperature * 2200,
                y: params.tint * 55
            )
            if let out = wb.outputImage { img = out }
        }

        // 5. Shadows & Highlights
        if abs(params.shadows) > 0.005 || abs(params.highlights) > 0.005 {
            let hs = CIFilter.highlightShadowAdjust()
            hs.inputImage = img
            hs.shadowAmount = Float(params.shadows * 0.65)
            hs.highlightAmount = Float(1.0 + params.highlights * 0.55)
            if let out = hs.outputImage { img = out }
        }

        // 6. 3x3 Color Dye Matrix
        let m = params.colorMatrix
        if m.count == 9 && m != [1, 0, 0, 0, 1, 0, 0, 0, 1] {
            let matrix = CIFilter.colorMatrix()
            matrix.inputImage = img
            matrix.rVector = CIVector(x: m[0], y: m[1], z: m[2], w: 0)
            matrix.gVector = CIVector(x: m[3], y: m[4], z: m[5], w: 0)
            matrix.bVector = CIVector(x: m[6], y: m[7], z: m[8], w: 0)
            matrix.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
            if let out = matrix.outputImage { img = out }
        }

        // 7. Hue shift
        if abs(params.hueShift) > 0.002 {
            let hue = CIFilter.hueAdjust()
            hue.inputImage = img
            hue.angle = Float(params.hueShift * .pi)
            if let out = hue.outputImage { img = out }
        }

        // 8. Contrast S-curve + Matte Film Fade via CIToneCurve
        let c = params.contrast * 0.14
        let lift = params.fade * 0.14
        let curve = CIFilter.toneCurve()
        curve.inputImage = img
        curve.point0 = CGPoint(x: 0.0, y: min(max(lift, 0), 0.35))
        curve.point1 = CGPoint(x: 0.25, y: min(max(0.25 - c + lift * 0.6, 0), 1))
        curve.point2 = CGPoint(x: 0.5, y: 0.5)
        curve.point3 = CGPoint(x: 0.75, y: min(max(0.75 + c, 0), 1))
        curve.point4 = CGPoint(x: 1.0, y: 1.0)
        if let out = curve.outputImage { img = out }

        // 9. Saturation & Vibrance
        if params.mono < 0.99 {
            if abs(params.saturation) > 0.005 {
                let controls = CIFilter.colorControls()
                controls.inputImage = img
                controls.saturation = Float(max(0, 1.0 + params.saturation))
                controls.contrast = 1.0
                controls.brightness = 0.0
                if let out = controls.outputImage { img = out }
            }
            if abs(params.vibrance) > 0.005 {
                let vib = CIFilter.vibrance()
                vib.inputImage = img
                vib.amount = Float(params.vibrance)
                if let out = vib.outputImage { img = out }
            }
        }

        // 10. Monochrome Channel Mixer (GR Hi-Contrast B&W / Hard & Soft Monotone)
        if params.mono > 0.01 {
            let monoFilter = CIFilter.colorMatrix()
            monoFilter.inputImage = img
            let r = params.monoR, g = params.monoG, b = params.monoB
            monoFilter.rVector = CIVector(x: r, y: g, z: b, w: 0)
            monoFilter.gVector = CIVector(x: r, y: g, z: b, w: 0)
            monoFilter.bVector = CIVector(x: r, y: g, z: b, w: 0)
            monoFilter.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
            if let out = monoFilter.outputImage {
                img = params.mono >= 0.99 ? out : mixImages(base: img, overlay: out, amount: params.mono)
            }
        }

        // 11. Optical Halation / Warm Highlight Bloom (resolution-aware)
        if params.halation > 0.01 {
            let bloom = CIFilter.bloom()
            bloom.inputImage = img
            bloom.radius = 12.0 * resScale
            bloom.intensity = Float(params.halation * 0.42)
            if let out = bloom.outputImage?.cropped(to: extent) {
                img = out
            }
        }

        // 12. Custom .cube 3D LUT blending
        if let lut, params.lutStrength > 0.005 {
            let cube = CIFilter.colorCubeWithColorSpace()
            cube.inputImage = img
            cube.cubeDimension = Float(lut.dimension)
            cube.cubeData = lut.rgbaData
            cube.colorSpace = srgbSpace
            if let lutOut = cube.outputImage {
                img = params.lutStrength >= 0.999
                    ? lutOut
                    : mixImages(base: img, overlay: lutOut, amount: params.lutStrength)
            }
        }

        // 13. Optical Vignette
        if params.vignette > 0.01 {
            let vig = CIFilter.vignette()
            vig.inputImage = img
            vig.intensity = Float(params.vignette * 1.45)
            vig.radius = 1.65
            if let out = vig.outputImage { img = out }
        }

        // 14. Organic Film Grain (resolution-aware grain clump size for crisp 48MP prints)
        if params.grain > 0.01 {
            img = applyGrain(to: img, extent: extent, intensity: params.grain, grainScale: CGFloat(max(1.0, resScale * 0.85)))
        }

        return img.cropped(to: extent)
    }

    /// Always outputs UIImage at scale 1.0 so 48MP (8064x6048) pixel dimensions stay exact.
    func renderUIImage(_ ciImage: CIImage) -> UIImage? {
        guard let cg = ciContext.createCGImage(ciImage, from: ciImage.extent, format: .RGBA8, colorSpace: srgbSpace) else {
            return nil
        }
        return UIImage(cgImage: cg, scale: 1.0, orientation: .up)
    }

    private func centerCrop(_ img: CIImage, targetAspect: CGFloat, zoom: CGFloat) -> CIImage {
        let e = img.extent
        let srcAspect = e.width / max(e.height, 1)
        // Preserve orientation: if source is portrait (< 1) and target is landscape (> 1), match orientation
        let effectiveTarget = (srcAspect < 1.0 && targetAspect > 1.0) ? (1.0 / targetAspect) : targetAspect
        var cw = e.width
        var ch = e.height
        if srcAspect > effectiveTarget {
            cw = e.height * effectiveTarget
        } else {
            ch = e.width / effectiveTarget
        }
        cw /= max(zoom, 1.0)
        ch /= max(zoom, 1.0)
        let origin = CGPoint(x: e.midX - cw / 2, y: e.midY - ch / 2)
        return img.cropped(to: CGRect(origin: origin, size: CGSize(width: cw, height: ch)))
            .transformed(by: CGAffineTransform(translationX: -origin.x, y: -origin.y))
    }

    private func mixImages(base: CIImage, overlay: CIImage, amount: Double) -> CIImage {
        let dissolve = CIFilter.dissolveTransition()
        dissolve.inputImage = base
        dissolve.targetImage = overlay
        dissolve.time = Float(min(max(amount, 0), 1))
        return dissolve.outputImage ?? overlay
    }

    private func applyGrain(to img: CIImage, extent: CGRect, intensity: Double, grainScale: CGFloat) -> CIImage {
        if cachedNoiseImage == nil {
            let noise = CIFilter.randomGenerator().outputImage?
                .applyingFilter("CIColorMonochrome", parameters: [
                    kCIInputColorKey: CIColor(red: 0.5, green: 0.5, blue: 0.5),
                    kCIInputIntensityKey: 1.0
                ])
            cachedNoiseImage = noise
        }
        guard let baseNoise = cachedNoiseImage else { return img }
        let alpha = CGFloat(min(intensity * 0.24, 0.26))
        let scaledNoise = grainScale > 1.05
            ? baseNoise.transformed(by: CGAffineTransform(scaleX: grainScale, y: grainScale))
            : baseNoise
        let grainOverlay = scaledNoise
            .cropped(to: extent)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: alpha)
            ])
        let blend = CIFilter.softLightBlendMode()
        blend.inputImage = grainOverlay
        blend.backgroundImage = img
        return blend.outputImage?.cropped(to: extent) ?? img
    }
}
