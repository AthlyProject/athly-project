import SwiftUI
import MapKit

struct RunSessionDetailView: View {
    let session: RunSession
    let prescribedWorkout: WorkoutModel?

    init(session: RunSession, prescribedWorkout: WorkoutModel? = nil) {
        self.session = session
        self.prescribedWorkout = prescribedWorkout
    }

    @EnvironmentObject private var runStore: RunStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var isRetryingHealthKit = false
    @State private var syncMessage: String?
    @State private var healthKitWriteDenied = false

    private let healthKitService = HealthKitService()

    var body: some View {
        ZStack {
            AthlyTheme.Color.bg
                .ignoresSafeArea()

            ScrollView {
                RunDetailContent(
                    workoutTitle: prescribedWorkout?.title,
                    startDate: session.startDate,
                    sourceLabel: "Athly",
                    prescribedWorkout: prescribedWorkout,
                    executed: ExecutedRunValues(session),
                    metrics: metrics,
                    coordinates: session.routePoints.map { $0.coordinate },
                    isLoadingRoute: false,
                    segments: session.segmentRecords ?? [],
                    segmentationOrigin: session.workoutSegmentation?.origin ?? (session.segmentRecords?.isEmpty == false ? .athlyTracker : nil),
                    segmentationConfidence: session.workoutSegmentation?.confidence ?? (session.segmentRecords?.isEmpty == false ? .exact : nil),
                    segmentationNotice: session.workoutSegmentation?.fallbackReason,
                    splits: session.splits.map { RunSplitRow(split: $0) }
                ) {
                    healthSyncSection
                }
            }
            .athlyTabBarContentClearance()
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(session.startDate.formatted(.dateTime.day().month(.abbreviated)))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if canRetryHealthKitSync,
               healthKitService.writeAuthorizationSnapshot().workout == .sharingDenied {
                healthKitWriteDenied = true
            }
        }
        .onChange(of: scenePhase) { phase in
            guard phase == .active, healthKitWriteDenied else { return }
            if healthKitService.writeAuthorizationSnapshot().canWriteWorkout {
                healthKitWriteDenied = false
                syncMessage = String(localized: "Permissão atualizada. Toque em Tentar Apple Health.")
            }
        }
    }

    private var metrics: [RunDetailMetric] {
        var metrics: [RunDetailMetric] = []
        if session.elevationGainMeters > 0 {
            metrics.append(RunDetailMetric(id: "elevation", icon: "mountain.2", value: "\(Int(session.elevationGainMeters.rounded())) m", label: String(localized: "Elevação")))
        }
        if session.caloriesBurned > 0 {
            metrics.append(RunDetailMetric(id: "energy", icon: "flame", value: "\(Int(session.caloriesBurned.rounded())) kcal", label: String(localized: "Calorias")))
        }
        if let samples = session.importedHeartRateSamples, !samples.isEmpty {
            let average = samples.map(\.beatsPerMinute).reduce(0, +) / Double(samples.count)
            let maximum = samples.map(\.beatsPerMinute).max() ?? 0
            metrics.append(RunDetailMetric(id: "hr", icon: "heart", value: "\(Int(average.rounded())) bpm", label: String(localized: "FC méd.")))
            metrics.append(RunDetailMetric(id: "hrmax", icon: "heart.fill", value: "\(Int(maximum.rounded())) bpm", label: String(localized: "FC máx.")))
        }
        if let laps = session.importedLaps, !laps.isEmpty {
            metrics.append(RunDetailMetric(id: "laps", icon: "flag.checkered", value: "\(laps.count)", label: String(localized: "Voltas")))
        }
        return metrics
    }

    /// Where this run lives, and the way to fix it when Apple Health did not get it.
    private var healthSyncSection: some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
            syncStatusBanner

