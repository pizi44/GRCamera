import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct CameraView: View {
    @StateObject private var camera = CameraManager()

    @State private var presets: [GRFilmPreset] = GRFilmPreset.defaults
    @State private var activePreset: GRFilmPreset = GRFilmPreset.defaults[0]
    @State private var params: GRRecipeParams = GRFilmPreset.defaults[0].params
    @State private var activeLUT: CubeLUT?
    @State private var aspect: GRAspectRatio = .native4x3
    @State private var snap: GRSnapDistance = .m2_5
    @State private var grid: GRGridMode = .off
    @State private var showLevel = true
    @State private var frameStyle: GRFrameStyle = .classicWhite
    @State private var showDateStamp = false
    @State private var customNote = ""

    @State private var showRecipeSheet = false
    @State private var showLUTImporter = false
    @State private var showPhotoPicker = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var importedCIImage: CIImage?
    @State private var shutterFlash = false
    @State private var focusPoint: CGPoint?
    @State private var showFocusReticle = false

    private let crimson = Color(red: 0.839, green: 0.231, blue: 0.184)

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()

                // 1. TRUE FULL-SCREEN EDGE-TO-EDGE VIEWFINDER (Native Camera Only — No Sample Image)
                if importedCIImage != nil || camera.latestCIImage != nil {
                    MetalPreviewView(
                        image: importedCIImage ?? camera.latestCIImage,
                        params: params,
                        lut: activeLUT,
                        cropZoom: 1.0,
                        targetAspect: aspect.ratio
                    )
                    .ignoresSafeArea()
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                camera.updatePinchZoom(scale: value)
                            }
                            .onEnded { _ in
                                camera.beginPinchZoom()
                            }
                    )
                    .simultaneousGesture(
                        SpatialTapGesture().onEnded { value in
                            let loc = value.location
                            focusPoint = loc
                            showFocusReticle = true
                            let nx = min(max(loc.x / max(geo.size.width, 1), 0), 1)
                            let ny = min(max(loc.y / max(geo.size.height, 1), 0), 1)
                            camera.focus(at: CGPoint(x: nx, y: ny))
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                showFocusReticle = false
                            }
                        }
                    )
                } else {
                    cameraPermissionOverlay
                }

                // Subtle translucent aspect-ratio crop frame guides over the full-screen preview
                if importedCIImage != nil || camera.latestCIImage != nil {
                    aspectGuideOverlay(in: geo.size)
                        .allowsHitTesting(false)
                }

                gridOverlay
                    .allowsHitTesting(false)

                horizonOverlay
                    .allowsHitTesting(false)

                if showFocusReticle, let pt = focusPoint {
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.green, lineWidth: 1.6)
                        .frame(width: 66, height: 66)
                        .position(pt)
                        .allowsHitTesting(false)
                }

                Color.white
                    .opacity(shutterFlash ? 0.85 : 0)
                    .ignoresSafeArea()
                    .animation(.easeOut(duration: 0.08), value: shutterFlash)
                    .allowsHitTesting(false)

                // 2. FLOATING TRANSLUCENT HUD OVERLAYS
                VStack(spacing: 0) {
                    floatingTopBar
                        .padding(.top, geo.safeAreaInsets.top + 6)

                    // Status toast
                    if let msg = camera.statusMessage {
                        Text(msg)
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                            .padding(.top, 8)
                            .transition(.opacity)
                            .onAppear {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                                    camera.statusMessage = nil
                                }
                            }
                    }

                    Spacer()

                    floatingBottomDeck
                        .padding(.bottom, max(geo.safeAreaInsets.bottom, 12) + 6)
                }
            }
            .ignoresSafeArea()
        }
        .onAppear { syncCameraState() }
        .onChange(of: params) { _, _ in syncCameraState() }
        .onChange(of: aspect) { _, _ in syncCameraState() }
        .onChange(of: frameStyle) { _, _ in syncCameraState() }
        .onChange(of: showDateStamp) { _, _ in syncCameraState() }
        .onChange(of: customNote) { _, _ in syncCameraState() }
        .onChange(of: selectedPhotoItem) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self),
                   let ci = CIImage(data: data, options: [.applyOrientationProperty: true]) {
                    await MainActor.run { importedCIImage = ci }
                }
            }
        }
        .sheet(isPresented: $showRecipeSheet) {
            RecipeEditorSheet(
                activePreset: $activePreset,
                params: $params,
                presets: $presets,
                activeLUT: $activeLUT,
                snap: $snap,
                frameStyle: $frameStyle,
                showDateStamp: $showDateStamp,
                customNote: $customNote,
                camera: camera,
                onImportLUT: { showLUTImporter = true },
                onApplySnap: { camera.applySnapFocus($0) }
            )
            .presentationDetents([.medium, .large])
        }
        .fileImporter(
            isPresented: $showLUTImporter,
            allowedContentTypes: [UTType(filenameExtension: "cube") ?? .plainText]
        ) { result in
            if case .success(let url) = result,
               let lut = try? CubeLUTParser.parse(url: url) {
                activeLUT = lut
                camera.activeLUT = lut
            }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItem, matching: .images)
    }

    // MARK: - Native Camera Permission Prompt

    private var cameraPermissionOverlay: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.aperture")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(.white.opacity(0.88))
            Text(camera.cameraAuthDenied ? "需要相機與相簿權限" : "正在啟用原生相機…")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
            Text("GR Cam 直接讀取 iPhone 原生鏡頭與 48MP 感光元件，拍攝後自動儲存至相簿。")
                .font(.system(size: 12.5))
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            if camera.cameraAuthDenied {
                Button {
                    camera.openAppSettings()
                } label: {
                    Text("前往設定開啟權限")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(.white)
                        .clipShape(Capsule())
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    // MARK: - Top Translucent HUD

    private var floatingTopBar: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                // Brand + live sensor badge
                HStack(spacing: 6) {
                    Text("GR")
                        .font(.system(size: 13.5, weight: .bold))
                        .tracking(1.5)
                    Circle().fill(crimson).frame(width: 5, height: 5)
                    Text(camera.isRunning ? "LIVE" : (importedCIImage != nil ? "EDIT" : "CAM"))
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(camera.isRunning ? crimson : Color.white.opacity(0.14))
                        .clipShape(Capsule())
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(Color.black.opacity(0.45))
                .background(.ultraThinMaterial)
                .clipShape(Capsule())

                // 48MP / 12MP toggle badge
                Button {
                    camera.toggle48MP()
                } label: {
                    Text(camera.isMax48MPEnabled ? "\(camera.activeLens.megapixels)MP" : "12MP")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .frame(height: 32)
                        .background(camera.isMax48MPEnabled ? Color.white.opacity(0.22) : Color.black.opacity(0.45))
                        .clipShape(Capsule())
                }

                Spacer()

                HStack(spacing: 5) {
                    Button {
                        let all = GRAspectRatio.allCases
                        if let idx = all.firstIndex(of: aspect) {
                            aspect = all[(idx + 1) % all.count]
                        }
                    } label: {
                        Text(aspect.rawValue)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .frame(height: 32)
                            .background(Color.black.opacity(0.45))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    Button {
                        let all = GRGridMode.allCases
                        if let idx = all.firstIndex(of: grid) {
                            grid = all[(idx + 1) % all.count]
                        }
                    } label: {
                        Image(systemName: "grid")
                            .font(.system(size: 12.5))
                            .frame(width: 32, height: 32)
                            .background(grid == .off ? Color.black.opacity(0.45) : Color.white.opacity(0.22))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    Button { showLevel.toggle() } label: {
                        Image(systemName: "level")
                            .font(.system(size: 12.5))
                            .frame(width: 32, height: 32)
                            .background(showLevel ? Color.white.opacity(0.22) : Color.black.opacity(0.45))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    Button { camera.captureRAW.toggle() } label: {
                        Text("RAW")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 7)
                            .frame(height: 32)
                            .background(camera.captureRAW ? crimson : Color.black.opacity(0.45))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)

            // Secondary telemetry strip showing exact native lens resolution & preset
            HStack {
                Text("\(activePreset.code) · \(camera.activeLens.focalText) \(camera.activeLens.apertureText)")
                Spacer()
                Text(camera.activeResolutionText)
            }
            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white.opacity(0.86))
            .shadow(color: .black.opacity(0.85), radius: 3)
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Subtle Aspect Guide Mask over Full-Screen Preview

    @ViewBuilder
    private func aspectGuideOverlay(in size: CGSize) -> some View {
        if let target = aspect.ratio {
            let portraitTarget = (size.height > size.width && target > 1.0) ? (1.0 / target) : target
            let screenAspect = size.width / max(size.height, 1)
            if abs(portraitTarget - screenAspect) > 0.06 {
                let frameW = (screenAspect > portraitTarget) ? size.height * portraitTarget : size.width
                let frameH = (screenAspect > portraitTarget) ? size.height : size.width / portraitTarget
                Rectangle()
                    .fill(.clear)
                    .frame(width: frameW, height: frameH)
                    .overlay(Rectangle().stroke(Color.white.opacity(0.32), lineWidth: 0.7))
                    .shadow(color: .black.opacity(0.55), radius: 0)
            }
        }
    }

    // MARK: - Grids & Horizon

    @ViewBuilder
    private var gridOverlay: some View {
        if grid != .off {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                Path { path in
                    if grid == .thirds {
                        path.move(to: CGPoint(x: w / 3, y: 0)); path.addLine(to: CGPoint(x: w / 3, y: h))
                        path.move(to: CGPoint(x: 2 * w / 3, y: 0)); path.addLine(to: CGPoint(x: 2 * w / 3, y: h))
                        path.move(to: CGPoint(x: 0, y: h / 3)); path.addLine(to: CGPoint(x: w, y: h / 3))
                        path.move(to: CGPoint(x: 0, y: 2 * h / 3)); path.addLine(to: CGPoint(x: w, y: 2 * h / 3))
                    } else if grid == .golden {
                        path.move(to: CGPoint(x: w * 0.382, y: 0)); path.addLine(to: CGPoint(x: w * 0.382, y: h))
                        path.move(to: CGPoint(x: w * 0.618, y: 0)); path.addLine(to: CGPoint(x: w * 0.618, y: h))
                        path.move(to: CGPoint(x: 0, y: h * 0.382)); path.addLine(to: CGPoint(x: w, y: h * 0.382))
                        path.move(to: CGPoint(x: 0, y: h * 0.618)); path.addLine(to: CGPoint(x: w, y: h * 0.618))
                    } else if grid == .cross {
                        path.move(to: CGPoint(x: w / 2, y: 0)); path.addLine(to: CGPoint(x: w / 2, y: h))
                        path.move(to: CGPoint(x: 0, y: h / 2)); path.addLine(to: CGPoint(x: w, y: h / 2))
                    }
                }
                .stroke(Color.white.opacity(0.28), lineWidth: 0.7)
            }
        }
    }

    @ViewBuilder
    private var horizonOverlay: some View {
        if showLevel {
            let locked = abs(camera.rollDegrees) < 1.2
            Rectangle()
                .fill(locked ? Color.green : Color.white.opacity(0.75))
                .frame(width: 96, height: 1.5)
                .rotationEffect(.degrees(-min(max(camera.rollDegrees, -25), 25)))
        }
    }

    // MARK: - Floating Bottom Deck (Hardware Optical Lenses + Presets + Shutter)

    private var floatingBottomDeck: some View {
        VStack(spacing: 11) {
            // Native Hardware Optical Zoom Selector (0.5× / 1× / 2× / 3× / 5×)
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(camera.availableLenses) { lens in
                        let selected = (camera.cameraPosition == .back && camera.activeLens.id == lens.id)
                        Button {
                            importedCIImage = nil
                            camera.switchToLens(lens)
                        } label: {
                            Text(selected ? "\(lens.label) \(lens.focalMM)mm" : lens.label)
                                .font(.system(size: 11.5, weight: selected ? .bold : .semibold, design: .monospaced))
                                .foregroundStyle(selected ? .yellow : .white)
                                .padding(.horizontal, selected ? 11 : 9)
                                .frame(height: 30)
                                .background(selected ? Color.white.opacity(0.22) : .clear)
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(3)
                .background(Color.black.opacity(0.48))
                .background(.ultraThinMaterial)
                .clipShape(Capsule())

                Button { showPhotoPicker = true } label: {
                    Image(systemName: "photo")
                        .font(.system(size: 13))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Color.black.opacity(0.48))
                        .clipShape(Circle())
                }
                Button {
                    importedCIImage = nil
                    camera.switchCamera()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera")
                        .font(.system(size: 13))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Color.black.opacity(0.48))
                        .clipShape(Circle())
                }
            }

            // GR Film Preset Ribbon
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(presets) { preset in
                        let isSelected = preset.id == activePreset.id
                        Button {
                            activePreset = preset
                            params = preset.params
                        } label: {
                            VStack(spacing: 3) {
                                Text(preset.code)
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white)
                                    .frame(width: 52, height: 31)
                                    .background(isSelected ? Color.white.opacity(0.26) : Color.black.opacity(0.45))
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(isSelected ? crimson : Color.white.opacity(0.16), lineWidth: isSelected ? 1.6 : 0.8)
                                    )
                                Text(preset.nameZh)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(isSelected ? .white : .white.opacity(0.75))
                                    .shadow(color: .black.opacity(0.8), radius: 2)
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
            }

            // Shutter Row
            HStack {
                Group {
                    if let img = camera.lastCapturedImage {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: "photo.on.rectangle")
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                .frame(width: 48, height: 48)
                .background(Color.black.opacity(0.45))
                .clipShape(RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.26), lineWidth: 1))

                Spacer()

                Button {
                    shutterFlash = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { shutterFlash = false }
                    camera.capturePhoto()
                } label: {
                    ZStack {
                        Circle()
                            .stroke(crimson, lineWidth: 2.2)
                            .frame(width: 74, height: 74)
                            .background(Circle().fill(Color.black.opacity(0.28)))
                        Circle()
                            .fill(Color(white: 0.95))
                            .frame(width: 60, height: 60)
                    }
                }

                Spacer()

                Button {
                    showRecipeSheet = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 20))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Color.black.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 11))
                        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.26), lineWidth: 1))
                }
            }
            .padding(.horizontal, 26)

            // Exposure / Snap footer telemetry
            HStack {
                Text("1/\(Int(camera.shutterDenominator))  ISO \(Int(camera.isoValue))  EV \(String(format: "%+.1f", params.ev))")
                Spacer()
                Text(snap == .auto ? "AF-S" : "SNAP \(snap.rawValue)")
            }
            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white.opacity(0.75))
            .shadow(color: .black.opacity(0.85), radius: 2)
            .padding(.horizontal, 26)
        }
        .padding(.top, 10)
        .background(
            LinearGradient(
                colors: [.clear, .black.opacity(0.55), .black.opacity(0.78)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        )
    }

    private func syncCameraState() {
        camera.activeParams = params
        camera.activeRecipeName = activePreset.name
        camera.activeLUT = activeLUT
        camera.aspectRatio = aspect
        camera.frameStyle = frameStyle
        camera.showDateStamp = showDateStamp
        camera.customNote = customNote
        camera.evBias = Float(params.ev)
        camera.applyExposureSettings()
    }
}
