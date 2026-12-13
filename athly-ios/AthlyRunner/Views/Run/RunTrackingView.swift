import SwiftUI
import MapKit

// MARK: - Run in progress

/// The screen a runner glances at mid-stride: elapsed time first, the three numbers that steer
/// the effort, the current block of the workout, and the controls under the thumb.
struct RunTrackingView: View {
    @ObservedObject var viewModel: RunViewModel

    @State private var showMap = false
    @State private var showStopOptions = false
    @State private var showDiscardConfirmation = false
    @State private var toast: RunToast?

    private var tracker: RunTracker { viewModel.tracker }

    var body: some View {
        GeometryReader { proxy in
            content(compact: proxy.size.height < 720)
        }
        .background(AthlyTheme.Color.bg.ignoresSafeArea())
        .navigationTitle("Treino")
        .navigationBarHidden(true)
        .navigationDestination(isPresented: $showMap) {
            RunLiveMapScreen(viewModel: viewModel, onTogglePause: togglePause)
        }
        .confirmationDialog("Finalizar corrida?", isPresented: $showStopOptions, titleVisibility: .visible) {
            Button("Finalizar e salvar") { viewModel.finishRun() }
            Button("Descartar corrida", role: .destructive) { showDiscardConfirmation = true }
            Button("Continuar correndo", role: .cancel) {}
        } message: {
            if workoutUnfinished {
                Text("O treino ainda não terminou. A corrida será salva com o que você fez até agora.")
            }
        }
        .alert("Descartar esta corrida?", isPresented: $showDiscardConfirmation) {
            Button("Descartar", role: .destructive) {
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
                viewModel.discardRun()
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("O tempo, a distância e o trajeto desta corrida serão apagados. Não dá para desfazer.")
        }
        .onChange(of: tracker.activeSegmentIndex) { _ in announceSegment() }
    }

    /// Small phones (SE, mini) get a smaller clock and tighter rhythm so the segment card
    /// stays above the controls without scrolling.
    private func content(compact: Bool) -> some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(spacing: compact ? AthlyTheme.Space.s3 : AthlyTheme.Space.s4) {
                        heroTime(compact: compact)
                        RunLiveMetricTiles(tracker: tracker)
                        if let model = RunSegmentCardModel(tracker: tracker) {
                            RunSegmentCard(model: model) {
                                tracker.skipSegment()
                            }
                        }
                    }
                    .padding(.horizontal, AthlyTheme.Space.s4)
                    .padding(.top, AthlyTheme.Space.s2)
                    .padding(.bottom, AthlyTheme.Space.s5)
                }
                .scrollIndicators(.hidden)
                controls(compact: compact)
            }

            RunToastHost(toast: $toast)
                .padding(.bottom, compact ? 112 : 132)
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: AthlyTheme.Space.s2) {
            Color.clear.frame(width: 44, height: 44)
            VStack(spacing: 1) {
                Text(title)
                    .font(AthlyTheme.Typography.semibold(17))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(AthlyTheme.Typography.body(12))
                        .foregroundStyle(AthlyTheme.Color.text2)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            Button {
                showMap = true
            } label: {
                Image(systemName: "map")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(AthlyTheme.Color.card))
                    .overlay(Circle().stroke(AthlyTheme.Color.borderMid, lineWidth: 1))
            }
            .buttonStyle(RunPressStyle())
            .accessibilityLabel("Ver mapa da corrida")
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.vertical, AthlyTheme.Space.s2)
    }

    private var title: String {
        let workout = viewModel.pendingWorkout?.title ?? tracker.workoutTitle
        return workout.isEmpty ? String(localized: "Corrida livre") : workout
    }

    private var subtitle: String? {
        guard viewModel.pendingWorkout != nil || !tracker.playlist.isEmpty else { return nil }
        if let description = viewModel.pendingWorkout?.description?
            .split(whereSeparator: \.isNewline).first.map(String.init),
           !description.isEmpty, description.count <= 40 {
            return description
        }
        return String(localized: "Treino de hoje")
    }

    // MARK: Hero

    private func heroTime(compact: Bool) -> some View {
        VStack(spacing: compact ? AthlyTheme.Space.s1 : AthlyTheme.Space.s2) {
            Text(tracker.formattedDuration)
                .font(.custom("JetBrainsMono-Bold", size: compact ? 60 : 76))
                .foregroundStyle(viewModel.isPaused ? AthlyTheme.Color.text2 : AthlyTheme.Color.text1)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            if viewModel.isPaused {
                Label("Pausado", systemImage: "pause.fill")
                    .font(AthlyTheme.Typography.mono(12))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .foregroundStyle(AthlyTheme.Color.warn)
                    .padding(.horizontal, AthlyTheme.Space.s3)
                    .frame(minHeight: 28)
                    .background(Capsule().fill(AthlyTheme.Color.warnSoft))
            } else {
                Text("Tempo")
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.text3)
                    .frame(minHeight: 28)
            }
        }
        .padding(.top, compact ? 0 : AthlyTheme.Space.s4)
        .accessibilityElement(children: .combine)
    }

    // MARK: Controls

    private func controls(compact: Bool) -> some View {
        HStack(alignment: .top) {
            RunControlButton(
                systemImage: "stop.fill",
                title: "Parar",
                tint: AthlyTheme.Color.dangerInk,
                action: askStop
            )
            Spacer(minLength: AthlyTheme.Space.s4)
            RunControlButton(
                systemImage: viewModel.isPaused ? "play.fill" : "pause.fill",
                title: viewModel.isPaused ? "Retomar" : "Pausar",
                isPrimary: true,
                action: togglePause
            )
            .accessibilityLabel(viewModel.isPaused ? "Retomar corrida" : "Pausar corrida")
            Spacer(minLength: AthlyTheme.Space.s4)
            RunControlButton(
                systemImage: "flag",
                title: "Volta",
                action: markLap
            )
        }
        .padding(.horizontal, AthlyTheme.Space.s6)
        .padding(.top, compact ? AthlyTheme.Space.s2 : AthlyTheme.Space.s3)
        .padding(.bottom, compact ? AthlyTheme.Space.s2 : AthlyTheme.Space.s4)
        .environment(\.runControlsCompact, compact)
    }

    /// Stopping always offers save or discard; the workout warning only shows while blocks remain.
    private func askStop() {
        showStopOptions = true
    }

    private var workoutUnfinished: Bool {
        !tracker.playlist.isEmpty && tracker.currentSegment != nil
    }

    private func togglePause() {
        if viewModel.isPaused {
            viewModel.resumeRun()
            toast = RunToast(icon: "speaker.wave.2", text: String(localized: "Corrida retomada."))
        } else {
            viewModel.pauseRun()
            toast = RunToast(icon: "speaker.wave.2", text: String(localized: "Corrida pausada."))
        }
    }

    private func markLap() {
        guard let lap = tracker.markLap() else { return }
        let distance = PlanVsRunMetric.km(lap.distanceMeters / 1000)
        let time = PlanVsRunMetric.clock(lap.durationSeconds)
        toast = RunToast(icon: "flag", text: String(localized: "Volta \(lap.index) · \(distance) km · \(time)"))
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func announceSegment() {
        guard let model = RunSegmentCardModel(tracker: tracker) else { return }
        let text = model.isFinished
            ? String(localized: "Treino concluído. Pode parar quando quiser.")
            : [model.name, model.target].compactMap { $0 }.joined(separator: " · ")
        toast = RunToast(icon: "speaker.wave.2", text: text)
    }
}