            if canRetryHealthKitSync {
                if healthKitWriteDenied {
                    Button("Abrir Ajustes") {
                        openAppSettings()
                    }
                    .buttonStyle(AthlySecondaryButtonStyle())
                }

                Button {
                    Task { await retryHealthKitSync() }
                } label: {
                    HStack {
                        if isRetryingHealthKit {
                            ProgressView()
                                .tint(AthlyTheme.Color.primaryInk)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text(isRetryingHealthKit ? String(localized: "Sincronizando...") : String(localized: "Tentar Apple Health"))
                    }
                }
                .buttonStyle(AthlySecondaryButtonStyle())
                .disabled(isRetryingHealthKit)
            }
        }
    }

    private var syncStatusBanner: some View {
        let status = session.healthKitSyncStatus
        let text: String
        let icon: String
        let color: Color

        switch status {
        case .notRequested:
            text = String(localized: "Salva somente no Athly. Voce pode enviar ao Apple Health quando quiser.")
            icon = "heart.slash"
            color = AthlyTheme.Color.text2
        case .synced:
            text = String(localized: "Sincronizada com Apple Health")
            icon = "checkmark.circle.fill"
            color = AthlyTheme.Color.success
        case .failed:
            text = session.healthKitSyncError ?? String(localized: "Falha ao sincronizar com Apple Health")
            icon = "exclamationmark.triangle.fill"
            color = AthlyTheme.Color.warn
        case .unavailable:
            text = String(localized: "Salva localmente no Athly. Apple Health indisponivel neste dispositivo.")
            icon = "iphone"
            color = AthlyTheme.Color.text2
        case .pending:
            text = String(localized: "Sincronizacao com Apple Health pendente.")
            icon = "arrow.triangle.2.circlepath"
            color = AthlyTheme.Color.primary
        case nil:
            text = String(localized: "Corrida salva localmente no Athly.")
            icon = "iphone"
            color = AthlyTheme.Color.text2
        }

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(color)
                Text(syncMessage ?? text)
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .multilineTextAlignment(.leading)
                Spacer()
            }
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.vertical, AthlyTheme.Space.s3)
        .background(AthlyTheme.Color.surface)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
        )
    }

    private var canRetryHealthKitSync: Bool {
        session.healthKitSyncStatus != .synced
    }

    private func retryHealthKitSync() async {
        guard !isRetryingHealthKit else { return }
        isRetryingHealthKit = true
        syncMessage = nil
        defer { isRetryingHealthKit = false }

        do {
            let uuid = try await healthKitService.syncWorkout(
                result: runResult,
                session: session,
                runStore: runStore
            )
            healthKitWriteDenied = false

            if let workoutId = session.athlyWorkoutId {
                _ = try? await APIClient.shared.completeWorkout(
                    workoutId: workoutId,
                    appleHealthWorkoutUUID: uuid,
                    actualDistanceMeters: session.distanceMeters,
                    actualDurationSeconds: session.durationSeconds
                )
            }

            syncMessage = String(localized: "Sincronizada com Apple Health.")
        } catch {
            if let healthKitError = error as? HealthKitError,
               case .writeDenied = healthKitError {
                healthKitWriteDenied = true
            }
            syncMessage = String(localized: "Falha ao sincronizar: \(error.localizedDescription)")
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private var runResult: RunResult {
        let locations = session.routePoints.map { $0.toCLLocation() }
        return RunResult(
            startDate: session.startDate,
            endDate: session.endDate ?? session.startDate,
            distanceMeters: session.distanceMeters,
            durationSeconds: session.durationSeconds,
            averagePaceSecondsPerKm: session.averagePaceSecondsPerKm,
            elevationGainMeters: session.elevationGainMeters,
            caloriesBurned: session.caloriesBurned,
            locations: locations,
            splits: session.splits.map {
                SplitData(
                    kilometer: $0.kilometer,
                    distanceMeters: splitDistanceMeters($0),
                    durationSeconds: $0.durationSeconds,
                    elevationDelta: $0.elevationDelta
                )
            },
            segmentRecords: session.segmentRecords ?? [],
            pauseIntervals: session.pauseIntervals ?? [],
            heartRateSamples: session.importedHeartRateSamples ?? [],
            laps: session.importedLaps ?? [],
            isIndoor: session.isIndoor ?? false,
            importFingerprint: session.importFingerprint,
            importFormat: session.importFormat
        )
    }

    private func splitDistanceMeters(_ split: Split) -> Double {
        guard split.paceSecondsPerKm > 0 else { return 0 }
        return split.durationSeconds / split.paceSecondsPerKm * 1000.0
    }
}

// MARK: - Run detail layout (History)

/// A secondary readout under the headline numbers: elevation, energy, heart rate, laps.
struct RunDetailMetric: Identifiable {
    let id: String
    let icon: String
    let value: String
    let label: String
}

/// The History detail screen for any run, from Apple Health or the Athly tracker.
/// Order follows the question a runner brings to it: what did I run, where, how did it compare
/// to the plan, how was each block and each kilometre, then what can I do with it.
struct RunDetailContent<Footer: View>: View {
    let workoutTitle: String?
    let startDate: Date
    let sourceLabel: String
    let prescribedWorkout: WorkoutModel?
    let executed: ExecutedRunValues
    let metrics: [RunDetailMetric]
    let coordinates: [CLLocationCoordinate2D]
    let isLoadingRoute: Bool
    let segments: [SegmentRecord]
    let segmentationOrigin: WorkoutSegmentationOrigin?
    let segmentationConfidence: WorkoutSegmentationConfidence?
    let segmentationNotice: String?
    let splits: [RunSplitRow]
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s6) {
            header
            RunHeadlineMetrics(executed: executed, metrics: metrics)

            if !coordinates.isEmpty {
                SummaryMapView(coordinates: coordinates)
                    .allowsHitTesting(false)
                    .frame(height: 188)
                    .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                            .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
                    )
                    .accessibilityLabel("Mapa do percurso")
            } else if isLoadingRoute {
                RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                    .fill(AthlyTheme.Color.surface)
                    .frame(height: 188)
                    .overlay(ProgressView().tint(AthlyTheme.Color.text3))
                    .accessibilityLabel("Carregando percurso")
            }

            if let prescribedWorkout, !prescribedWorkout.plannedTargets.isEmpty {
                RunDetailSection(title: "Plano vs feito") {
                    PlanVsRunTable(planned: prescribedWorkout.plannedTargets, executed: executed)
                        .padding(AthlyTheme.Space.s4)
                }
            }

            blocks

            if !splits.isEmpty {
                RunDetailSection(title: "Splits") {
                    RunPaceSplits(splits: splits)
                }
            }

            footer()
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.top, AthlyTheme.Space.s3)
        .padding(.bottom, AthlyTheme.Space.s6)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s2) {
            HStack(alignment: .firstTextBaseline, spacing: AthlyTheme.Space.s3) {
                Text(workoutTitle ?? String(localized: "Corrida"))
                    .font(AthlyTheme.Typography.heading(26))
                    .tracking(-0.4)
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let outcome {
                    PlanOutcomeBadge(outcome: outcome)
                }
            }
            Text(metaLine)
                .font(AthlyTheme.Typography.body(14))
                .foregroundStyle(AthlyTheme.Color.text2)
        }
    }

    private var outcome: PlanOutcome? {
        switch prescribedWorkout?.status {
        case .done?: return .done
        case .partial?: return .partial
        default: return nil
        }
    }

    private var metaLine: String {
        let day = startDate.formatted(.dateTime.weekday(.wide).day().month(.wide))
        let time = startDate.formatted(date: .omitted, time: .shortened)
        return "\(day) · \(time) · \(sourceLabel)"
    }

    // MARK: Blocks

    @ViewBuilder
    private var blocks: some View {
        let paired = PrescribedBlockPairing.pair(segments, with: prescribedWorkout)
        let visible = paired.filter {
            $0.record.skipped
                || !RunExecutedSegmentsSection.displayableSegments([$0.record], origin: segmentationOrigin).isEmpty
        }

        if !visible.isEmpty {
            RunDetailSection(title: "Blocos") {
                VStack(spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.offset) { index, pair in
                        RunBlockRow(record: pair.record, prescribed: pair.prescribed)
                        if index < visible.count - 1 { RunDetailDivider() }
                    }
                    if let provenance {
                        RunDetailDivider()
                        Text(provenance)
                            .font(AthlyTheme.Typography.body(12))
                            .foregroundStyle(AthlyTheme.Color.text3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, AthlyTheme.Space.s4)
                            .padding(.vertical, AthlyTheme.Space.s3)
                    }
                }
            } note: {
                segmentationNoticeView
            }
        } else if let prescribedWorkout {
            VStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
                WorkoutPrescriptionSection(workout: prescribedWorkout)
                    .padding(.horizontal, -AthlyTheme.Space.s4)
                segmentationNoticeView
            }
        }
    }

    @ViewBuilder
    private var segmentationNoticeView: some View {
        if let segmentationNotice {
            Label {
                Text(segmentationNotice)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "info.circle")
                    .foregroundStyle(AthlyTheme.Color.warn)
            }
            .font(AthlyTheme.Typography.body(12))
            .foregroundStyle(AthlyTheme.Color.text2)
        }
    }

    private var provenance: String? {
        guard let segmentationOrigin else { return nil }
        return [segmentationOrigin.displayName, segmentationConfidence?.displayName]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

/// Distance, time and pace as one band, with the secondary readouts beneath a hairline.
struct RunHeadlineMetrics: View {
    let executed: ExecutedRunValues
    let metrics: [RunDetailMetric]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: AthlyTheme.Space.s3) {
                headline(value: PlanVsRunMetric.km(executed.distanceKm), unit: "km", label: "Distância")
                headline(value: PlanVsRunMetric.clock(executed.durationSeconds), unit: nil, label: "Tempo")
                headline(value: RunSummaryFormatting.pace(executed.paceSecPerKm), unit: "/km", label: "Pace")
            }
            .padding(AthlyTheme.Space.s4)

            if !metrics.isEmpty {
                Rectangle().fill(AthlyTheme.Color.border).frame(height: 1)
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: AthlyTheme.Space.s3, alignment: .leading), count: metrics.count == 3 ? 3 : 2),
                    alignment: .leading,
                    spacing: AthlyTheme.Space.s3
                ) {
                    ForEach(metrics) { metric in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(metric.value)
                                .font(AthlyTheme.Typography.mono(14))
                                .foregroundStyle(AthlyTheme.Color.text1)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Label(metric.label, systemImage: metric.icon)
                                .labelStyle(RunMetricLabelStyle())
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(AthlyTheme.Space.s4)
            }
        }
        .athlyCard()
    }

    private func headline(value: String, unit: String?, label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(AthlyTheme.Typography.mono(24))
                    .foregroundStyle(AthlyTheme.Color.text1)
                if let unit {
                    Text(unit)
                        .font(AthlyTheme.Typography.mono(12))
                        .foregroundStyle(AthlyTheme.Color.text3)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Text(label)
                .font(AthlyTheme.Typography.body(13))
                .foregroundStyle(AthlyTheme.Color.text3)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct RunMetricLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            configuration.icon.font(.system(size: 10, weight: .semibold))
            configuration.title.font(AthlyTheme.Typography.body(12))
        }
        .foregroundStyle(AthlyTheme.Color.text3)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A titled group on the detail screen: heading on the page, content on a surface card.
struct RunDetailSection<Content: View, Note: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: () -> Content
    @ViewBuilder let note: () -> Note

    init(title: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content, @ViewBuilder note: @escaping () -> Note) {
        self.title = title
        self.content = content
        self.note = note
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
            Text(title)
                .font(AthlyTheme.Typography.semibold(17))
                .foregroundStyle(AthlyTheme.Color.text1)
                .accessibilityAddTraits(.isHeader)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .athlyCard()
            note()
        }
    }
}

