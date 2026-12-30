import AVFoundation
import CoreImage
import CoreMotion
import Photos
import UIKit

final class CameraManager: NSObject, ObservableObject {
    @Published var isAuthorized = false
    @Published var cameraAuthDenied = false
    @Published var photoAuthorized = false
    @Published var photoAuthStatus: PHAuthorizationStatus = .notDetermined
    @Published var isRunning = false
    @Published var latestCIImage: CIImage?
    @Published var lastCapturedImage: UIImage?
    @Published var rollDegrees: Double = 0.0
    @Published var cameraPosition: AVCaptureDevice.Position = .back
    @Published var statusMessage: String?

    // Native hardware lens discovery & live resolution telemetry
    @Published var availableLenses: [GRHardwareLens] = [.demoFallback]
    @Published var activeLens: GRHardwareLens = .demoFallback
    @Published var currentZoomFactor: CGFloat = 1.0
    @Published var activeResolutionText: String = "等待相機授權…"
    @Published var isMax48MPEnabled: Bool = true

    // Pro manual hardware controls
    @Published var isManualExposure = false
    @Published var isoValue: Float = 400
    @Published var shutterDenominator: Double = 250 // e.g., 1/250s
    @Published var evBias: Float = 0.0
    @Published var wbKelvin: Float = 5500
    @Published var captureRAW = false {
        didSet { sessionQueue.async { self.syncPhotoOutputRAWMode() } }
    }

    // Filter state mirrored for still capture processing
    var activeParams: GRRecipeParams = GRFilmPreset.defaults[0].params
    var activeRecipeName: String = GRFilmPreset.defaults[0].name
    var activeLUT: CubeLUT?
    var aspectRatio: GRAspectRatio = .native4x3
    var frameStyle: GRFrameStyle = .classicWhite
    var showDateStamp = false
    var customNote = ""

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.grfilm.camera.session")
    private let videoOutput = AVCaptureVideoDataOutput()
    private let photoOutput = AVCapturePhotoOutput()
    private let motionManager = CMMotionManager()
    private var currentDevice: AVCaptureDevice?
    private var rawTempURL: URL?
    private var lastCaptureLensMeta: (focal: String, aperture: String, model: String) = ("24mm", "f/1.8", "iPhone Pro")
    private var pinchBaseZoom: CGFloat = 1.0

    override init() {
        super.init()
        photoAuthStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        photoAuthorized = (photoAuthStatus == .authorized || photoAuthStatus == .limited)
        requestInitialPermissions()
        startMotionLevel()
    }

    deinit {
        motionManager.stopDeviceMotionUpdates()
    }

