import SwiftUI

struct RecipeEditorSheet: View {
    @Binding var activePreset: GRFilmPreset
    @Binding var params: GRRecipeParams
    @Binding var presets: [GRFilmPreset]
    @Binding var activeLUT: CubeLUT?
    @Binding var snap: GRSnapDistance
    @Binding var frameStyle: GRFrameStyle
    @Binding var showDateStamp: Bool
    @Binding var customNote: String
    @ObservedObject var camera: CameraManager

    var onImportLUT: () -> Void
    var onApplySnap: (GRSnapDistance) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab = 0
    @State private var newRecipeName = ""
    @State private var newRecipeCode = ""
    @State private var showSaveAlert = false

    private let crimson = Color(red: 0.839, green: 0.231, blue: 0.184)

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("面板", selection: $selectedTab) {
                    Text("調色配方").tag(0)
                    Text("3D LUT").tag(1)
                    Text("手動參數").tag(2)
                    Text("相框設定").tag(3)
                }
                .pickerStyle(.segmented)
                .padding()

                Form {
                    if selectedTab == 0 {
                        recipeSection
                    } else if selectedTab == 1 {
                        lutSection
                    } else if selectedTab == 2 {
                        manualCameraSection
                    } else {
                        frameSection
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .background(Color(red: 0.08, green: 0.08, blue: 0.09))
            .navigationTitle("GR 配方與專業控制")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .alert("儲存自訂配方", isPresented: $showSaveAlert) {
                TextField("配方名稱", text: $newRecipeName)
                TextField("代號（如 TPN）", text: $newRecipeCode)
                Button("取消", role: .cancel) {}
                Button("儲存") {
                    let name = newRecipeName.isEmpty ? "自訂 GR 配方" : newRecipeName
                    let code = String((newRecipeCode.isEmpty ? "CUS" : newRecipeCode).uppercased().prefix(5))
                    let custom = GRFilmPreset(
                        id: "custom_\(Int(Date().timeIntervalSince1970))",
                        code: code, name: name, nameZh: name,
                        desc: "使用者自訂理光 GR 調色配方。",
                        params: params, isCustom: true
                    )
                    presets.append(custom)
                    activePreset = custom
                    newRecipeName = ""
                    newRecipeCode = ""
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var recipeSection: some View {
        Section {
            Text(activePreset.desc)
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack {
                Button("重置") { params = activePreset.params }
                Spacer()
                Button("另存為自訂配方") { showSaveAlert = true }
                    .foregroundStyle(crimson)
            }
        }
        Section("色彩與階調") {
            sliderRow("曝光 EV", value: $params.ev, range: -2...2, format: "%+.2f")
            sliderRow("對比度", value: $params.contrast, range: -1...1)
            sliderRow("亮部", value: $params.highlights, range: -1...1)
            sliderRow("暗部", value: $params.shadows, range: -1...1)
            sliderRow("清晰度", value: $params.clarity, range: -1...1)
            sliderRow("飽和度", value: $params.saturation, range: -1...1)
            sliderRow("鮮豔度", value: $params.vibrance, range: -1...1)
            sliderRow("色溫", value: $params.temperature, range: -1...1)
            sliderRow("色調", value: $params.tint, range: -1...1)
            sliderRow("褪色 Fade", value: $params.fade, range: 0...1)
            sliderRow("底片顆粒", value: $params.grain, range: 0...1)
            sliderRow("鏡頭暗角", value: $params.vignette, range: 0...1)
            sliderRow("高光暈影", value: $params.halation, range: 0...1)
        }
    }

    @ViewBuilder
    private var lutSection: some View {
        Section("匯入自訂 .cube 3D LUT") {
            Button {
                onImportLUT()
            } label: {
                Label("選擇 .cube 檔案", systemImage: "square.and.arrow.down")
            }
            if let lut = activeLUT {
                HStack {
                    Text("\(lut.title) (\(lut.dimension)³)")
                        .font(.footnote.monospaced())
                    Spacer()
                    Button("清除", role: .destructive) {
                        activeLUT = nil
                        camera.activeLUT = nil
                    }
                }
                sliderRow("LUT 強度", value: $params.lutStrength, range: 0...1)
            } else {
                Text("尚未載入 LUT").foregroundStyle(.secondary).font(.footnote)
            }
        }
        Section("內建範例 LUT") {
            Button("GR Positive Film Classic (17³)") {
                loadBundledLUT("GR_Positive_Film")
            }
            Button("GR Night Teal Amber (17³)") {
                loadBundledLUT("GR_Teal_Amber_Night")
            }
        }
    }

    @ViewBuilder
    private var manualCameraSection: some View {
        Section("Snap Focus 泛焦距離") {
            Picker("Snap 距離", selection: $snap) {
                ForEach(GRSnapDistance.allCases) { d in
                    Text(d.rawValue).tag(d)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: snap) { _, newVal in onApplySnap(newVal) }
        }
        Section("硬體級曝光控制") {
            Toggle("手動鎖定快門 / ISO", isOn: $camera.isManualExposure)
                .onChange(of: camera.isManualExposure) { _, _ in camera.applyExposureSettings() }

            if camera.isManualExposure {
                VStack(alignment: .leading) {
                    Text("快門速度：1/\(Int(camera.shutterDenominator))s").font(.caption.monospaced())
                    Slider(value: $camera.shutterDenominator, in: 15...4000, step: 15)
                        .onChange(of: camera.shutterDenominator) { _, _ in camera.applyExposureSettings() }
                }
                VStack(alignment: .leading) {
                    Text("感光度 ISO：\(Int(camera.isoValue))").font(.caption.monospaced())
                    Slider(value: $camera.isoValue, in: 50...3200, step: 50)
                        .onChange(of: camera.isoValue) { _, _ in camera.applyExposureSettings() }
                }
            }

            VStack(alignment: .leading) {
                Text("色溫白平衡：\(Int(camera.wbKelvin))K").font(.caption.monospaced())
                Slider(value: $camera.wbKelvin, in: 2800...8000, step: 100)
                    .onChange(of: camera.wbKelvin) { _, val in camera.applyWhiteBalanceKelvin(val) }
            }

            Toggle("同時儲存 RAW (DNG)", isOn: $camera.captureRAW)
        }
    }

    @ViewBuilder
    private var frameSection: some View {
        Section("GR 相框與 EXIF 浮水印") {
            Picker("相框樣式", selection: $frameStyle) {
                ForEach(GRFrameStyle.allCases) { style in
                    Text(style.rawValue).tag(style)
                }
            }
            Toggle("底片橘色日期浮水印", isOn: $showDateStamp)
            TextField("拍攝地點 / 備註（如 Taipei Street）", text: $customNote)
        }
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(format != nil ? String(format: format!, value.wrappedValue) : "\(Int((value.wrappedValue * 100).rounded()))")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
                .tint(crimson)
        }
    }

    private func loadBundledLUT(_ name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "cube"),
              let lut = try? CubeLUTParser.parse(url: url) else { return }
        activeLUT = lut
        camera.activeLUT = lut
    }
}