extension RunDetailSection where Note == EmptyView {
    init(title: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, content: content, note: { EmptyView() })
    }
}

struct RunDetailDivider: View {
    var body: some View {
        Rectangle()
            .fill(AthlyTheme.Color.border)
            .frame(height: 1)
            .padding(.leading, AthlyTheme.Space.s4)
    }
}

/// Pairs each executed block with the step the plan prescribed for it. Pairing is by position,
/// and only when the executed blocks are exactly the plan's steps; otherwise nothing is paired.
enum PrescribedBlockPairing {
    struct Pair {
        let record: SegmentRecord
        let prescribed: ActiveSegment?
    }

    static func pair(_ records: [SegmentRecord], with workout: WorkoutModel?) -> [Pair] {
        guard let steps = workout?.segments?.executionPlaylist(),
              steps.count == records.count,
              zip(records, steps).allSatisfy({ $0.kind == $1.kind }) else {
            return records.map { Pair(record: $0, prescribed: nil) }
        }
        return zip(records, steps).map { Pair(record: $0, prescribed: $1) }
    }
}

/// One executed block: what it was, how far and how long, its pace, and the plan's target beneath.
struct RunBlockRow: View {
    let record: SegmentRecord
    let prescribed: ActiveSegment?

    private var isWork: Bool { record.kind == .work }