    func requestInitialPermissions() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            DispatchQueue.main.async {
                self.isAuthorized = true
                self.cameraAuthDenied = false
            }
            sessionQueue.async {
                self.discoverHardwareLenses()
                self.configureSession(for: self.activeLens)
            }
            requestPhotoLibraryPermission()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.isAuthorized = granted
                    self?.cameraAuthDenied = !granted
                    if granted {
                        self?.sessionQueue.async {
                            self?.discoverHardwareLenses()
                            self?.configureSession(for: self?.activeLens ?? .demoFallback)
                        }
                    }
                    // Immediately follow up with native Photo Library permission for saving/importing
                    self?.requestPhotoLibraryPermission()
                }
            }
        default:
            DispatchQueue.main.async {
                self.isAuthorized = false
                self.cameraAuthDenied = true
                self.activeResolutionText = "未授權相機"
            }
            requestPhotoLibraryPermission()
        }
    }

    func requestPhotoLibraryPermission() {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if current == .notDetermined {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] status in
                DispatchQueue.main.async {
                    self?.photoAuthStatus = status
                    self?.photoAuthorized = (status == .authorized || status == .limited)
                }
            }
        } else {
            DispatchQueue.main.async {
                self.photoAuthStatus = current
                self.photoAuthorized = (current == .authorized || current == .limited)
            }
        }
    }

    func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: - Native Hardware Lens Discovery (0.5× / 1× / 2× 48MP crop / 3× / 5×)

    private func bestPhotoFormat(for device: AVCaptureDevice) -> (format: AVCaptureDevice.Format, maxDims: CMVideoDimensions) {
        var chosenFormat = device.activeFormat
        var chosenDims = CMVideoDimensions(width: 4032, height: 3024)
        var bestScore: Int64 = -1

        for format in device.formats {
            let vDims = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let vAspect = Double(vDims.width) / max(Double(vDims.height), 1.0)
            let is4x3 = (vAspect >= 1.28 && vAspect <= 1.40)

            for dims in format.supportedMaxPhotoDimensions {
                let pixels = Int64(dims.width) * Int64(dims.height)
                // Prefer highest native megapixel readout (48MP 8064x6048) and 4:3 full-sensor formats
                let score = pixels * 10 + (is4x3 ? 5 : 0) + (format.isHighPhotoQualitySupported ? 2 : 0)
                if score > bestScore {
                    bestScore = score
                    chosenFormat = format
                    chosenDims = dims
                }
            }
        }
        return (chosenFormat, chosenDims)
    }

    private func discoverHardwareLenses() {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera, .builtInTelephotoCamera],
            mediaType: .video,
            position: .back
        )
        let devices = discovery.devices
        guard !devices.isEmpty else { return }

        // Find base wide camera focal length for optical multiplier display
        var baseWideMM: Double = 24.0
        var built: [GRHardwareLens] = []

        if let wide = devices.first(where: { $0.deviceType == .builtInWideAngleCamera }) {
            let best = bestPhotoFormat(for: wide)
            let fovDeg = Double(best.format.videoFieldOfView)
            if fovDeg > 10 && fovDeg < 160 {
                baseWideMM = 18.0 / max(tan((fovDeg * .pi / 180.0) / 2.0), 0.05)
            }
        }

        for device in devices {
            let best = bestPhotoFormat(for: device)
            let fovDeg = Double(best.format.videoFieldOfView)
            let equivMM = (fovDeg > 5 && fovDeg < 170)
                ? Int((18.0 / max(tan((fovDeg * .pi / 180.0) / 2.0), 0.05)).rounded())
                : Int(baseWideMM.rounded())

            let ratio = baseWideMM / max(Double(equivMM), 1.0)
            let label: String
            switch device.deviceType {
            case .builtInUltraWideCamera:
                label = "0.5×"
            case .builtInWideAngleCamera:
                label = "1×"
            case .builtInTelephotoCamera:
                let rounded = (ratio * 2.0).rounded() / 2.0
                label = (rounded.truncatingRemainder(dividingBy: 1.0) == 0)
                    ? "\(Int(rounded))×"
                    : String(format: "%.1f×", rounded)
            default:
                label = "\(equivMM)mm"
            }

            let lens = GRHardwareLens(
                id: "\(device.uniqueID)_1x",
                label: label,
                focalMM: equivMM,
                deviceUniqueID: device.uniqueID,
                zoomFactor: 1.0,
                maxWidth: best.maxDims.width,
                maxHeight: best.maxDims.height,
                aperture: device.lensAperture,
                isLosslessSensorCrop: false
            )
            built.append(lens)

            // Expose native lossless 2× sensor crop on 48MP main wide lens (12MP center crop, ~48mm)
            let maxPixels = Int64(best.maxDims.width) * Int64(best.maxDims.height)
            if device.deviceType == .builtInWideAngleCamera && maxPixels >= 40_000_000 {
                let crop2x = GRHardwareLens(
                    id: "\(device.uniqueID)_2x",
                    label: "2×",
                    focalMM: equivMM * 2,
                    deviceUniqueID: device.uniqueID,
                    zoomFactor: 2.0,
                    maxWidth: best.maxDims.width / 2,
                    maxHeight: best.maxDims.height / 2,
                    aperture: device.lensAperture,
                    isLosslessSensorCrop: true
                )
                built.append(crop2x)
            }
        }

        built.sort { $0.focalMM < $1.focalMM }
        let defaultLens = built.first(where: { $0.label == "1×" }) ?? built[0]

        DispatchQueue.main.async {
            self.availableLenses = built
            self.activeLens = defaultLens
            self.activeResolutionText = defaultLens.resolutionText
        }
    }

    // MARK: - Session Configuration (48MP Max Photo Dimensions)

    private func configureSession(for targetLens: GRHardwareLens, positionOverride: AVCaptureDevice.Position? = nil) {
        let pos = positionOverride ?? cameraPosition
        session.beginConfiguration()
        session.sessionPreset = .photo

        session.inputs.forEach { session.removeInput($0) }

        let resolvedDevice: AVCaptureDevice?
        if pos == .front {
            resolvedDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        } else {
            resolvedDevice = AVCaptureDevice(uniqueID: targetLens.deviceUniqueID)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        }

        guard let device = resolvedDevice,
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }

        session.addInput(input)
        currentDevice = device

        // Lock device onto the highest-resolution 4:3 format (up to 48MP 8064×6048)
        let best = bestPhotoFormat(for: device)
        do {
            try device.lockForConfiguration()
            device.activeFormat = best.format
            let clampedZoom = min(max(targetLens.zoomFactor, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
            device.videoZoomFactor = (pos == .front) ? 1.0 : clampedZoom
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            device.unlockForConfiguration()
        } catch {}

        if session.outputs.isEmpty {
            videoOutput.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            videoOutput.alwaysDiscardsLateVideoFrames = true
            videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "com.grfilm.camera.video"))
            if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
            if session.canAddOutput(photoOutput) {
                session.addOutput(photoOutput)
                photoOutput.maxPhotoQualityPrioritization = .quality
                if #available(iOS 17.0, *), photoOutput.isAutoDeferredPhotoDeliverySupported {
                    photoOutput.isAutoDeferredPhotoDeliveryEnabled = false
                }
            }
        }

        // Apply maximum supported photo dimensions (48MP!) AFTER adding input & setting activeFormat
        let chosenMaxDims = isMax48MPEnabled
            ? best.maxDims
            : CMVideoDimensions(width: min(best.maxDims.width, 4032), height: min(best.maxDims.height, 3024))
        photoOutput.maxPhotoDimensions = chosenMaxDims
        syncPhotoOutputRAWMode()

        if let conn = videoOutput.connection(with: .video), conn.isVideoRotationAngleSupported(90) {
            conn.videoRotationAngle = 90
            conn.isVideoMirrored = (pos == .front)
        }
        if let pConn = photoOutput.connection(with: .video), pConn.isVideoRotationAngleSupported(90) {
            pConn.videoRotationAngle = 90
            pConn.isVideoMirrored = (pos == .front)
        }

        session.commitConfiguration()
        if !session.isRunning {
            session.startRunning()
        }

        let mp = Int((Double(chosenMaxDims.width) * Double(chosenMaxDims.height) / 1_000_000.0).rounded())
        let resText = (pos == .front)
            ? "\(mp)MP · \(chosenMaxDims.width)×\(chosenMaxDims.height)"
            : (targetLens.isLosslessSensorCrop
                ? "12MP · \(targetLens.maxWidth)×\(targetLens.maxHeight) (2×無損)"
                : "\(mp)MP · \(chosenMaxDims.width)×\(chosenMaxDims.height)")

        DispatchQueue.main.async {
            self.isRunning = self.session.isRunning
            self.currentZoomFactor = device.videoZoomFactor
            self.activeResolutionText = resText
        }
    }

    private func syncPhotoOutputRAWMode() {
        if photoOutput.isAppleProRAWSupported {
            photoOutput.isAppleProRAWEnabled = captureRAW
        }
    }

    // MARK: - Optical Lens Switching & Pinch-to-Zoom

    func switchToLens(_ lens: GRHardwareLens) {
        let samePhysicalDevice = (cameraPosition == .back && currentDevice?.uniqueID == lens.deviceUniqueID)
        cameraPosition = .back
        activeLens = lens

        sessionQueue.async {
            if samePhysicalDevice, let device = self.currentDevice {
                do {
                    try device.lockForConfiguration()
                    let z = min(max(lens.zoomFactor, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
                    device.ramp(toVideoZoomFactor: z, withRate: 14.0)
                    device.unlockForConfiguration()
                } catch {}
                let resText = lens.isLosslessSensorCrop
                    ? "12MP · \(lens.maxWidth)×\(lens.maxHeight) (2×無損)"
                    : lens.resolutionText
                DispatchQueue.main.async {
                    self.currentZoomFactor = lens.zoomFactor
                    self.activeResolutionText = resText
                }
            } else {
                self.configureSession(for: lens, positionOverride: .back)
            }
        }
    }

    func switchCamera() {
        cameraPosition = (cameraPosition == .back) ? .front : .back
        sessionQueue.async {
            self.configureSession(for: self.activeLens, positionOverride: self.cameraPosition)
        }
    }

    func toggle48MP() {
        isMax48MPEnabled.toggle()
        sessionQueue.async {
            guard let device = self.currentDevice else { return }
            let best = self.bestPhotoFormat(for: device)
            let dims = self.isMax48MPEnabled
                ? best.maxDims
                : CMVideoDimensions(width: min(best.maxDims.width, 4032), height: min(best.maxDims.height, 3024))
            self.photoOutput.maxPhotoDimensions = dims
            let mp = Int((Double(dims.width) * Double(dims.height) / 1_000_000.0).rounded())
            DispatchQueue.main.async {
                self.activeResolutionText = "\(mp)MP · \(dims.width)×\(dims.height)"
                self.statusMessage = self.isMax48MPEnabled ? "已啟用原生最高畫素（最高 48MP）" : "已切換為標準 12MP 輸出"
            }
        }
    }

    func beginPinchZoom() {
        pinchBaseZoom = currentZoomFactor
    }

    func updatePinchZoom(scale: CGFloat) {
        sessionQueue.async {
            guard let device = self.currentDevice else { return }
            let target = min(max(self.pinchBaseZoom * scale, device.minAvailableVideoZoomFactor), min(device.maxAvailableVideoZoomFactor, 15.0))
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = target
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.currentZoomFactor = target
                }
            } catch {}
        }
    }

    func applySnapFocus(_ snap: GRSnapDistance) {
        sessionQueue.async {
            guard let device = self.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                if let pos = snap.lensPosition, device.isLockingFocusWithCustomLensPositionSupported {
                    device.setFocusModeLocked(lensPosition: pos)
                } else if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func focus(at normalizedPoint: CGPoint) {
        sessionQueue.async {
            guard let device = self.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = normalizedPoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = normalizedPoint
                    device.exposureMode = .autoExpose
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func applyExposureSettings() {
        sessionQueue.async {
            guard let device = self.currentDevice else { return }
            do {
                try device.lockForConfiguration()
                if self.isManualExposure, device.isExposureModeSupported(.custom) {
                    let minISO = device.activeFormat.minISO
                    let maxISO = device.activeFormat.maxISO
                    let iso = min(max(self.isoValue, minISO), maxISO)
                    let dur = CMTime(seconds: 1.0 / max(self.shutterDenominator, 1), preferredTimescale: 1_000_000)
                    let clampedDur = CMTimeClampToRange(
                        dur,
                        range: CMTimeRange(start: device.activeFormat.minExposureDuration, duration: CMTimeSubtract(device.activeFormat.maxExposureDuration, device.activeFormat.minExposureDuration))
                    )
                    device.setExposureModeCustom(duration: clampedDur, iso: iso)
                } else if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                    let bias = min(max(self.evBias, device.minExposureTargetBias), device.maxExposureTargetBias)
                    device.setExposureTargetBias(bias)
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func applyWhiteBalanceKelvin(_ kelvin: Float) {
        sessionQueue.async {
            guard let device = self.currentDevice, device.isWhiteBalanceModeSupported(.locked) else { return }
            let tempTint = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: kelvin, tint: 0)
            var gains = device.deviceWhiteBalanceGains(for: tempTint)
            let maxGain = device.maxWhiteBalanceGain
            gains.redGain = min(max(gains.redGain, 1.0), maxGain)
            gains.greenGain = min(max(gains.greenGain, 1.0), maxGain)
            gains.blueGain = min(max(gains.blueGain, 1.0), maxGain)
            do {
                try device.lockForConfiguration()
                device.setWhiteBalanceModeLocked(with: gains)
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func capturePhoto() {
        sessionQueue.async {
            let processedFormat: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.hevc]
            let settings: AVCapturePhotoSettings
            if self.captureRAW {
                let rawType = self.photoOutput.availableRawPhotoPixelFormatTypes.first(where: {
                    AVCapturePhotoOutput.isAppleProRAWPixelFormat($0)
                }) ?? self.photoOutput.availableRawPhotoPixelFormatTypes.first
                if let rawType {
                    settings = AVCapturePhotoSettings(rawPixelFormatType: rawType, processedFormat: processedFormat)
                } else {
                    settings = AVCapturePhotoSettings(format: processedFormat)
                }
            } else {
                settings = AVCapturePhotoSettings(format: processedFormat)
            }

            settings.photoQualityPrioritization = .quality
            // Request full native 48MP resolution (or 12MP for 2× lossless crop / older lens)
            let targetDims: CMVideoDimensions
            if self.cameraPosition == .back && self.activeLens.isLosslessSensorCrop {
                targetDims = CMVideoDimensions(
                    width: min(self.photoOutput.maxPhotoDimensions.width, self.activeLens.maxWidth),
                    height: min(self.photoOutput.maxPhotoDimensions.height, self.activeLens.maxHeight)
                )
            } else {
                targetDims = self.photoOutput.maxPhotoDimensions
            }
            settings.maxPhotoDimensions = targetDims

            let modelName = UIDevice.current.model.uppercased()
            self.lastCaptureLensMeta = (
                focal: self.cameraPosition == .front ? "23mm" : self.activeLens.focalText,
                aperture: self.cameraPosition == .front ? "f/1.9" : self.activeLens.apertureText,
                model: "\(modelName) · GR"
            )
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func startMotionLevel() {
        guard motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let gravity = data?.gravity else { return }
            let angle = atan2(gravity.x, -gravity.y) * 180.0 / .pi
            self?.rollDegrees = angle
        }
    }

    private func saveToPhotos(image: UIImage, rawURL: URL?) {
        let performSave = {
            PHPhotoLibrary.shared().performChanges {
                let req = PHAssetCreationRequest.forAsset()
                if let jpeg = image.jpegData(compressionQuality: 0.95) {
                    req.addResource(with: .photo, data: jpeg, options: nil)
                }
                if let rawURL {
                    req.addResource(with: .alternatePhoto, fileURL: rawURL, options: nil)
                }
            } completionHandler: { [weak self] success, _ in
                if let rawURL { try? FileManager.default.removeItem(at: rawURL) }
                let pxW = Int(image.size.width), pxH = Int(image.size.height)
                DispatchQueue.main.async {
                    self?.statusMessage = success ? "已儲存 \(pxW)×\(pxH) 至相簿" : "相簿儲存失敗"
                }
            }
        }

        let current = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if current == .authorized || current == .limited {
            performSave()
            return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            DispatchQueue.main.async {
                self?.photoAuthStatus = status
                self?.photoAuthorized = (status == .authorized || status == .limited)
            }
            if status == .authorized || status == .limited {
                performSave()
            } else {
                if let rawURL { try? FileManager.default.removeItem(at: rawURL) }
                DispatchQueue.main.async {
                    self?.statusMessage = "未取得相簿儲存權限，請至設定開啟"
                }
            }
        }
    }
}

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ci = CIImage(cvPixelBuffer: pb)
        DispatchQueue.main.async {
            self.latestCIImage = ci
        }
    }
}

extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil else { return }
        if photo.isRawPhoto {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("GR_\(Int(Date().timeIntervalSince1970)).dng")
            if let data = photo.fileDataRepresentation() {
                try? data.write(to: url)
                self.rawTempURL = url
            }
            return
        }

        guard let data = photo.fileDataRepresentation(),
              let ci = CIImage(data: data, options: [.applyOrientationProperty: true]) else { return }

        // Optical lenses already match native focal length — keep cropZoom = 1.0!
        let filtered = GRFilterEngine.shared.apply(
            to: ci,
            params: activeParams,
            lut: activeLUT,
            cropZoom: 1.0,
            targetAspect: aspectRatio.ratio
        )
        guard let filteredUI = GRFilterEngine.shared.renderUIImage(filtered) else { return }

        let meta = GRFrameMetadata(
            style: frameStyle,
            model: lastCaptureLensMeta.model,
            focal: lastCaptureLensMeta.focal,
            aperture: lastCaptureLensMeta.aperture,
            shutter: "1/\(Int(shutterDenominator))s",
            iso: "\(Int(isoValue))",
            recipeName: activeLUT != nil ? "\(activeRecipeName) + LUT" : activeRecipeName,
            note: customNote,
            showDateStamp: showDateStamp,
            date: Date()
        )
        let framed = GRFrameRenderer.render(image: filteredUI, meta: meta)
        DispatchQueue.main.async {
            self.lastCapturedImage = framed
        }
        saveToPhotos(image: framed, rawURL: rawTempURL)
        rawTempURL = nil
    }
}