// MARK: - Live map

/// The route so far, pushed from the tracking screen; the run keeps going underneath.
struct RunLiveMapScreen: View {
    @ObservedObject var viewModel: RunViewModel
    let onTogglePause: () -> Void

    private var tracker: RunTracker { viewModel.tracker }

    var body: some View {
        VStack(spacing: AthlyTheme.Space.s3) {
            RunLiveStrip(tracker: tracker)
            RunMapView(coordinates: tracker.routeCoordinates, isTracking: viewModel.isRunning)
                .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                        .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
                )
                .accessibilityLabel("Mapa com o trajeto percorrido até agora e sua posição atual")
            HStack(spacing: AthlyTheme.Space.s3) {
                segmentPill
                Button(action: onTogglePause) {
                    Image(systemName: viewModel.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(AthlyTheme.Color.text1)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(AthlyTheme.Color.card))
                        .overlay(Circle().stroke(AthlyTheme.Color.borderMid, lineWidth: 1))
                }
                .buttonStyle(RunPressStyle())
                .accessibilityLabel(viewModel.isPaused ? "Retomar corrida" : "Pausar corrida")
            }
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.bottom, AthlyTheme.Space.s4)
        .background(AthlyTheme.Color.bg.ignoresSafeArea())
        .navigationTitle("Mapa")
        .navigationBarTitleDisplayMode(.inline)
        // Native back button ("‹ Treino", from the tracking screen's title) keeps the edge swipe.
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(AthlyTheme.Color.bg, for: .navigationBar)
        .tint(AthlyTheme.Color.primaryInk)
    }

    @ViewBuilder
    private var segmentPill: some View {
        if let model = RunSegmentCardModel(tracker: tracker) {
            HStack(spacing: AthlyTheme.Space.s2) {
                Circle().fill(AthlyTheme.Color.primary).frame(width: 8, height: 8)
                Text(model.pillText)
                    .font(AthlyTheme.Typography.semibold(14))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .background(Capsule().fill(AthlyTheme.Color.primarySoft))
            .overlay(Capsule().stroke(AthlyTheme.Color.primaryB, lineWidth: 1))
        }
    }
}

