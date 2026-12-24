import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct CameraView: View {
    @StateObject private var camera = CameraManager()

    @State private var presets: [GRFilmPreset] = GRFilmPreset.defaults
    @State private var activePreset: GRFilmPreset = GRFilmPreset.defaults[0]
    @State private var params: GRRecipeParams = GRFilmPreset.defaults[0].params
    @State private var activeLUT: CubeLUT?
    @State private var aspect: GRAspectRatio = .threeTwo
    @State private var focal: GRFocalLength = .f28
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
    @State private var sampleCIImage: CIImage? = {
        guard let url = Bundle.main.url(forResource: "sample-street", withExtension: "jpg") else { return nil }
        return CIImage(contentsOf: url)
    }()

    private let crimson = Color(red: 0.839, green: 0.231, blue: 0.184)

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.04, blue: 0.047).ignoresSafeArea()

            VStack(spacing: 10) {
                topBar
                viewfinderArea
                focalAndQuickStrip
                presetRibbon
                shutterDeck
            }
            .padding(.bottom, 10)
        }
        .onAppear { syncCameraState() }
        .onChange(of: params) { _, _ in syncCameraState() }
        .onChange(of: aspect) { _, _ in syncCameraState() }
        .onChange(of: focal) { _, _ in syncCameraState() }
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

    private var topBar: some View {
        HStack {
            HStack(spacing: 6) {
                Text("GR")
                    .font(.system(size: 14, weight: .bold))
                    .tracking(1.6)
                Circle()
                    .fill(crimson)
                    .frame(width: 5, height: 5)
                Text(camera.isRunning ? "LIVE" : (importedCIImage != nil ? "EDIT" : "DEMO"))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(camera.isRunning ? crimson : Color.white.opacity(0.08))
                    .clipShape(Capsule())
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Color(white: 0.09))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.1), lineWidth: 1))

            Spacer()

            HStack(spacing: 6) {
                Button {
                    let all = GRAspectRatio.allCases
                    if let idx = all.firstIndex(of: aspect) {
                        aspect = all[(idx + 1) % all.count]
                    }
                } label: {
                    Text(aspect.rawValue)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 9)
                        .frame(height: 30)
                        .background(Color(white: 0.09))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Button {
                    let all = GRGridMode.allCases
                    if let idx = all.firstIndex(of: grid) {
                        grid = all[(idx + 1) % all.count]
                    }
                } label: {
                    Image(systemName: "grid")
                        .font(.system(size: 13))
                        .frame(width: 30, height: 30)
                        .background(grid == .off ? Color(white: 0.09) : Color.white.opacity(0.16))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Button {
                    showLevel.toggle()
                } label: {
                    Image(systemName: "level")
                        .font(.system(size: 13))
                        .frame(width: 30, height: 30)
                        .background(showLevel ? Color.white.opacity(0.16) : Color(white: 0.09))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Button {
                    camera.captureRAW.toggle()
                } label: {
                    Text("RAW")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .frame(height: 30)
                        .background(camera.captureRAW ? crimson : Color(white: 0.09))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    private var viewfinderArea: some View {
        ZStack {
            MetalPreviewView(
                image: importedCIImage ?? camera.latestCIImage ?? sampleCIImage,
                params: params,
                lut: activeLUT,
                cropZoom: focal.cropZoom,
                targetAspect: aspect.ratio
            )
            .aspectRatio(aspect.ratio, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.12), lineWidth: 1))
            .overlay(gridOverlay)
            .overlay(horizonOverlay)
            .overlay(telemetryOverlay)
            .overlay(Color.white.opacity(shutterFlash ? 0.85 : 0).animation(.easeOut(duration: 0.09), value: shutterFlash))
            .onTapGesture { location in
                camera.focus(at: CGPoint(x: 0.5, y: 0.5))
            }
        }
        .frame(maxHeight: .infinity)
        .padding(.horizontal, 12)
    }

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
            .allowsHitTesting(false)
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
                .allowsHitTesting(false)
        }
    }

    private var telemetryOverlay: some View {
        VStack {
            HStack {
                Text("\(activePreset.code) · \(activePreset.name.uppercased())")
                Spacer()
                if activeLUT != nil {
                    Text("LUT \(Int(params.lutStrength * 100))%")
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(crimson)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
            Spacer()
            HStack {
                Text("f/2.8  1/\(Int(camera.shutterDenominator))  ISO \(Int(camera.isoValue))  EV \(String(format: "%+.1f", params.ev))")
                Spacer()
                Text(snap == .auto ? "AF-S" : "SNAP \(snap.rawValue)")
            }
        }
        .font(.system(size: 10, weight: .semibold, design: .monospaced))
        .foregroundStyle(.white.opacity(0.9))
        .shadow(color: .black.opacity(0.8), radius: 4)
        .padding(9)
        .allowsHitTesting(false)
    }

    private var focalAndQuickStrip: some View {
        HStack {
            HStack(spacing: 2) {
                ForEach(GRFocalLength.allCases) { f in
                    Button {
                        focal = f
                    } label: {
                        Text(f.rawValue)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(focal == f ? Color(white: 0.18) : .clear)
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(3)
            .background(Color(white: 0.08))
            .clipShape(Capsule())

            Spacer()

            HStack(spacing: 6) {
                Button {
                    showPhotoPicker = true
                } label: {
                    Label("匯入", systemImage: "photo")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(white: 0.09))
                        .clipShape(Capsule())
                }
                Button {
                    importedCIImage = nil
                    camera.switchCamera()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera")
                        .font(.system(size: 12))
                        .frame(width: 30, height: 30)
                        .background(Color(white: 0.09))
                        .clipShape(Circle())
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
    }

    private var presetRibbon: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(presets) { preset in
                    let isSelected = preset.id == activePreset.id
                    Button {
                        activePreset = preset
                        params = preset.params
                    } label: {
                        VStack(spacing: 4) {
                            Text(preset.code)
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                                .frame(width: 54, height: 34)
                                .background(isSelected ? Color(white: 0.22) : Color(white: 0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(isSelected ? crimson : Color.white.opacity(0.12), lineWidth: isSelected ? 1.6 : 1)
                                )
                            Text(preset.nameZh)
                                .font(.system(size: 10))
                                .foregroundStyle(isSelected ? .white : .gray)
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
        }
    }

    private var shutterDeck: some View {
        HStack {
            Group {
                if let img = camera.lastCapturedImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo.on.rectangle")
                        .foregroundStyle(.gray)
                }
            }
            .frame(width: 46, height: 46)
            .background(Color(white: 0.1))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.16), lineWidth: 1))

            Spacer()

            Button {
                shutterFlash = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { shutterFlash = false }
                camera.capturePhoto()
            } label: {
                ZStack {
                    Circle()
                        .stroke(crimson, lineWidth: 2)
                        .frame(width: 72, height: 72)
                    Circle()
                        .fill(Color(white: 0.94))
                        .frame(width: 58, height: 58)
                }
            }

            Spacer()

            Button {
                showRecipeSheet = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 20))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Color(white: 0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.16), lineWidth: 1))
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 6)
    }

    private func syncCameraState() {
        camera.activeParams = params
        camera.activeRecipeName = activePreset.name
        camera.activeLUT = activeLUT
        camera.aspectRatio = aspect
        camera.focalLength = focal
        camera.frameStyle = frameStyle
        camera.showDateStamp = showDateStamp
        camera.customNote = customNote
        camera.evBias = Float(params.ev)
        camera.applyExposureSettings()
    }
}
