import SwiftUI
import MapKit

/// After the stop: the run is saved, then shown whole — totals, where it went, how the pace and
/// the ground moved, each kilometre — with the photo as the one thing left to do.
struct RunSummaryView: View {
    @ObservedObject var viewModel: RunViewModel
    @EnvironmentObject private var runStore: RunStore
    @EnvironmentObject private var planVM: TrainingPlanViewModel
    @Environment(\.scenePhase) private var scenePhase

    /// The raw run export (pace/splits audit), kept as a toolbar share action.
    @State private var reportURL: URL?
    @State private var showCamera = false

    private var isLoading: Bool { viewModel.isSaving && !viewModel.isSaved }

    var body: some View {
        ZStack(alignment: .bottom) {
            AthlyTheme.Color.bg.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: AthlyTheme.Space.s6) {
                    header
                    if let result = viewModel.lastRunResult {
                        if isLoading {
                            RunSummarySkeleton()
                        } else {
                            content(result)
                        }
                    }
                }
                .padding(.horizontal, AthlyTheme.Space.s4)
                .padding(.top, AthlyTheme.Space.s2)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)

            footer
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                if let reportURL {
                    ShareLink(item: reportURL) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .foregroundStyle(AthlyTheme.Color.text2)
                    }
                    .accessibilityLabel("Exportar dados da corrida")
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Concluir") { viewModel.dismissSummary() }
                    .font(AthlyTheme.Typography.semibold(16))
                    .foregroundStyle(viewModel.isSaving ? AthlyTheme.Color.text3 : AthlyTheme.Color.primaryInk)
                    .disabled(viewModel.isSaving)
            }
        }
        .toolbarBackground(AthlyTheme.Color.bg, for: .navigationBar)
        .task {
            await viewModel.saveRun(runStore: runStore)
        }
        .onAppear {
            if let result = viewModel.lastRunResult {
                reportURL = RunReportGenerator.fileURL(for: result)
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                viewModel.refreshHealthKitWriteAuthorization()
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            if let result = viewModel.lastRunResult {
                CameraWatermarkView(data: WatermarkData(from: result))
            }
        }
        .sheet(isPresented: $viewModel.showWorkoutFeedback) {
            if let workout = viewModel.pendingWorkout {
                WorkoutCompletionSheet(
                    workout: workout,
                    initialStep: .feedback,
                    onComplete: { _, _ in
                        let healthKitUUID = viewModel.lastSavedHealthKitUUID
                        let result = viewModel.lastRunResult
                        let outcome: WorkoutCompletionOutcome
                        if let result {
                            outcome = await planVM.completeWorkoutWithRunResult(
                                workout,
                                result: result,
                                healthKitUUID: healthKitUUID
                            )
                        } else {
                            outcome = await planVM.completeWorkout(workout)
                        }

                        return outcome
                    },
                    onDismiss: {
                        viewModel.showWorkoutFeedback = false
                    }
                )
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s2) {
            Text("Corrida finalizada!")
                .font(AthlyTheme.Typography.heading(28))
                .tracking(-0.5)
                .foregroundStyle(AthlyTheme.Color.text1)
                .accessibilityAddTraits(.isHeader)
            if let result = viewModel.lastRunResult {
                Text(metaLine(result))
                    .font(AthlyTheme.Typography.body(14))
                    .foregroundStyle(AthlyTheme.Color.text2)
            }
            saveStatus
        }
    }

    private func metaLine(_ result: RunResult) -> String {
        let title = viewModel.pendingWorkout?.title ?? String(localized: "Corrida livre")
        let day = result.startDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        let time = result.startDate.formatted(date: .omitted, time: .shortened)
        return "\(title) · \(day) · \(time)"
    }

    @ViewBuilder
    private var saveStatus: some View {
        if viewModel.isSaving {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini).tint(AthlyTheme.Color.primary)
                Text("Salvando corrida…")
            }
            .font(AthlyTheme.Typography.semibold(12))
            .foregroundStyle(AthlyTheme.Color.text2)
        } else if let error = viewModel.saveError {
            VStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(AthlyTheme.Typography.semibold(12))
                    .foregroundStyle(AthlyTheme.Color.warn)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: AthlyTheme.Space.s2) {
                    if viewModel.healthKitWriteDenied {
                        Button("Abrir Ajustes") { openAppSettings() }
                            .buttonStyle(AthlySecondaryButtonStyle())
                    }
                    if viewModel.canRetryHealthKitSync {
                        Button {
                            Task { await viewModel.retryHealthKitSync(runStore: runStore) }
                        } label: {
                            Label("Tentar novamente", systemImage: "arrow.triangle.2.circlepath")
                        }
                        .buttonStyle(AthlySecondaryButtonStyle())
                    }
                }
            }
        } else if viewModel.isSaved {
            Label("Salva no Histórico e no Apple Saúde", systemImage: "checkmark.circle")
                .font(AthlyTheme.Typography.semibold(12))
                .foregroundStyle(AthlyTheme.Color.success)
        }
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ result: RunResult) -> some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s2) {
            RunTotalsRow(items: [
                (LocalizedFormatting.formattedDistanceKm(result.distanceMeters / 1000), "km"),
                (PlanVsRunMetric.clock(result.durationSeconds), "tempo"),
                (RunSummaryFormatting.pace(result.averagePaceSecondsPerKm), "ritmo médio")
            ])
            RunTotalsRow(items: secondaryTotals(result))
        }

        if result.locations.count >= 2 {
            RunDetailSection(title: "Trajeto") {
                SummaryMapView(coordinates: result.locations.map(\.coordinate))
                    .allowsHitTesting(false)
                    .frame(height: 210)
                    .accessibilityLabel("Mapa do trajeto completo")
            }
        }

        let samples = RunPaceElevationChart.samples(from: result)
        if samples.count >= 3 {
            RunDetailSection(title: "Ritmo e elevação") {
                RunPaceElevationChart(samples: samples, duration: result.durationSeconds)
                    .padding(AthlyTheme.Space.s3)
            }
        }

        if !result.splits.isEmpty {
            RunDetailSection(title: "Splits") {
                RunPaceSplits(splits: result.splits.map { RunSplitRow(split: $0) }, marksFastest: true)
            }
        }
    }

    private func secondaryTotals(_ result: RunResult) -> [(String, LocalizedStringKey)] {
        var items: [(String, LocalizedStringKey)] = [
            ("\(Int(result.elevationGainMeters.rounded())) m", "elevação"),
            ("\(Int(result.caloriesBurned.rounded()))", "kcal (estim.)")
        ]
        if let intervals = IntervalsOnTarget(records: result.segmentRecords, workout: viewModel.pendingWorkout) {
            items.append(("\(intervals.onTarget)/\(intervals.total)", "tiros no alvo"))
        }
        return items
    }

    // MARK: Footer

    private var footer: some View {
        Button {
            showCamera = true
        } label: {
            Label("Foto com marca d'água", systemImage: "camera")
        }
        .buttonStyle(AthlyGradientButtonStyle())
        .disabled(!viewModel.isSaved || viewModel.lastRunResult == nil)
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.top, AthlyTheme.Space.s5)
        .padding(.bottom, AthlyTheme.Space.s4)
        .background(
            LinearGradient(
                stops: [.init(color: AthlyTheme.Color.bg.opacity(0), location: 0),
                        .init(color: AthlyTheme.Color.bg, location: 0.3)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
        )
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

// MARK: - Summary pieces

/// Three equal tiles: value over its unit.
struct RunTotalsRow: View {
    let items: [(String, LocalizedStringKey)]

    var body: some View {
        HStack(spacing: AthlyTheme.Space.s2) {
            ForEach(0..<3, id: \.self) { index in
                if index < items.count {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(items[index].0)
                            .font(.custom("JetBrainsMono-Bold", size: 22))
                            .foregroundStyle(AthlyTheme.Color.text1)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(items[index].1)
                            .font(AthlyTheme.Typography.body(12))
                            .foregroundStyle(AthlyTheme.Color.text2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AthlyTheme.Space.s3)
                    .background(AthlyTheme.Color.surface)
                    .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                            .stroke(AthlyTheme.Color.border, lineWidth: 1)
                    )
                    .accessibilityElement(children: .combine)
                } else {
                    Color.clear.frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// How many of the workout's intervals were run inside their target pace.
struct IntervalsOnTarget {
    let onTarget: Int
    let total: Int

    /// Records are written in playlist order, so the n-th record is the n-th prescribed step.
    init?(records: [SegmentRecord], workout: WorkoutModel?) {
        guard let steps = workout?.segments?.executionPlaylist() else { return nil }
        let workSteps = steps.filter { $0.kind == .work && RunSegmentCardModel.paceRange($0.target) != nil }
        guard !workSteps.isEmpty else { return nil }
        var hits = 0
        for (record, step) in zip(records, steps) where record.kind == step.kind && step.kind == .work {
            guard !record.skipped, record.distanceMeters >= 100,
                  let (lo, hi) = RunSegmentCardModel.paceRange(step.target) else { continue }
            let pace = record.paceSecondsPerKm
            if pace >= lo * (1 - PlanVsRunMetric.tolerance) && pace <= hi * (1 + PlanVsRunMetric.tolerance) {
                hits += 1
            }
        }
        onTarget = hits
        total = workSteps.count
    }
}

/// Placeholder blocks while the run is being saved.
struct RunSummarySkeleton: View {
    @State private var phase: CGFloat = -1

    var body: some View {
        VStack(spacing: AthlyTheme.Space.s3) {
            block(height: 76)
            block(height: 200)
            block(height: 140)
        }
        .onAppear {
            withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { phase = 1 }
        }
        .accessibilityHidden(true)
    }

    private func block(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
            .fill(AthlyTheme.Color.card)
            .overlay(
                GeometryReader { proxy in
                    LinearGradient(
                        colors: [.clear, AthlyTheme.Color.card2, .clear],
                        startPoint: .leading, endPoint: .trailing
                    )
                    .frame(width: proxy.size.width * 0.6)
                    .offset(x: phase * proxy.size.width)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
            .frame(height: height)
    }
}

/// Pace (line, faster is higher) over elevation (area) across the run's time.
struct RunPaceElevationChart: View {
    struct Sample: Equatable {
        let t: Double
        let pace: Double
        let altitude: Double
    }

    let samples: [Sample]
    let duration: Double

    private let left: CGFloat = 34, right: CGFloat = 40, top: CGFloat = 10, bottom: CGFloat = 22

    var body: some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s2) {
            Canvas { context, size in
                draw(in: &context, size: size)
            }
            .frame(height: 150)
            .accessibilityElement()
            .accessibilityLabel("Gráfico de ritmo e perfil de elevação ao longo da corrida")

            HStack(spacing: AthlyTheme.Space.s4) {
                legend(swatch: Capsule().fill(AthlyTheme.Color.primary).frame(width: 18, height: 3),
                       text: "Ritmo (mais alto = mais rápido)")
                legend(swatch: RoundedRectangle(cornerRadius: 3).fill(AthlyTheme.Color.text2.opacity(0.28)).frame(width: 18, height: 10),
                       text: "Elevação")
            }
            .accessibilityHidden(true)
        }
    }

    private func legend(swatch: some View, text: LocalizedStringKey) -> some View {
        HStack(spacing: 6) {
            swatch
            Text(text)
                .font(AthlyTheme.Typography.body(12))
                .foregroundStyle(AthlyTheme.Color.text2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var paceBounds: (Double, Double) {
        let paces = samples.map(\.pace).sorted()
        // Trim the extremes so one GPS hiccup does not flatten the line.
        let lo = paces[Int(Double(paces.count - 1) * 0.05)]
        let hi = paces[Int(Double(paces.count - 1) * 0.95)]
        let floor = (lo / 60).rounded(.down) * 60
        let ceil = max((hi / 60).rounded(.up) * 60, floor + 60)
        return (floor, ceil)
    }

    private var altitudeBounds: (Double, Double) {
        let alts = samples.map(\.altitude)
        let lo = alts.min() ?? 0, hi = alts.max() ?? 0
        let pad = max(2, (hi - lo) * 0.15)
        return (lo - pad, hi + pad)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let plotW = size.width - left - right
        let plotH = size.height - top - bottom
        guard plotW > 0, plotH > 0 else { return }
        let tMax = max(60, duration, samples.last?.t ?? 0)
        let (pMin, pMax) = paceBounds
        let (aMin, aMax) = altitudeBounds
        func x(_ t: Double) -> CGFloat { left + plotW * CGFloat(t / tMax) }
        func yPace(_ p: Double) -> CGFloat { top + plotH * CGFloat((min(pMax, max(pMin, p)) - pMin) / (pMax - pMin)) }
        func yAlt(_ a: Double) -> CGFloat { top + plotH * CGFloat(1 - (a - aMin) / max(1, aMax - aMin)) }

        // Grid
        for f in [0.0, 0.5, 1.0] {
            var line = Path()
            let y = top + plotH * f
            line.move(to: CGPoint(x: left, y: y))
            line.addLine(to: CGPoint(x: left + plotW, y: y))
            context.stroke(line, with: .color(.white.opacity(0.07)), lineWidth: 1)
        }

        // Elevation area
        var area = Path()
        area.move(to: CGPoint(x: x(samples[0].t), y: top + plotH))
        for s in samples { area.addLine(to: CGPoint(x: x(s.t), y: yAlt(s.altitude))) }
        area.addLine(to: CGPoint(x: x(samples[samples.count - 1].t), y: top + plotH))
        area.closeSubpath()
        context.fill(area, with: .color(AthlyTheme.Color.text2.opacity(0.22)))
        var ridge = Path()
        for (i, s) in samples.enumerated() {
            let p = CGPoint(x: x(s.t), y: yAlt(s.altitude))
            i == 0 ? ridge.move(to: p) : ridge.addLine(to: p)
        }
        context.stroke(ridge, with: .color(AthlyTheme.Color.text2.opacity(0.5)), lineWidth: 1)

        // Pace line
        var pace = Path()
        for (i, s) in samples.enumerated() {
            let p = CGPoint(x: x(s.t), y: yPace(s.pace))
            i == 0 ? pace.move(to: p) : pace.addLine(to: p)
        }
        context.stroke(pace, with: .color(AthlyTheme.Color.primary),
                       style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))

        // Axes labels
        let labelColor = AthlyTheme.Color.text2
        let paceSteps = Int((pMax - pMin) / 60)
        let stride = max(1, paceSteps / 3)
        for minute in Swift.stride(from: Int(pMin / 60), through: Int(pMax / 60), by: stride) {
            let text = Text("\(minute):00").font(AthlyTheme.Typography.mono(11)).foregroundColor(labelColor)
            context.draw(text, at: CGPoint(x: left - 6, y: yPace(Double(minute * 60))), anchor: .trailing)
        }
        let altHigh = Text("\(Int(aMax.rounded())) m").font(AthlyTheme.Typography.mono(11)).foregroundColor(labelColor)
        let altLow = Text("\(Int(aMin.rounded())) m").font(AthlyTheme.Typography.mono(11)).foregroundColor(labelColor)
        context.draw(altHigh, at: CGPoint(x: left + plotW + 4, y: top + 4), anchor: .leading)
        context.draw(altLow, at: CGPoint(x: left + plotW + 4, y: top + plotH - 4), anchor: .leading)
        let start = Text("0:00").font(AthlyTheme.Typography.mono(11)).foregroundColor(labelColor)
        let end = Text(PlanVsRunMetric.clock(duration)).font(AthlyTheme.Typography.mono(11)).foregroundColor(labelColor)
        context.draw(start, at: CGPoint(x: left, y: size.height - 2), anchor: .bottomLeading)
        context.draw(end, at: CGPoint(x: left + plotW, y: size.height - 2), anchor: .bottomTrailing)
    }

    /// One sample every ~15 s of moving time: pace over a 30 s window, altitude at the sample.
    static func samples(from result: RunResult) -> [Sample] {
        let locations = result.locations.filter { $0.horizontalAccuracy >= 0 && $0.horizontalAccuracy < 50 }
        guard locations.count >= 3, let first = locations.first else { return [] }
        let paused = result.pauseIntervals
        func pausedBefore(_ date: Date) -> Double {
            paused.reduce(0) { total, interval in
                guard interval.start < date else { return total }
                return total + min(date, interval.end).timeIntervalSince(interval.start)
            }
        }
        var cumulative: [Double] = [0]
        for i in 1..<locations.count {
            cumulative.append(cumulative[i - 1] + locations[i].distance(from: locations[i - 1]))
        }
        var samples: [Sample] = []
        var nextT = 0.0
        var windowStart = 0
        for i in 0..<locations.count {
            let t = locations[i].timestamp.timeIntervalSince(first.timestamp) - pausedBefore(locations[i].timestamp)
            guard t >= nextT else { continue }
            while windowStart < i,
                  locations[i].timestamp.timeIntervalSince(locations[windowStart].timestamp) > 30 {
                windowStart += 1
            }
            let meters = cumulative[i] - cumulative[windowStart]
            let seconds = locations[i].timestamp.timeIntervalSince(locations[windowStart].timestamp)
            if meters > 20, seconds > 5 {
                let pace = seconds / (meters / 1000)
                if pace > 120, pace < 1200 {
                    samples.append(Sample(t: t, pace: pace, altitude: locations[i].altitude))
                }
            }
            nextT = t + 15
        }
        return samples
    }
}

// MARK: - Shared Run Summary Components

struct RunSplitRow {
    let kilometer: Int
    let paceSecondsPerKm: Double

    init(kilometer: Int, paceSecondsPerKm: Double) {
        self.kilometer = kilometer
        self.paceSecondsPerKm = paceSecondsPerKm
    }

    init(split: SplitData) {
        self.kilometer = split.kilometer
        self.paceSecondsPerKm = split.paceSecondsPerKm
    }

    init(split: Split) {
        self.kilometer = split.kilometer
        self.paceSecondsPerKm = split.paceSecondsPerKm
    }

    init(split: KmSplit) {
        self.kilometer = split.kilometer
        self.paceSecondsPerKm = split.paceSecondsPerKm
    }
}

struct RunExecutedSegmentsSection: View {
    let segments: [SegmentRecord]
    let origin: WorkoutSegmentationOrigin?
    let confidence: WorkoutSegmentationConfidence?

    init(
        segments: [SegmentRecord],
        origin: WorkoutSegmentationOrigin? = nil,
        confidence: WorkoutSegmentationConfidence? = nil
    ) {
        self.segments = segments
        self.origin = origin
        self.confidence = confidence
    }

    var body: some View {
        RunSummaryListSection(title: "Blocos executados") {
            if let origin {
                HStack(spacing: 8) {
                    sourceBadge(origin.displayName, highlighted: origin == .prescribedRoute)
                    if let confidenceLabel = confidence?.displayName {
                        sourceBadge(confidenceLabel, highlighted: confidence == .exact)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                RunSummaryDivider()
            }

            ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                segmentRow(segment)

                if index < segments.count - 1 {
                    RunSummaryDivider()
                }
            }
        }
    }

    private func sourceBadge(_ text: String, highlighted: Bool) -> some View {
        Text(text)
            .font(AthlyTheme.Typography.medium(11))
            .foregroundStyle(highlighted ? AthlyTheme.Color.primary : AthlyTheme.Color.text2)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill((highlighted ? AthlyTheme.Color.primary : AthlyTheme.Color.text2).opacity(0.12))
            )
    }

    static func displayableSegments(
        _ records: [SegmentRecord],
        origin: WorkoutSegmentationOrigin? = nil
    ) -> [SegmentRecord] {
        records.filter {
            $0.kind != .rest
                && ($0.kind != .unknown || origin == .thirdPartyLaps)
                && ($0.distanceMeters > 5 || $0.durationSeconds > 3)
        }
    }

    @ViewBuilder
    private func segmentRow(_ segment: SegmentRecord) -> some View {
        let isWork = segment.kind == .work
        HStack(spacing: 10) {
            Image(systemName: RunSummaryFormatting.icon(for: segment.kind))
                .font(.system(size: 14))
                .foregroundStyle(isWork ? AthlyTheme.Color.primary : AthlyTheme.Color.text2)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(segment.skipped ? segment.label + String(localized: " (pulado)") : segment.label)
                    .font(AthlyTheme.Typography.medium(15))
                    .foregroundStyle(AthlyTheme.Color.text1)
                Text(RunSummaryFormatting.segmentDetail(segment))
                    .font(AthlyTheme.Typography.body(12))
                    .foregroundStyle(AthlyTheme.Color.text2)
            }

            Spacer()

            if segment.distanceMeters >= 100, segment.paceSecondsPerKm > 0 {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(RunSummaryFormatting.pace(segment.paceSecondsPerKm))
                        .font(.custom("SpaceGrotesk-SemiBold", size: 16).monospacedDigit())
                        .foregroundStyle(isWork ? AthlyTheme.Color.primary : AthlyTheme.Color.text1)
                    Text("/km")
                        .font(AthlyTheme.Typography.body(11))
                        .foregroundStyle(AthlyTheme.Color.text2)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

struct WorkoutPrescriptionSection: View {
    let workout: WorkoutModel

    var body: some View {
        RunSummaryListSection(title: "Treino prescrito") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: workout.sportType.sfSymbol)
                        .font(.system(size: 16))
                        .foregroundStyle(AthlyTheme.Color.primary)
                        .frame(width: 20)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(workout.title)
                            .font(AthlyTheme.Typography.semibold(16))
                            .foregroundStyle(AthlyTheme.Color.text1)
                        if let description = workout.description, !description.isEmpty {
                            Text(description)
                                .font(AthlyTheme.Typography.body(12))
                                .foregroundStyle(AthlyTheme.Color.text2)
                                .lineLimit(3)
                        }
                    }

                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, prescribedRows.isEmpty ? 14 : 6)

                if !prescribedRows.isEmpty {
                    RunSummaryDivider()

                    ForEach(Array(prescribedRows.enumerated()), id: \.offset) { index, row in
                        HStack(spacing: 10) {
                            Image(systemName: RunSummaryFormatting.icon(for: row.kind))
                                .font(.system(size: 14))
                                .foregroundStyle(row.kind == .work ? AthlyTheme.Color.primary : AthlyTheme.Color.text2)
                                .frame(width: 20)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.title)
                                    .font(AthlyTheme.Typography.medium(14))
                                    .foregroundStyle(AthlyTheme.Color.text1)
                                Text(row.detail)
                                    .font(AthlyTheme.Typography.body(12))
                                    .foregroundStyle(AthlyTheme.Color.text2)
                            }

                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)

                        if index < prescribedRows.count - 1 {
                            RunSummaryDivider()
                        }
                    }
                }
            }
        }
    }

    private struct PrescribedRow {
        let kind: SegmentKind
        let title: String
        let detail: String
    }

    private var prescribedRows: [PrescribedRow] {
        if let segments = workout.segments, !segments.segments.isEmpty {
            return segments.flatten().map { segment in
                PrescribedRow(
                    kind: segment.kind,
                    title: segment.label,
                    detail: RunSummaryFormatting.prescribedSegmentDetail(segment)
                )
            }
        }

        return workout.blocks.enumerated().map { index, block in
            PrescribedRow(
                kind: RunSummaryFormatting.kind(forLegacyBlockType: block.type),
                title: "\(index + 1). \(RunSummaryFormatting.legacyBlockTitle(block.type))",
                detail: RunSummaryFormatting.legacyBlockDetail(block)
            )
        }
    }
}

struct RunSummaryListSection<Content: View>: View {
    let title: LocalizedStringKey
    private let content: Content

    init(title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(AthlyTheme.Typography.semibold(17))
                .foregroundStyle(AthlyTheme.Color.text1)
                .padding(.horizontal, 16)

            VStack(spacing: 0) {
                content
            }
            .background(AthlyTheme.Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                    .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
            )
            .padding(.horizontal, 16)
        }
    }
}

struct RunSummaryDivider: View {
    var body: some View {
        Divider()
            .background(AthlyTheme.Color.border)
            .padding(.horizontal, 16)
    }
}

enum RunSummaryFormatting {
    static func duration(_ seconds: Double) -> String {
        let h = Int(seconds) / 3600
        let m = (Int(seconds) % 3600) / 60
        let s = Int(seconds) % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }

    static func pace(_ secondsPerKm: Double) -> String {
        guard secondsPerKm > 0, secondsPerKm.isFinite, secondsPerKm < 3600 else { return "--:--" }
        let total = Int(secondsPerKm.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    static func paceWithUnit(_ secondsPerKm: Double) -> String {
        "\(pace(secondsPerKm)) /km"
    }

    static func icon(for kind: SegmentKind) -> String {
        switch kind {
        case .warmup: return "figure.walk"
        case .work: return "bolt.fill"
        case .recovery: return "wind"
        case .cooldown: return "figure.cooldown"
        default: return "circle"
        }
    }

    static func segmentDetail(_ segment: SegmentRecord) -> String {
        let distance = distanceText(segment.distanceMeters)
        return "\(distance) · \(duration(segment.durationSeconds))"
    }

    static func prescribedSegmentDetail(_ segment: ActiveSegment) -> String {
        var parts = [endCondition(segment.end)]
        if let target = segment.target {
            parts.append(contentsOf: targetDetails(target))
        }
        return parts.joined(separator: " · ")
    }

    static func legacyBlockTitle(_ type: String) -> String {
        switch type.lowercased() {
        case "warmup": return String(localized: "Aquecimento")
        case "work", "main": return String(localized: "Principal")
        case "recovery": return String(localized: "Recuperacao")
        case "cooldown": return String(localized: "Desaceleramento")
        case "rest": return String(localized: "Descanso")
        default: return type.capitalized
        }
    }

    static func legacyBlockDetail(_ block: WorkoutBlock) -> String {
        var parts: [String] = []
        if let duration = block.duration {
            parts.append("\(Int(duration)) min")
        }
        if let distance = block.distance {
            parts.append(String(format: "%.1f km", distance))
        }
        if let pace = block.targetPace, !pace.isEmpty {
            parts.append("\(String(localized: "Ritmo")) \(pace)/km")
        }
        if let instructions = block.instructions, !instructions.isEmpty {
            parts.append(instructions)
        }
        return parts.isEmpty ? String(localized: "Sem alvo definido") : parts.joined(separator: " · ")
    }

    static func kind(forLegacyBlockType type: String) -> SegmentKind {
        switch type.lowercased() {
        case "warmup": return .warmup
        case "work", "main": return .work
        case "recovery": return .recovery
        case "cooldown": return .cooldown
        case "rest": return .rest
        default: return .unknown
        }
    }

    private static func distanceText(_ meters: Double) -> String {
        meters >= 1000
            ? String(format: "%.2f km", meters / 1000)
            : String(format: "%.0f m", meters)
    }

    private static func endCondition(_ end: SegmentEndCondition) -> String {
        switch end.by {
        case .distanceM:
            return distanceText(end.value)
        case .durationSec:
            return duration(end.value)
        case .reps:
            return "\(Int(end.value)) reps"
        }
    }

    private static func targetDetails(_ target: SegmentTarget) -> [String] {
        var parts: [String] = []
        if let min = target.paceSecPerKmMin, let max = target.paceSecPerKmMax {
            parts.append("\(String(localized: "Ritmo")) \(pace(Double(min)))-\(pace(Double(max)))/km")
        } else if let min = target.paceSecPerKmMin {
            parts.append("\(String(localized: "Ritmo")) >= \(pace(Double(min)))/km")
        } else if let max = target.paceSecPerKmMax {
            parts.append("\(String(localized: "Ritmo")) <= \(pace(Double(max)))/km")
        }
        if let effort = target.effortTargetText {
            parts.append(effort)
        }
        return parts
    }
}
