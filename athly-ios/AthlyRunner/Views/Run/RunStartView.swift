import SwiftUI
import MapKit
import UIKit

struct RunStartView: View {
    @Environment(\.isAppTabActive) private var isTabActive
    @ObservedObject var locationManager: LocationManager
    @StateObject private var viewModel: RunViewModel
    @Binding var isRunInProgress: Bool
    @Binding var pendingWorkout: WorkoutModel?

    init(locationManager: LocationManager, isRunInProgress: Binding<Bool> = .constant(false), pendingWorkout: Binding<WorkoutModel?> = .constant(nil)) {
        self.locationManager = locationManager
        _viewModel = StateObject(wrappedValue: RunViewModel(locationManager: locationManager))
        _isRunInProgress = isRunInProgress
        _pendingWorkout = pendingWorkout
    }

    @State private var showWorkoutUnavailable = false
    @State private var showLiveActivityAlert = false
    @State private var showTargetAlertSheet = false
    /// Where the start button sits on screen: the countdown grows out of it.
    @State private var startButtonCenter: CGPoint?
    @State private var showCountdown = false

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isActive {
                    RunTrackingView(viewModel: viewModel)
                } else if viewModel.showSummary {
                    RunSummaryView(viewModel: viewModel)
                } else {
                    preRunView
                }
            }
            .navigationTitle(viewModel.isActive ? "" : String(localized: "Correr"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .overlay {
            if showCountdown {
                RunCountdownView(
                    origin: startButtonCenter,
                    title: viewModel.pendingWorkout?.title ?? String(localized: "Corrida livre"),
                    onFinished: beginRunAfterCountdown,
                    onCancel: { showCountdown = false }
                )
                .transition(.opacity)
            }
        }
        .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dMed), value: showCountdown)
        .onChange(of: showCountdown) { counting in
            isRunInProgress = counting || viewModel.isActive || viewModel.showSummary
        }
        .alert("Live Activities desativadas", isPresented: $showLiveActivityAlert) {
            Button("Abrir Ajustes") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Para acompanhar sua corrida na tela de bloqueio, ative Live Activities em Ajustes > Athly > Live Activities.")
        }
        .sheet(isPresented: $showTargetAlertSheet) {
            TargetAlertSetupSheet(alert: $viewModel.targetAlert)
        }
        .onChange(of: viewModel.tracker.liveActivityDisabled) { disabled in
            if disabled {
                showLiveActivityAlert = true
                viewModel.tracker.liveActivityDisabled = false
            }
        }
        .alert("Treino guiado indisponível", isPresented: $showWorkoutUnavailable) {
            Button("Voltar", role: .cancel) {}
            Button("Iniciar corrida livre") { viewModel.startFreeRun() }
        } message: {
            Text("Não foi possível carregar os blocos deste treino. Você pode voltar ou iniciar uma corrida livre, sem vínculo automático com este treino.")
        }
        .onAppear { consumePendingWorkout() }
        .onChange(of: pendingWorkout?.id) { _ in consumePendingWorkout() }
        .onChange(of: isTabActive) { active in
            if active { consumePendingWorkout() }
            if active && !viewModel.isActive && !viewModel.showSummary && locationManager.hasPermission {
                locationManager.startTracking()
            } else if !active && !viewModel.isActive {
                locationManager.stopTracking()
            }
        }
        .onChange(of: viewModel.isActive) { active in
            isRunInProgress = active || viewModel.showSummary || showCountdown
        }
        .onChange(of: viewModel.showSummary) { summary in
            isRunInProgress = viewModel.isActive || summary
            if !summary { consumePendingWorkout() }
        }
    }

    /// Start pressed: count down only when the run can really begin; otherwise let `startRun`
    /// do what it does today (ask for location, report an unavailable workout).
    private func requestStart() {
        switch viewModel.startPreflight() {
        case .started:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            showCountdown = true
        case .workoutUnavailable:
            showWorkoutUnavailable = true
        default:
            showWorkoutUnavailable = viewModel.startRun() == .workoutUnavailable
        }
    }

    private func beginRunAfterCountdown() {
        let outcome = viewModel.startRun()
        showCountdown = false
        showWorkoutUnavailable = outcome == .workoutUnavailable
    }

    private func consumePendingWorkout() {
        guard let workout = pendingWorkout, viewModel.prepareWorkout(workout) else { return }
        pendingWorkout = nil
        showWorkoutUnavailable = false
    }

    // MARK: - Pre-run view with location map snapshot

    private var preRunView: some View {
        ZStack {
            // Static map showing user's current location
            if let location = locationManager.currentLocation {
                LocationSnapshotMap(coordinate: location.coordinate)
                    .ignoresSafeArea()
            } else {
                AthlyTheme.Color.bg
                    .ignoresSafeArea()
            }

            // Dark overlay for readability
            LinearGradient(
                colors: [
                    Color.black.opacity(0.3),
                    Color.black.opacity(0.6),
                    Color.black.opacity(0.85)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: AthlyTheme.Space.s6) {
                Spacer()

                if !locationManager.hasPermission {
                    permissionView
                } else {
                    readyView
                }

                Spacer()
            }
            .padding(.bottom, AthlyTheme.Layout.tabBarContentBottomClearance)
        }
        .onAppear {
            // Request location early so map can show user position
            if isTabActive && locationManager.hasPermission {
                locationManager.startTracking()
            }
        }
        .onDisappear {
            // Stop tracking when leaving pre-run (tracking restarts in RunTracker.start())
            if !viewModel.isActive {
                locationManager.stopTracking()
            }
        }
    }

    private var locationIsDenied: Bool {
        locationManager.authorizationStatus == .denied || locationManager.authorizationStatus == .restricted
    }

    private var permissionView: some View {
        VStack(spacing: 20) {
            Image(systemName: "location.slash.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(AthlyTheme.Color.warn)

            Text("Permissao de localizacao necessaria")
                .font(AthlyTheme.Typography.semibold(20))
                .foregroundStyle(AthlyTheme.Color.text1)
                .multilineTextAlignment(.center)

            Text(locationIsDenied
                ? String(localized: "Acesso a localizacao foi negado. Habilite em Ajustes > Privacidade > Localizacao > Athly.")
                : String(localized: "Para rastrear sua corrida, precisamos acessar sua localizacao."))
                .font(AthlyTheme.Typography.body(15))
                .foregroundStyle(AthlyTheme.Color.text2)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            if locationIsDenied {
                Button("Abrir Ajustes") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(AthlyPrimaryButtonStyle())
                .padding(.horizontal, 40)
            } else {
                Button("Permitir localizacao") {
                    locationManager.requestAlwaysPermission()
                }
                .buttonStyle(AthlyPrimaryButtonStyle())
                .padding(.horizontal, 40)
            }
        }
    }

    private var readyView: some View {
        let gpsReady = locationManager.currentLocation != nil
        return VStack(spacing: AthlyTheme.Space.s7) {
            VStack(spacing: AthlyTheme.Space.s2) {
                Text("Pronto para correr?")
                    .font(AthlyTheme.Typography.heading(28))
                    .tracking(-0.5)
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .accessibilityAddTraits(.isHeader)
                Text(viewModel.pendingWorkout?.title ?? String(localized: "Corrida livre"))
                    .font(AthlyTheme.Typography.medium(16))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                gpsStatus(ready: gpsReady)
                    .padding(.top, AthlyTheme.Space.s2)
            }
            .padding(.horizontal, AthlyTheme.Space.s6)

            VStack(spacing: AthlyTheme.Space.s5) {
                Button {
                    requestStart()
                } label: {
                    ZStack {
                        if gpsReady {
                            Circle().fill(AthlyTheme.Gradient.grad)
                            Circle().fill(AthlyTheme.Color.gradVeil)
                        } else {
                            Circle().fill(AthlyTheme.Color.card2)
                        }
                        Text("Iniciar")
                            .font(AthlyTheme.Typography.heading(22))
                            .foregroundStyle(gpsReady ? AthlyTheme.Color.onGrad : AthlyTheme.Color.text3)
                    }
                    .frame(width: 136, height: 136)
                    .overlay(Circle().stroke(AthlyTheme.Color.borderMid, lineWidth: 1).padding(-9))
                }
                .buttonStyle(RunPressStyle())
                // The countdown grows out of this button, so its look must not change on tap.
                .disabled(!gpsReady || showCountdown)
                .background(
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { startButtonCenter = proxy.frame(in: .global).center }
                            .onChange(of: proxy.frame(in: .global)) { startButtonCenter = $0.center }
                    }
                )
                .accessibilityLabel("Iniciar corrida")
                .accessibilityHint(gpsReady ? Text("Começa uma contagem de 3 segundos") : Text("Aguardando o sinal de GPS"))

                targetAlertButton
            }
        }
    }

    private func gpsStatus(ready: Bool) -> some View {
        HStack(spacing: 6) {
            if ready {
                Circle().fill(AthlyTheme.Color.success).frame(width: 8, height: 8)
                Text("GPS ativo")
            } else {
                ProgressView().controlSize(.mini).tint(AthlyTheme.Color.warn)
                Text("Buscando GPS…")
            }
        }
        .font(AthlyTheme.Typography.semibold(13))
        .foregroundStyle(ready ? AthlyTheme.Color.success : AthlyTheme.Color.warn)
        .padding(.horizontal, AthlyTheme.Space.s3)
        .frame(minHeight: 28)
        .background(Capsule().fill((ready ? AthlyTheme.Color.success : AthlyTheme.Color.warn).opacity(0.12)))
        .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dMed), value: ready)
    }

    private var targetAlertButton: some View {
        Button {
            showTargetAlertSheet = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: viewModel.targetAlert == nil ? "bell.badge" : "bell.fill")
                    .font(.system(size: 16, weight: .semibold))
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.targetAlert == nil ? String(localized: "Adicionar aviso") : String(localized: "Aviso configurado"))
                        .font(AthlyTheme.Typography.semibold(14))
                    if let alert = viewModel.targetAlert {
                        Text("Em \(alert.displayValue)")
                            .font(AthlyTheme.Typography.body(12))
                            .foregroundStyle(AthlyTheme.Color.text2)
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AthlyTheme.Color.text3)
            }
            .foregroundStyle(AthlyTheme.Color.text1)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .background(AthlyTheme.Color.card.opacity(0.85))
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                    .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
            )
        }
        .buttonStyle(RunPressStyle())
    }
}