// MARK: - Pieces

/// Distance, pace and climb as three tiles under the clock.
struct RunLiveMetricTiles: View {
    @ObservedObject var tracker: RunTracker

    var body: some View {
        HStack(spacing: AthlyTheme.Space.s2) {
            tile(value: tracker.formattedDistanceLocalized, label: "km")
            tile(value: tracker.formattedPace, label: "ritmo /km")
            tile(value: "\(Int(tracker.elevationGain.rounded()))", label: "elevação (m)", icon: "mountain.2")
        }
    }

    private func tile(value: String, label: LocalizedStringKey, icon: String? = nil) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.custom("JetBrainsMono-Bold", size: 24))
                .foregroundStyle(AthlyTheme.Color.text1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(spacing: 3) {
                if let icon { Image(systemName: icon).font(.system(size: 10, weight: .semibold)) }
                Text(label)
            }
            .font(AthlyTheme.Typography.body(12))
            .foregroundStyle(AthlyTheme.Color.text2)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AthlyTheme.Space.s3)
        .padding(.horizontal, AthlyTheme.Space.s2)
        .background(AthlyTheme.Color.surface)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                .stroke(AthlyTheme.Color.border, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

/// Time, distance and pace in one divided strip, for the map screen.
struct RunLiveStrip: View {
    @ObservedObject var tracker: RunTracker

    var body: some View {
        HStack(spacing: 0) {
            cell(tracker.formattedDuration, "tempo")
            divider
            cell(tracker.formattedDistanceLocalized, "km")
            divider
            cell(tracker.formattedPace, "ritmo /km")
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(AthlyTheme.Color.card)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                .stroke(AthlyTheme.Color.border, lineWidth: 1)
        )
    }

    private var divider: some View {
        Rectangle().fill(AthlyTheme.Color.border).frame(width: 1).padding(.vertical, AthlyTheme.Space.s2)
    }

    private func cell(_ value: String, _ label: LocalizedStringKey) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.custom("JetBrainsMono-Bold", size: 20))
                .foregroundStyle(AthlyTheme.Color.text1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(AthlyTheme.Typography.body(12))
                .foregroundStyle(AthlyTheme.Color.text2)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AthlyTheme.Space.s3)
        .accessibilityElement(children: .combine)
    }
}

/// What the current block asks for, read off the tracker.
struct RunSegmentCardModel: Equatable {
    enum PaceState { case onTarget, tooFast, tooSlow, free }

    let name: String
    let target: String?
    let remaining: String?
    let remainingLabel: LocalizedStringKey?
    let progress: Double
    let paceState: PaceState
    let next: String?
    let isFinished: Bool

    static func == (a: Self, b: Self) -> Bool {
        a.name == b.name && a.target == b.target && a.remaining == b.remaining && a.progress == b.progress
            && a.paceState == b.paceState && a.next == b.next && a.isFinished == b.isFinished
    }

    var pillText: String {
        guard let remaining else { return name }
        return "\(name) · \(remaining) \(String(localized: "restante"))"
    }

    @MainActor
    init?(tracker: RunTracker) {
        guard !tracker.playlist.isEmpty else { return nil }
        guard let segment = tracker.currentSegment else {
            name = String(localized: "Treino concluído")
            target = String(localized: "Siga no seu ritmo ou finalize")
            remaining = nil
            remainingLabel = nil
            progress = 1
            paceState = .free
            next = nil
            isFinished = true
            return
        }
        name = Self.displayName(segment)
        target = Self.targetText(segment)
        progress = tracker.segmentProgress
        let left = max(0, segment.end.value * (1 - progress))
        switch segment.end.by {
        case .distanceM:
            remaining = left >= 1000 ? "\(PlanVsRunMetric.km(left / 1000)) km" : "\(Int(left.rounded())) m"
        case .durationSec:
            remaining = PlanVsRunMetric.clock(left)
        case .reps:
            remaining = nil
        }
        remainingLabel = remaining == nil ? nil : "restante"
        paceState = Self.paceState(pace: tracker.currentPaceSecondsPerKm, target: segment.target)
        if let upcoming = tracker.nextSegment {
            next = "\(Self.displayName(upcoming)) · \(Self.length(upcoming.end))"
        } else {
            next = String(localized: "Fim do treino")
        }
        isFinished = false
    }

