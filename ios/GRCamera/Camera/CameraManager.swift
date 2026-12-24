import AVFoundation
import CoreImage
import CoreMotion
import Photos
import UIKit

final class CameraManager: NSObject, ObservableObject {
    @Published var isAuthorized = false
    @Published var isRunning = false
    @Published var latestCIImage: CIImage?
    @Published var lastCapturedImage: UIImage?
    @Published var rollDegrees: Double = 0.0
    @Published var cameraPosition: AVCaptureDevice.Position = .back
    @Published var statusMessage: String?

    // Pro manual hardware controls
    @Published var isManualExposure = false
    @Published var isoValue: Float = 400
    @Published var shutterDenominator: Double = 250 // e.g., 1/250s
    @Published var evBias: Float = 0.0
    @Published var wbKelvin: Float = 5500
    @Published var captureRAW = false

    // Filter state mirrored for still capture processing
    var activeParams: GRRecipeParams = GRFilmPreset.defaults[0].params
    var activeRecipeName: String = GRFilmPreset.defaults[0].name
    var activeLUT: CubeLUT?
    var aspectRatio: GRAspectRatio = .threeTwo
    var focalLength: GRFocalLength = .f28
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

    override init() {
        super.init()
        checkAuthorizationAndSetup()
        startMotionLevel()
    }

    deinit {
        motionManager.stopDeviceMotionUpdates()
    }

    private func checkAuthorizationAndSetup() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isAuthorized = true
            sessionQueue.async { self.configureSession() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.isAuthorized = granted
                    if granted {
                        self?.sessionQueue.async { self?.configureSession() }
                    }
                }
            }
        default:
            isAuthorized = false
        }
    }

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .photo

        // Remove old inputs
        session.inputs.forEach { session.removeInput($0) }

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: cameraPosition),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            return
        }
        session.addInput(input)
        currentDevice = device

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
            }
        }

        if let conn = videoOutput.connection(with: .video), conn.isVideoRotationAngleSupported(90) {
            conn.videoRotationAngle = 90
            conn.isVideoMirrored = (cameraPosition == .front)
        }
        session.commitConfiguration()
        session.startRunning()
        DispatchQueue.main.async { self.isRunning = self.session.isRunning }
    }

    func switchCamera() {
        cameraPosition = (cameraPosition == .back) ? .front : .back
        sessionQueue.async { self.configureSession() }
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
            if self.captureRAW,
               let rawType = self.photoOutput.availableRawPhotoPixelFormatTypes.first {
                settings = AVCapturePhotoSettings(rawPixelFormatType: rawType, processedFormat: processedFormat)
            } else {
                settings = AVCapturePhotoSettings(format: processedFormat)
            }
            settings.photoQualityPrioritization = .quality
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
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { self.statusMessage = "未取得相簿儲存權限" }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                let req = PHAssetCreationRequest.forAsset()
                if let jpeg = image.jpegData(compressionQuality: 0.94) {
                    req.addResource(with: .photo, data: jpeg, options: nil)
                }
                if let rawURL {
                    req.addResource(with: .alternatePhoto, fileURL: rawURL, options: nil)
                }
            } completionHandler: { [weak self] success, _ in
                if let rawURL { try? FileManager.default.removeItem(at: rawURL) }
                DispatchQueue.main.async {
                    self?.statusMessage = success ? "已儲存至 iPhone 相簿" : "儲存失敗"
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

        let filtered = GRFilterEngine.shared.apply(
            to: ci,
            params: activeParams,
            lut: activeLUT,
            cropZoom: focalLength.cropZoom,
            targetAspect: aspectRatio.ratio
        )
        guard let filteredUI = GRFilterEngine.shared.renderUIImage(filtered) else { return }

        let meta = GRFrameMetadata(
            style: frameStyle,
            model: focalLength.modelName,
            focal: focalLength.rawValue,
            aperture: "f/2.8",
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