private struct TargetAlertSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var alert: RunTargetAlert?

    @State private var selectedKind: RunTargetAlert.Kind
    @State private var valueText: String

    init(alert: Binding<RunTargetAlert?>) {
        _alert = alert
        let current = alert.wrappedValue
        _selectedKind = State(initialValue: current?.kind ?? .distance)
        _valueText = State(initialValue: current.map { RunTargetAlertInputFormatter.string(from: $0.value) } ?? "")
    }

    private var parsedValue: Double? {
        RunTargetAlertInputFormatter.double(from: valueText)
    }

    private var draftAlert: RunTargetAlert? {
        guard let parsedValue else { return nil }
        return RunTargetAlert(kind: selectedKind, value: parsedValue)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 22) {
                Picker("Tipo", selection: $selectedKind) {
                    Label("Distância", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                        .tag(RunTargetAlert.Kind.distance)
                    Label("Tempo", systemImage: "timer")
                        .tag(RunTargetAlert.Kind.time)
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 8) {
                    Text(selectedKind == .distance ? String(localized: "Distância") : String(localized: "Tempo"))
                        .font(AthlyTheme.Typography.semibold(15))
                        .foregroundStyle(AthlyTheme.Color.text1)

                    HStack(spacing: 10) {
                        TextField(selectedKind == .distance ? "2,5" : "20", text: $valueText)
                            .keyboardType(.decimalPad)
                            .font(.custom("SpaceGrotesk-Bold", size: 30).monospacedDigit())
                            .foregroundStyle(AthlyTheme.Color.text1)

                        Text(selectedKind == .distance ? "km" : "min")
                            .font(AthlyTheme.Typography.semibold(16))
                            .foregroundStyle(AthlyTheme.Color.text2)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(AthlyTheme.Color.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    Text("A voz vai avisar uma única vez quando esse ponto for alcançado.")
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text2)
                }

                if let alert {
                    Button(role: .destructive) {
                        self.alert = nil
                        dismiss()
                    } label: {
                        Label("Remover aviso em \(alert.displayValue)", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(AthlySecondaryButtonStyle())
                }

                Spacer()
            }
            .padding(20)
            .background(AthlyTheme.Color.bg.ignoresSafeArea())
            .navigationTitle("Aviso de retorno")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        alert = draftAlert
                        dismiss()
                    }
                    .disabled(draftAlert == nil)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

private enum RunTargetAlertInputFormatter {
    static func double(from string: String) -> Double? {
        let normalized = string
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value > 0 else { return nil }
        return value
    }

    static func string(from value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = .current
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}

// MARK: - Static map centered on user location

private struct LocationSnapshotMap: UIViewRepresentable {
    let coordinate: CLLocationCoordinate2D

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.isScrollEnabled = false
        mapView.isZoomEnabled = false
        mapView.isRotateEnabled = false
        mapView.isPitchEnabled = false
        mapView.showsUserLocation = true
        mapView.pointOfInterestFilter = .excludingAll
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 400,
            longitudinalMeters: 400
        )
        mapView.setRegion(region, animated: false)
    }
}

// MARK: - Countdown

/// 3 · 2 · 1 · Vai! The dark field grows out of the start button (a circular reveal), each
/// number lands with a haptic while a ring drains the second, then the field fades away onto the
/// running screen. Reduce Motion keeps the count and drops the reveal and the scaling.
struct RunCountdownView: View {
    let origin: CGPoint?
    let title: String
    let onFinished: () -> Void
    let onCancel: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var count = 3
    @State private var showsGo = false
    @State private var revealed = false
    @State private var ringProgress: CGFloat = 1

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let center = origin.map { CGPoint(x: $0.x - proxy.frame(in: .global).minX, y: $0.y - proxy.frame(in: .global).minY) }
                ?? CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = hypot(max(center.x, size.width - center.x), max(center.y, size.height - center.y))

            ZStack {
                AthlyTheme.Color.bg

                VStack(spacing: AthlyTheme.Space.s6) {
                    Spacer()
                    Text(title)
                        .font(AthlyTheme.Typography.semibold(17))
                        .foregroundStyle(AthlyTheme.Color.text2)
                        .lineLimit(1)
                        .padding(.horizontal, AthlyTheme.Space.s6)
                    dial
                    Spacer()
                    Button("Cancelar", action: onCancel)
                        .buttonStyle(AthlyGhostButtonStyle())
                        .padding(.horizontal, AthlyTheme.Space.s7)
                        .opacity(showsGo ? 0 : 1)
                        .padding(.bottom, AthlyTheme.Space.s6)
                }
                .opacity(revealed ? 1 : 0)
            }
            .mask {
                if reduceMotion {
                    Rectangle()
                } else {
                    Circle()
                        .frame(width: revealed ? radius * 2 : 130, height: revealed ? radius * 2 : 130)
                        .position(center)
                }
            }
        }
        .ignoresSafeArea()
        .task { await run() }
    }

    private var dial: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 6)
            Circle()
                .trim(from: 0, to: ringProgress)
                .stroke(AthlyTheme.Color.primary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(showsGo ? 0 : 1)

            ZStack {
                if showsGo {
                    Text("Vai!")
                        .font(AthlyTheme.Typography.heading(64))
                        .foregroundStyle(AthlyTheme.Color.text1)
                        .transition(numberTransition)
                } else {
                    Text("\(count)")
                        .font(.custom("JetBrainsMono-Bold", size: 132))
                        .foregroundStyle(AthlyTheme.Color.text1)
                        .id(count)
                        .transition(numberTransition)
                }
            }
        }
        .frame(width: 232, height: 232)
        .accessibilityElement()
        .accessibilityLabel(showsGo ? Text("Vai!") : Text("\(count)"))
    }

    private var numberTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .scale(scale: 1.35).combined(with: .opacity),
                removal: .scale(scale: 0.7).combined(with: .opacity)
            )
    }

    @MainActor
    private func run() async {
        let tick = UIImpactFeedbackGenerator(style: .rigid)
        tick.prepare()
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.5)) {
            revealed = true
        }
        try? await Task.sleep(nanoseconds: 350_000_000)

        for value in stride(from: 3, through: 1, by: -1) {
            guard !Task.isCancelled else { return }
            withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.35)) { count = value }
            ringProgress = 1
            withAnimation(.linear(duration: 1)) { ringProgress = 0 }
            tick.impactOccurred()
            UIAccessibility.post(notification: .announcement, argument: "\(value)")
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        guard !Task.isCancelled else { return }
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3)) { showsGo = true }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        UIAccessibility.post(notification: .announcement, argument: String(localized: "Vai!"))
        try? await Task.sleep(nanoseconds: 450_000_000)
        guard !Task.isCancelled else { return }
        onFinished()
    }
}

private extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}