    var body: some View {
        HStack(alignment: .center, spacing: AthlyTheme.Space.s3) {
            Image(systemName: RunSummaryFormatting.icon(for: record.kind))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isWork && !record.skipped ? AthlyTheme.Color.text1 : AthlyTheme.Color.text3)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                Text(record.label)
                    .font(AthlyTheme.Typography.medium(15))
                    .foregroundStyle(record.skipped ? AthlyTheme.Color.text3 : AthlyTheme.Color.text1)
                    .strikethrough(record.skipped, color: AthlyTheme.Color.text3)
                    .lineLimit(1)
                Text(record.skipped ? String(localized: "Não executado") : detail)
                    .font(AthlyTheme.Typography.mono(12))
                    .foregroundStyle(AthlyTheme.Color.text3)
                    .lineLimit(1)
            }

            Spacer(minLength: AthlyTheme.Space.s2)

            VStack(alignment: .trailing, spacing: 2) {
                if record.skipped {
                    Text(PlanOutcome.skipped.label)
                        .font(AthlyTheme.Typography.mono(12))
                        .foregroundStyle(AthlyTheme.Color.dangerInk)
                } else if showsPace {
                    Text(RunSummaryFormatting.pace(record.paceSecondsPerKm))
                        .font(AthlyTheme.Typography.mono(15))
                        .foregroundStyle(isWork ? AthlyTheme.Color.text1 : AthlyTheme.Color.text2)
                }
                if let target = targetText {
                    Text(target)
                        .font(AthlyTheme.Typography.mono(11))
                        .foregroundStyle(targetColor)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.vertical, AthlyTheme.Space.s3)
        .accessibilityElement(children: .combine)
    }

