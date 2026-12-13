import SwiftUI
import PhotosUI
import AVFoundation

/// The run's photo with its watermark: a 4:5 frame (live camera, then the shot or a gallery
/// photo), three watermark styles, and save. The saved image is composed at full resolution by
/// `WatermarkRenderer` from the same overlay, cropped to the same frame, so it matches what was
/// on screen and never includes the controls.
struct CameraWatermarkView: View {
    let data: WatermarkData

    @StateObject private var camera = CameraCaptureService()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedStyle: WatermarkStyle = .full
    /// Captured or imported photo. `nil` while the live camera is showing.
    @State private var baseImage: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var isCapturing = false
    @State private var saveState: SaveState = .idle
    @State private var shareImage: ShareImage?
    @State private var shutterFlash = false

    private enum SaveState { case idle, saving, saved, error }

    private var cameraDenied: Bool {
        camera.authorizationStatus == .denied || camera.authorizationStatus == .restricted
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(spacing: AthlyTheme.Space.s4) {
                    stage
                    styleSelector
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("Escolher da galeria", systemImage: "photo")
                            .font(AthlyTheme.Typography.semibold(14))
                            .foregroundStyle(AthlyTheme.Color.primaryInk)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .padding(.top, -AthlyTheme.Space.s2)
                }
                .padding(.horizontal, AthlyTheme.Space.s4)
                .padding(.top, AthlyTheme.Space.s2)
            }
            .scrollIndicators(.hidden)
            footer
        }
        .background(AthlyTheme.Color.bg.ignoresSafeArea())
        .task { await setupCamera() }
        .onDisappear { camera.stop() }
        .onChange(of: scenePhase) { phase in
            if phase == .active, baseImage == nil, camera.authorizationStatus == .authorized {
                camera.start()
            } else if phase == .background {
                camera.stop()
            }
        }
        .onChange(of: pickerItem) { item in importPicked(item) }
        .sheet(item: $shareImage) { wrapper in
            ActivityShareSheet(items: [wrapper.image])
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: AthlyTheme.Space.s2) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AthlyTheme.Color.primaryInk)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Fechar e voltar ao resumo")

            Text("Foto com marca d'água")
                .font(AthlyTheme.Typography.semibold(17))
                .foregroundStyle(AthlyTheme.Color.text1)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)

            Button(action: share) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(baseImage == nil ? AthlyTheme.Color.text3 : AthlyTheme.Color.primaryInk)
                    .frame(width: 44, height: 44)
            }
            .disabled(baseImage == nil)
            .accessibilityLabel("Compartilhar foto")
        }
        .padding(.horizontal, AthlyTheme.Space.s2)
        .padding(.vertical, AthlyTheme.Space.s1)
    }

    // MARK: Stage

    private var stage: some View {
        Color.black
            .aspectRatio(4.0 / 5.0, contentMode: .fit)
            .overlay {
                if let base = baseImage {
                    Image(uiImage: base)
                        .resizable()
                        .scaledToFill()
                } else if cameraDenied {
                    deniedContent
                } else {
                    CameraPreviewView(session: camera.session)
                }
            }
            .overlay {
                if baseImage != nil || !cameraDenied {
                    WatermarkOverlayView(style: selectedStyle, data: data)
                        .allowsHitTesting(false)
                        .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dFast), value: selectedStyle)
                }
            }
            .overlay(alignment: .topTrailing) {
                if baseImage == nil && !cameraDenied {
                    Button { camera.flipCamera() } label: {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.black.opacity(0.4)))
                    }
                    .padding(AthlyTheme.Space.s3)
                    .accessibilityLabel("Trocar câmera")
                }
            }
            .overlay {
                Color.white
                    .opacity(shutterFlash ? 0.9 : 0)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Prévia da foto com a marca d'água")
    }

    private var deniedContent: some View {
        VStack(spacing: AthlyTheme.Space.s3) {
            Image(systemName: "camera")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(AthlyTheme.Color.text2)
            Text("Câmera sem permissão")
                .font(AthlyTheme.Typography.heading(18))
                .foregroundStyle(AthlyTheme.Color.text1)
            Text("Libere o acesso nos Ajustes ou escolha uma foto da galeria.")
                .font(AthlyTheme.Typography.body(14))
                .foregroundStyle(AthlyTheme.Color.text2)
                .multilineTextAlignment(.center)
            Button("Abrir Ajustes") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(AthlyTheme.Typography.semibold(15))
            .foregroundStyle(AthlyTheme.Color.primaryInk)
            .frame(minHeight: 44)
        }
        .padding(AthlyTheme.Space.s6)
    }

    // MARK: Style selector

    private var styleSelector: some View {
        HStack(spacing: 4) {
            ForEach(WatermarkStyle.allCases) { style in
                let selected = selectedStyle == style
                Button {
                    selectedStyle = style
                } label: {
                    Text(style.displayName)
                        .font(AthlyTheme.Typography.semibold(14))
                        .foregroundStyle(selected ? AthlyTheme.Color.text1 : AthlyTheme.Color.text2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(
                            RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm + 2, style: .continuous)
                                .fill(selected ? AthlyTheme.Color.card2 : .clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(4)
        .background(AthlyTheme.Color.surface)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                .stroke(AthlyTheme.Color.border, lineWidth: 1)
        )
        .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dFast), value: selectedStyle)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Estilo da marca d'água")
    }

    // MARK: Footer

    @ViewBuilder
    private var footer: some View {
        Group {
            if baseImage == nil {
                Button(action: capture) {
                    HStack {
                        if isCapturing { ProgressView().tint(.white) } else { Image(systemName: "camera") }
                        Text("Tirar foto")
                    }
                }
                .buttonStyle(AthlyGradientButtonStyle())
                .disabled(isCapturing || cameraDenied || camera.authorizationStatus != .authorized)
            } else {
                HStack(spacing: AthlyTheme.Space.s3) {
                    Button(action: retake) {
                        Label("Refazer", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(AthlySecondaryButtonStyle())
                    .disabled(saveState == .saving)

                    Button(action: save) {
                        HStack {
                            switch saveState {
                            case .saving: ProgressView().tint(.white)
                            case .saved: Image(systemName: "checkmark")
                            default: Image(systemName: "arrow.down.to.line")
                            }
                            Text(saveLabel)
                        }
                    }
                    .buttonStyle(AthlyGradientButtonStyle())
                    .disabled(saveState == .saving || saveState == .saved)
                }
            }
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.top, AthlyTheme.Space.s3)
        .padding(.bottom, AthlyTheme.Space.s4)
        .overlay(alignment: .top) {
            if saveState == .error {
                Label("Não consegui salvar na galeria", systemImage: "exclamationmark.triangle")
                    .font(AthlyTheme.Typography.semibold(13))
                    .foregroundStyle(AthlyTheme.Color.warn)
                    .offset(y: -18)
            }
        }
    }

    private var saveLabel: LocalizedStringKey {
        switch saveState {
        case .saving: return "Salvando…"
        case .saved: return "Salva na galeria"
        default: return "Salvar"
        }
    }

    // MARK: Actions

    private func setupCamera() async {
        await camera.requestAccessIfNeeded()
        if camera.authorizationStatus == .authorized, baseImage == nil {
            camera.start()
        }
    }

    private func capture() {
        guard !isCapturing else { return }
        isCapturing = true
        fireShutter()
        Task {
            defer { isCapturing = false }
            if let image = try? await camera.capturePhoto() {
                camera.stop()
                baseImage = image
                saveState = .idle
            }
        }
    }

    private func fireShutter() {
        shutterFlash = true
        withAnimation(.easeIn(duration: 0.38)) { shutterFlash = false }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func importPicked(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let imageData = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: imageData) {
                camera.stop()
                baseImage = image
                saveState = .idle
            }
            pickerItem = nil
        }
    }

    private func retake() {
        baseImage = nil
        saveState = .idle
        if camera.authorizationStatus == .authorized {
            camera.start()
        }
    }

    private func save() {
        guard let base = baseImage, saveState != .saving else { return }
        saveState = .saving
        Task {
            let composed = WatermarkRenderer.compose(photo: base, style: selectedStyle, data: data)
            do {
                try await WatermarkRenderer.saveToPhotos(composed)
                saveState = .saved
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                try? await Task.sleep(nanoseconds: 900_000_000)
                dismiss()
            } catch {
                saveState = .error
            }
        }
    }

    private func share() {
        guard let base = baseImage else { return }
        let composed = WatermarkRenderer.compose(photo: base, style: selectedStyle, data: data)
        shareImage = ShareImage(image: composed)
    }
}

// MARK: - Helpers

private struct ShareImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// Native share sheet (UIActivityViewController) for the composed image.
struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