    static func displayName(_ segment: ActiveSegment) -> String {
        // Only intervals are counted ("Tiro 2/4"); recoveries between them stay plain.
        guard segment.kind == .work, let index = segment.setIndex, let total = segment.setTotal,
              !segment.label.contains("\(index)") else { return segment.label }
        return "\(segment.label) \(index)/\(total)"
    }

    static func length(_ end: SegmentEndCondition) -> String {
        switch end.by {
        case .distanceM:
            return end.value >= 1000 ? "\(PlanVsRunMetric.km(end.value / 1000)) km" : "\(Int(end.value)) m"
        case .durationSec:
            return PlanVsRunMetric.clock(end.value)
        case .reps:
            return "\(Int(end.value)) reps"
        }
    }

    static func targetText(_ segment: ActiveSegment) -> String {
        var parts = [length(segment.end)]
        if let range = paceRange(segment.target) {
            let pace = range.0 == range.1
                ? RunSummaryFormatting.pace(range.0)
                : "\(RunSummaryFormatting.pace(range.0))–\(RunSummaryFormatting.pace(range.1))"
            parts.append(String(localized: "alvo \(pace) /km"))
        } else if let effort = segment.target?.effortTargetText {
            parts.append(effort)
        }
        return parts.joined(separator: " · ")
    }

    static func paceRange(_ target: SegmentTarget?) -> (Double, Double)? {
        guard let target else { return nil }
        let lo = target.paceSecPerKmMin ?? target.paceSecPerKmMax
        let hi = target.paceSecPerKmMax ?? target.paceSecPerKmMin
        guard let lo, let hi else { return nil }
        return (Double(min(lo, hi)), Double(max(lo, hi)))
    }

    /// Faster than the range is "too fast"; a 3 s margin keeps the chip from flickering on the edge.
    static func paceState(pace: Double, target: SegmentTarget?) -> PaceState {
        guard let (lo, hi) = paceRange(target) else { return .free }
        guard pace > 0, pace.isFinite, pace < 3600 else { return .onTarget }
        if pace < lo - 3 { return .tooFast }
        if pace > hi + 3 { return .tooSlow }
        return .onTarget
    }
}

/// The current block: its name and target, time or distance left, progress, pace verdict, what's next.
struct RunSegmentCard: View {
    let model: RunSegmentCardModel
    let onSkip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
            HStack(alignment: .top, spacing: AthlyTheme.Space.s3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.name)
                        .font(AthlyTheme.Typography.semibold(20))
                        .foregroundStyle(AthlyTheme.Color.text1)
                        .fixedSize(horizontal: false, vertical: true)
                    if let target = model.target {
                        Text(target)
                            .font(AthlyTheme.Typography.body(14))
                            .foregroundStyle(AthlyTheme.Color.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let remaining = model.remaining, let label = model.remainingLabel {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(remaining)
                            .font(.custom("JetBrainsMono-Bold", size: 28))
                            .foregroundStyle(AthlyTheme.Color.text1)
                            .lineLimit(1)
                            .contentTransition(.numericText())
                        Text(label)
                            .font(AthlyTheme.Typography.body(12))
                            .foregroundStyle(AthlyTheme.Color.text2)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            if !model.isFinished {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule()
                            .fill(AthlyTheme.Color.primary)
                            .frame(width: proxy.size.width * max(0, min(1, model.progress)))
                            .animation(.linear(duration: 0.9), value: model.progress)
                    }
                }
                .frame(height: 6)
                .accessibilityHidden(true)
            }

            HStack(spacing: AthlyTheme.Space.s2) {
                paceChip
                Spacer(minLength: 0)
                if !model.isFinished {
                    Button(action: onSkip) {
                        HStack(spacing: 2) {
                            Text("Pular")
                            Image(systemName: "chevron.right.2").font(.system(size: 10, weight: .semibold))
                        }
                        .font(AthlyTheme.Typography.medium(13))
                        .foregroundStyle(AthlyTheme.Color.text3)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Pular bloco")
                }
            }
            .padding(.vertical, -AthlyTheme.Space.s2)

            if let next = model.next {
                (Text("A seguir: ").foregroundColor(AthlyTheme.Color.text2)
                    + Text(next).foregroundColor(AthlyTheme.Color.text1))
                    .font(AthlyTheme.Typography.body(14))
            }
        }
        .padding(AthlyTheme.Space.s4)
        .background(AthlyTheme.Color.primarySoft)
        .background(AthlyTheme.Color.card)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                .stroke(AthlyTheme.Color.primaryB, lineWidth: 1)
        )
        .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dMed), value: model.name)
    }

    private var paceChip: some View {
        let (icon, text, color): (String, LocalizedStringKey, Color) = {
            switch model.paceState {
            case .onTarget: return ("checkmark", "No ritmo", AthlyTheme.Color.success)
            case .tooFast: return ("arrow.down", "Acima do alvo — segure", AthlyTheme.Color.warn)
            case .tooSlow: return ("arrow.up", "Abaixo do alvo — acelere", AthlyTheme.Color.warn)
            case .free: return ("circle", "Ritmo livre", AthlyTheme.Color.text2)
            }
        }()
        return Label(text, systemImage: icon)
            .font(AthlyTheme.Typography.semibold(12))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(model.paceState == .free ? Color.white.opacity(0.06) : color.opacity(0.14)))
    }
}