    private var showsPace: Bool { record.distanceMeters >= 100 && record.paceSecondsPerKm > 0 }

    private var detail: String {
        let distance = record.distanceMeters >= 1000
            ? "\(PlanVsRunMetric.km(record.distanceMeters / 1000)) km"
            : "\(Int(record.distanceMeters.rounded())) m"
        return "\(distance) · \(PlanVsRunMetric.clock(record.durationSeconds))"
    }

    private var paceRange: (Double, Double)? {
        guard let target = prescribed?.target else { return nil }
        let lo = target.paceSecPerKmMin ?? target.paceSecPerKmMax
        let hi = target.paceSecPerKmMax ?? target.paceSecPerKmMin
        guard let lo, let hi else { return nil }
        return (Double(min(lo, hi)), Double(max(lo, hi)))
    }

    /// "alvo 4:25–4:35" when the plan set a pace; otherwise the step's length ("plano 400 m").
    private var targetText: String? {
        guard let prescribed else { return nil }
        if let (lo, hi) = paceRange {
            let range = lo == hi
                ? RunSummaryFormatting.pace(lo)
                : "\(RunSummaryFormatting.pace(lo))–\(RunSummaryFormatting.pace(hi))"
            return String(localized: "alvo \(range)")
        }
        let length: String
        switch prescribed.end.by {
        case .distanceM:
            length = prescribed.end.value >= 1000
                ? "\(PlanVsRunMetric.km(prescribed.end.value / 1000)) km"
                : "\(Int(prescribed.end.value)) m"
        case .durationSec:
            length = PlanVsRunMetric.clock(prescribed.end.value)
        case .reps:
            return nil
        }
        return String(localized: "plano \(length)")
    }