/// A round control with its caption beneath: Parar, Pausar/Retomar, Volta.
private struct RunControlsCompactKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var runControlsCompact: Bool {
        get { self[RunControlsCompactKey.self] }
        set { self[RunControlsCompactKey.self] = newValue }
    }
}

struct RunControlButton: View {
    @Environment(\.runControlsCompact) private var compact
    let systemImage: String
    let title: LocalizedStringKey
    var tint: Color = AthlyTheme.Color.text1
    var isPrimary = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    if isPrimary {
                        Circle().fill(AthlyTheme.Gradient.grad)
                        Circle().fill(AthlyTheme.Color.gradVeil)
                    } else {
                        Circle().fill(AthlyTheme.Color.card)
                        Circle().stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
                    }
                    Image(systemName: systemImage)
                        .font(.system(size: isPrimary ? 32 : 24, weight: .semibold))
                        .foregroundStyle(isPrimary ? AthlyTheme.Color.onGrad : tint)
                }
                .frame(width: diameter, height: diameter)
                Text(title)
                    .font(AthlyTheme.Typography.medium(12))
                    .foregroundStyle(AthlyTheme.Color.text2)
            }
        }
        .buttonStyle(RunPressStyle())
    }

    private var diameter: CGFloat {
        switch (isPrimary, compact) {
        case (true, false): return 88
        case (true, true): return 76
        case (false, false): return 72
        case (false, true): return 62
        }
    }
}

/// Pressed controls shrink slightly, as the design system's buttons do.
struct RunPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dFast), value: configuration.isPressed)
    }
}

// MARK: - Toast

struct RunToast: Equatable, Identifiable {
    let id = UUID()
    let icon: String
    let text: String
}

/// A short confirmation above the controls; replaces itself and fades after 2.6 s.
struct RunToastHost: View {
    @Binding var toast: RunToast?

    var body: some View {
        ZStack {
            if let toast {
                HStack(spacing: AthlyTheme.Space.s3) {
                    Image(systemName: toast.icon)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(AthlyTheme.Color.primaryInk)
                    Text(toast.text)
                        .font(AthlyTheme.Typography.semibold(14))
                        .foregroundStyle(AthlyTheme.Color.text1)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, AthlyTheme.Space.s4)
                .padding(.vertical, AthlyTheme.Space.s3)
                .background(AthlyTheme.Color.card2)
                .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                        .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
                )
                .padding(.horizontal, AthlyTheme.Space.s4)
                .transition(.opacity.combined(with: .offset(y: 12)))
                .id(toast.id)
                .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dMed), value: toast)
        .task(id: toast?.id) {
            guard let current = toast else { return }
            UIAccessibility.post(notification: .announcement, argument: current.text)
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if toast?.id == current.id { toast = nil }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - RunTracker convenience computed properties

extension RunTracker {
    var formattedDuration: String {
        let hours = Int(elapsedTime) / 3600
        let minutes = (Int(elapsedTime) % 3600) / 60
        let seconds = Int(elapsedTime) % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var formattedDistance: String {
        String(format: "%.2f", distanceMeters / 1000.0)
    }

    /// Locale-aware ("4,67" in pt-BR), for the run screens.
    var formattedDistanceLocalized: String {
        (distanceMeters / 1000.0).formatted(.number.precision(.fractionLength(2)))
    }

    var formattedPace: String {
        guard currentPaceSecondsPerKm > 0, currentPaceSecondsPerKm.isFinite,
              currentPaceSecondsPerKm < 3600 else {
            return "--:--"
        }
        let total = Int(currentPaceSecondsPerKm.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