    private var targetColor: Color {
        guard let (lo, hi) = paceRange, showsPace, !record.skipped else { return AthlyTheme.Color.text3 }
        let pace = record.paceSecondsPerKm
        let inRange = pace >= lo * (1 - PlanVsRunMetric.tolerance) && pace <= hi * (1 + PlanVsRunMetric.tolerance)
        return inRange ? AthlyTheme.Color.success : AthlyTheme.Color.warn
    }
}

/// Kilometre splits as pace bars: a longer bar is a faster kilometre, so the shape of the run
/// reads at a glance. The fastest kilometre carries the only emphasis.
struct RunPaceSplits: View {
    let splits: [RunSplitRow]
    /// Tags the fastest kilometre "Mais rápido" (post-run summary).
    var marksFastest = false

    private var paces: [Double] { splits.map(\.paceSecondsPerKm).filter { $0 > 0 && $0.isFinite } }

    var body: some View {
        let fastest = paces.min() ?? 0
        let slowest = paces.max() ?? 0
        VStack(spacing: AthlyTheme.Space.s2) {
            ForEach(Array(splits.enumerated()), id: \.offset) { _, split in
                let isFastest = split.paceSecondsPerKm == fastest && paces.count > 1
                HStack(spacing: AthlyTheme.Space.s3) {
                    Text("\(split.kilometer)")
                        .font(AthlyTheme.Typography.mono(12))
                        .foregroundStyle(AthlyTheme.Color.text3)
                        .frame(width: 22, alignment: .trailing)

                    GeometryReader { proxy in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(isFastest ? AthlyTheme.Color.text2 : AthlyTheme.Color.card2)
                            .frame(width: proxy.size.width * fraction(split.paceSecondsPerKm, fastest: fastest, slowest: slowest))
                    }
                    .frame(height: 10)

                    Text(RunSummaryFormatting.pace(split.paceSecondsPerKm))
                        .font(AthlyTheme.Typography.mono(13))
                        .foregroundStyle(isFastest ? AthlyTheme.Color.text1 : AthlyTheme.Color.text2)
                        .frame(width: 44, alignment: .trailing)
                }
                .frame(minHeight: 22)
                .overlay(alignment: .bottomLeading) {
                    if isFastest && marksFastest {
                        Label("Mais rápido", systemImage: "bolt.fill")
                            .font(AthlyTheme.Typography.semibold(11))
                            .foregroundStyle(AthlyTheme.Color.success)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(AthlyTheme.Color.successSoft))
                            .offset(x: 34, y: 20)
                    }
                }
                .padding(.bottom, isFastest && marksFastest ? 22 : 0)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Km \(split.kilometer)"))
                .accessibilityValue(Text("\(RunSummaryFormatting.pace(split.paceSecondsPerKm)) /km"))
            }
            HStack {
                Text("km")
                Spacer()
                Text("/km")
            }
            .font(AthlyTheme.Typography.mono(11))
            .foregroundStyle(AthlyTheme.Color.text3)
            .padding(.top, 2)
            .accessibilityHidden(true)
        }
        .padding(AthlyTheme.Space.s4)
    }

    /// Faster → longer. The slowest kilometre still keeps a third of the width so it stays visible.
    private func fraction(_ pace: Double, fastest: Double, slowest: Double) -> CGFloat {
        guard pace > 0, slowest > fastest else { return 1 }
        let t = (slowest - pace) / (slowest - fastest)
        return CGFloat(0.35 + 0.65 * t)
    }
}

/// The outcome pill shared by the History list and the detail header.
struct PlanOutcomeBadge: View {
    let outcome: PlanOutcome

    var body: some View {
        Text(outcome.label)
            .font(AthlyTheme.Typography.mono(11))
            .textCase(.uppercase)
            .tracking(0.5)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10)
            .frame(height: 24)
            .foregroundStyle(outcome.color)
            .background(outcome.color.opacity(0.12))
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(outcome.color.opacity(0.25), lineWidth: 1))
    }
}
