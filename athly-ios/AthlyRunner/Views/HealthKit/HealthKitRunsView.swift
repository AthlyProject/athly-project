import SwiftUI

struct HealthKitRunsView: View {
    private let title: LocalizedStringKey
    private let showsPlanTab: Bool

    @Environment(\.isAppTabActive) private var isTabActive
    @EnvironmentObject private var planVM: TrainingPlanViewModel
    @EnvironmentObject private var runStore: RunStore

    @StateObject private var viewModel: HealthKitRunsViewModel = {
        #if targetEnvironment(simulator)
        return HealthKitRunsViewModel(healthKitService: MockHealthKitService())
        #else
        return HealthKitRunsViewModel(healthKitService: HealthKitService())
        #endif
    }()

    @State private var selectedTab: HistoryTab
    @State private var historyEntries: [RunHistoryEntry] = []
    @State private var planWeeks: [PlanWeek] = []
    @State private var localByWorkout: [String: RunSession] = [:]
    @State private var workoutToRepair: WorkoutModel?

    init(title: LocalizedStringKey = "Corridas do Apple Health", showsPlanTab: Bool = true) {
        self.title = title
        self.showsPlanTab = showsPlanTab
        _selectedTab = State(initialValue: showsPlanTab ? .plan : .healthKit)
    }

    private enum HistoryTab: String, CaseIterable {
        case plan = "Plano"
        case healthKit = "Corridas"

        var label: LocalizedStringKey {
            switch self {
            case .plan: return "Plano"
            case .healthKit: return "Corridas"
            }
        }
    }

    private enum RunHistoryEntry: Identifiable {
        case health(HealthKitRunItem)
        case local(RunSession)

        var id: String {
            switch self {
            case .health(let run): return "health-\(run.id)"
            case .local(let session): return "local-\(session.id.uuidString)"
            }
        }

        var startDate: Date {
            switch self {
            case .health(let run): return run.startDate
            case .local(let session): return session.startDate
            }
        }
    }

    private enum PrescribedRunSource {
        case health(HealthKitRunItem)
        case local(RunSession)
        /// Marked done or partial, but no run is linked.
        case missing
        case skipped
        /// Still `scheduled` after its window to start closed.
        case missed
    }

    private struct PrescribedRun: Identifiable {
        let workout: WorkoutModel
        let source: PrescribedRunSource

        var id: String { workout.id }

        var executed: ExecutedRunValues? {
            switch source {
            case .health(let run): return ExecutedRunValues(run)
            case .local(let session): return ExecutedRunValues(session)
            case .missing: return ExecutedRunValues(savedOn: workout)
            case .skipped, .missed: return nil
            }
        }

        var outcome: PlanOutcome {
            switch source {
            case .skipped: return .skipped
            case .missed: return .missed
            default: return workout.status == .partial ? .partial : .done
            }
        }

        var sourceLabel: String? {
            switch source {
            case .health: return String(localized: "Apple Health")
            case .local: return "Athly"
            case .missing, .skipped, .missed: return nil
            }
        }

        var needsRunData: Bool {
            if case .missing = source { return true }
            return false
        }
    }

    private struct PlanWeek: Identifiable {
        let start: Date
        let title: String
        let items: [PrescribedRun]
        let doneCount: Int
        let plannedCount: Int
        let runKm: Double
        let plannedKm: Double?

        var id: Date { start }
    }

    var body: some View {
        ZStack {
            AthlyTheme.Color.bg
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    AthlyTheme.Color.primary.opacity(0.14),
                    Color.clear
                ],
                center: .init(x: 0.05, y: 0.0),
                startRadius: 0,
                endRadius: 200
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [
                    AthlyTheme.Color.violet.opacity(0.08),
                    Color.clear
                ],
                center: .init(x: 1.0, y: 1.0),
                startRadius: 0,
                endRadius: 160
            )
            .ignoresSafeArea()

            if viewModel.isHealthUnavailable && historyEntries.isEmpty {
                healthUnavailableContent
            } else if let message = viewModel.errorMessage, historyEntries.isEmpty {
                errorContent(message: message)
            } else {
                content
            }

            #if DEBUG
            if let message = viewModel.zeppDiagnosticMessage {
                debugDiagnosticBanner(message)
                    .padding(.horizontal, AthlyTheme.Space.s4)
                    .padding(.bottom, AthlyTheme.Space.s5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
            #endif
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            #if DEBUG
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task { await viewModel.runZeppDiagnostic() }
                } label: {
                    if viewModel.isRunningZeppDiagnostic {
                        ProgressView()
                            .tint(AthlyTheme.Color.primary)
                    } else {
                        Image(systemName: "waveform.path.ecg")
                    }
                }
                .disabled(viewModel.isRunningZeppDiagnostic)
                .accessibilityLabel("Rodar diagnostico Zepp")
            }
            #endif
        }
        .task(id: isTabActive) {
            guard isTabActive else { return }
            await runStore.loadIfNeeded()
            await loadData(force: false)
        }
        .task(id: "\(isTabActive)-\(runStore.revision)-\(planVM.workoutsRevision)-\(viewModel.revision)") {
            guard isTabActive else { return }
            var byWorkout: [String: RunSession] = [:]
            for session in runStore.sortedSessions where session.status == "completed" {
                if let id = session.athlyWorkoutId, byWorkout[id] == nil { byWorkout[id] = session }
            }
            localByWorkout = byWorkout
            historyEntries = buildHistoryEntries
            planWeeks = buildPlanWeeks
        }
        .sheet(item: $workoutToRepair) { workout in
            WorkoutCompletionSheet(
                workout: workout,
                onComplete: { selection, fallback in
                    let outcome = await planVM.completeWorkoutSelection(
                        workout,
                        selection: selection,
                        fallback: fallback,
                        runStore: runStore
                    )
                    if case .success = outcome {
                        await loadData()
                    }
                    return outcome
                },
                onDismiss: { workoutToRepair = nil }
            )
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            if showsPlanTab {
                Picker("Historico", selection: $selectedTab) {
                    ForEach(HistoryTab.allCases, id: \.self) { tab in
                        Text(tab.label).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, AthlyTheme.Space.s4)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }

            if selectedTab == .plan && showsPlanTab {
                prescribedRunsContent
            } else {
                healthKitRunsContent
            }
        }
    }

    private var healthKitRunsContent: some View {
        Group {
            if historyEntries.isEmpty && viewModel.isInitialLoading {
                ProgressView()
                    .tint(AthlyTheme.Color.primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if historyEntries.isEmpty && viewModel.isEmptyAfterLoad {
                emptyContent
            } else if !historyEntries.isEmpty {
                healthKitRunsList
            } else {
                ProgressView()
                    .tint(AthlyTheme.Color.primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var prescribedRunsContent: some View {
        Group {
            if shouldShowPrescribedLoading {
                ProgressView()
                    .tint(AthlyTheme.Color.primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if planWeeks.isEmpty {
                emptyPrescribedContent
            } else {
                prescribedRunsList
            }
        }
    }

    private var healthKitRunsList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
                ForEach(Array(runWeeks.enumerated()), id: \.element.start) { index, week in
                    HistoryWeekHeader(title: week.title, stats: [
                        ("Corridas", "\(week.entries.count)"),
                        ("Volume", "\(PlanVsRunMetric.km(week.km)) km")
                    ])
                    .padding(.top, index == 0 ? AthlyTheme.Space.s1 : AthlyTheme.Space.s5)

                    HistoryGroup(items: week.entries) { entry in
                        runRow(entry)
                    }
                }

                if viewModel.isLoadingMore {
                    ProgressView()
                        .tint(AthlyTheme.Color.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AthlyTheme.Space.s5)
                }
            }
            .padding(AthlyTheme.Space.s4)
        }
        .athlyTabBarContentClearance()
        .scrollContentBackground(.hidden)
        .refreshable { await refreshData() }
    }

    @ViewBuilder
    private func runRow(_ entry: RunHistoryEntry) -> some View {
        switch entry {
        case .health(let run):
            NavigationLink {
                HealthKitRunDetailView(item: run)
            } label: {
                RunHistoryRow(startDate: run.startDate, executed: ExecutedRunValues(run), source: String(localized: "Apple Health"))
            }
            .buttonStyle(HistoryRowButtonStyle())
            .onAppear {
                Task { await viewModel.loadMoreIfNeeded(currentItem: run) }
            }
        case .local(let session):
            NavigationLink {
                RunSessionDetailView(session: session)
            } label: {
                RunHistoryRow(startDate: session.startDate, executed: ExecutedRunValues(session), source: "Athly", status: session.historyStatus)
            }
            .buttonStyle(HistoryRowButtonStyle())
        }
    }

    private struct RunWeek {
        let start: Date
        let title: String
        let entries: [RunHistoryEntry]
        let km: Double
    }

    private var runWeeks: [RunWeek] {
        let calendar = Self.weekCalendar
        let thisWeek = calendar.dateInterval(of: .weekOfYear, for: Date())?.start
        let grouped = Dictionary(grouping: historyEntries) { entry in
            calendar.dateInterval(of: .weekOfYear, for: entry.startDate)?.start ?? calendar.startOfDay(for: entry.startDate)
        }
        return grouped.keys.sorted(by: >).map { start in
            let entries = (grouped[start] ?? []).sorted { $0.startDate > $1.startDate }
            let km = entries.reduce(0.0) { total, entry in
                switch entry {
                case .health(let run): return total + run.distanceKm
                case .local(let session): return total + session.distanceMeters / 1000
                }
            }
            return RunWeek(start: start, title: Self.weekTitle(start: start, thisWeek: thisWeek, calendar: calendar), entries: entries, km: km)
        }
    }

    private var prescribedRunsList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
                ForEach(Array(planWeeks.enumerated()), id: \.element.id) { index, week in
                    HistoryWeekHeader(title: week.title, stats: [
                        ("Treinos", "\(week.doneCount)/\(week.plannedCount)"),
                        ("Volume", week.plannedKm.map {
                            "\(PlanVsRunMetric.km(week.runKm)) / \(PlanVsRunMetric.km($0)) km"
                        } ?? "\(PlanVsRunMetric.km(week.runKm)) km")
                    ])
                    .padding(.top, index == 0 ? AthlyTheme.Space.s1 : AthlyTheme.Space.s5)

                    HistoryGroup(items: week.items) { item in
                        NavigationLink {
                            destination(for: item)
                        } label: {
                            PlanHistoryRow(
                                workout: item.workout,
                                outcome: item.outcome,
                                executed: item.executed,
                                needsRunData: item.needsRunData
                            )
                        }
                        .buttonStyle(HistoryRowButtonStyle())
                    }
                }
            }
            .padding(AthlyTheme.Space.s4)
        }
        .athlyTabBarContentClearance()
        .scrollContentBackground(.hidden)
        .refreshable { await refreshData() }
    }

    @ViewBuilder
    private func destination(for item: PrescribedRun) -> some View {
        switch item.source {
        case .health(let run):
            HealthKitRunDetailView(item: run, prescribedWorkout: item.workout)
        case .local(let session):
            RunSessionDetailView(session: session, prescribedWorkout: item.workout)
        case .missing, .skipped, .missed:
            WorkoutDetailView(
                workout: item.workout,
                onComplete: { workoutToRepair = item.workout },
                onUnlink: { await planVM.uncompleteWorkout(item.workout, runStore: runStore) }
            )
        }
    }

    private var shouldShowPrescribedLoading: Bool {
        if !planWeeks.isEmpty { return false }
        if case .idle = viewModel.state { return true }
        return (planVM.isLoading && planVM.allWorkouts.isEmpty)
            || viewModel.isInitialLoading
            || viewModel.isRefreshing
            || viewModel.isResolvingLinkedRuns
    }

    private static var weekCalendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2 // segunda-feira, como o Plano
        return calendar
    }

    private var buildPlanWeeks: [PlanWeek] {
        var runsById: [String: HealthKitRunItem] = [:]
        for run in viewModel.allKnownRuns {
            runsById[run.id] = run
        }

        let calendar = Self.weekCalendar
        let startOfToday = calendar.startOfDay(for: Date())
        let runningWorkouts = planVM.allWorkouts.filter { $0.sportType == .running }

        let items: [PrescribedRun] = runningWorkouts.compactMap { workout in
            switch workout.status {
            case .done, .partial:
                if let session = localSession(for: workout) {
                    return PrescribedRun(workout: workout, source: .local(session))
                }
                if let uuid = healthKitUUID(for: workout), let run = runsById[uuid] {
                    return PrescribedRun(workout: workout, source: .health(run))
                }
                return PrescribedRun(workout: workout, source: .missing)
            case .skipped:
                return PrescribedRun(workout: workout, source: .skipped)
            case .scheduled:
                guard workout.parsedDate < startOfToday, !workout.canStartNow else { return nil }
                return PrescribedRun(workout: workout, source: .missed)
            }
        }

        let itemsByWeek = Dictionary(grouping: items) { item in
            calendar.dateInterval(of: .weekOfYear, for: item.workout.parsedDate)?.start
                ?? calendar.startOfDay(for: item.workout.parsedDate)
        }
        let workoutsByWeek = Dictionary(grouping: runningWorkouts) { workout in
            calendar.dateInterval(of: .weekOfYear, for: workout.parsedDate)?.start
                ?? calendar.startOfDay(for: workout.parsedDate)
        }
        let thisWeek = calendar.dateInterval(of: .weekOfYear, for: Date())?.start

        return itemsByWeek.keys.sorted(by: >).map { start in
            let weekItems = (itemsByWeek[start] ?? []).sorted { $0.workout.parsedDate > $1.workout.parsedDate }
            let prescribed = workoutsByWeek[start] ?? []
            let plannedKm = prescribed.compactMap { $0.plannedTargets.distanceKm }.reduce(0, +)
            return PlanWeek(
                start: start,
                title: Self.weekTitle(start: start, thisWeek: thisWeek, calendar: calendar),
                items: weekItems,
                doneCount: prescribed.filter { $0.status == .done || $0.status == .partial }.count,
                plannedCount: prescribed.count,
                runKm: weekItems.compactMap { $0.executed?.distanceKm }.reduce(0, +),
                plannedKm: plannedKm > 0 ? plannedKm : nil
            )
        }
    }

    private static func weekTitle(start: Date, thisWeek: Date?, calendar: Calendar) -> String {
        if let thisWeek {
            if start == thisWeek { return String(localized: "Esta semana") }
            if let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: thisWeek), start == previous {
                return String(localized: "Semana passada")
            }
        }
        let end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        let formatter = DateIntervalFormatter()
        formatter.locale = .current
        formatter.dateTemplate = "dMMM"
        return formatter.string(from: start, to: end)
    }

    private var buildHistoryEntries: [RunHistoryEntry] {
        let healthRuns = viewModel.allKnownRuns
        guard showsPlanTab else {
            return healthRuns.map { .health($0) }
        }

        let localEntries = runStore.sortedSessions
            .filter { $0.status == "completed" && $0.sportType == "running" }
            .filter { !isDuplicateLocalSession($0, healthRuns: healthRuns) }
            .map { RunHistoryEntry.local($0) }

        return (healthRuns.map { .health($0) } + localEntries)
            .sorted { $0.startDate > $1.startDate }
    }

    private var linkedHealthKitUUIDs: [String] {
        let workoutUUIDs = planVM.allWorkouts.compactMap { healthKitUUID(for: $0) }
        let localUUIDs = runStore.sessions.compactMap(\.healthKitWorkoutUUID)
        return Array(Set(workoutUUIDs + localUUIDs))
    }

    private func healthKitUUID(for workout: WorkoutModel) -> String? {
        workout.appleHealthWorkoutUUID
            ?? RunWorkoutLinkStore.shared.healthKitUUID(forAthlyWorkoutId: workout.id)
    }

    private func localSession(for workout: WorkoutModel) -> RunSession? {
        localByWorkout[workout.id]
    }

    private func isDuplicateLocalSession(_ session: RunSession, healthRuns: [HealthKitRunItem]) -> Bool {
        HealthKitRunMatch.isDuplicate(session: session, healthRuns: healthRuns)
    }

    private func loadData(force: Bool = true) async {
        if showsPlanTab {
            async let planLoad: Void = planVM.loadData(force: force)
            async let healthLoad: Void = viewModel.loadWorkouts(force: force)
            _ = await (planLoad, healthLoad)
            await viewModel.ensureRunItems(workoutUUIDs: linkedHealthKitUUIDs)
        } else {
            await viewModel.loadWorkouts(force: force)
        }
    }

    private func refreshData() async {
        await loadData()
    }

    private var emptyContent: some View {
        VStack(spacing: 12) {
            Image(systemName: "figure.run")
                .font(.system(size: 48))
                .foregroundStyle(AthlyTheme.Color.text3)
            Text("Nenhuma corrida encontrada")
                .font(AthlyTheme.Typography.semibold(17))
                .foregroundStyle(AthlyTheme.Color.text1)
            Text("Nao ha corridas no Apple Health neste dispositivo. No simulador pode nao haver dados.")
                .font(AthlyTheme.Typography.body(15))
                .foregroundStyle(AthlyTheme.Color.text2)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyPrescribedContent: some View {
        VStack(spacing: 12) {
            Image(systemName: "list.clipboard")
                .font(.system(size: 48))
                .foregroundStyle(AthlyTheme.Color.text3)
            Text("Nenhum treino do plano para comparar")
                .font(AthlyTheme.Typography.semibold(17))
                .foregroundStyle(AthlyTheme.Color.text1)
            Text("Quando um treino do plano passar, ele aparece aqui com o que foi prescrito ao lado do que você correu.")
                .font(AthlyTheme.Typography.body(15))
                .foregroundStyle(AthlyTheme.Color.text2)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var healthUnavailableContent: some View {
        VStack(spacing: AthlyTheme.Space.s5) {
            Image(systemName: "heart.slash")
                .font(.system(size: 48))
                .foregroundStyle(AthlyTheme.Color.text3)
            Text("Apple Health indisponivel")
                .font(AthlyTheme.Typography.heading(18))
                .foregroundStyle(AthlyTheme.Color.text1)
            Text("O Health nao esta disponivel neste dispositivo (por exemplo, no simulador). Use um iPhone fisico para testar.")
                .font(AthlyTheme.Typography.body(14))
                .foregroundStyle(AthlyTheme.Color.text2)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Button("Tentar novamente") {
                viewModel.retry()
            }
            .buttonStyle(AthlyGradientButtonStyle())
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorContent(message: String) -> some View {
        VStack(spacing: AthlyTheme.Space.s5) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(AthlyTheme.Color.warn)
            Text("Erro ao carregar")
                .font(AthlyTheme.Typography.heading(18))
                .foregroundStyle(AthlyTheme.Color.text1)
            Text(message)
                .font(AthlyTheme.Typography.body(14))
                .foregroundStyle(AthlyTheme.Color.text2)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Button("Tentar novamente") {
                viewModel.retry()
            }
            .buttonStyle(AthlyGradientButtonStyle())
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    #if DEBUG
    private func debugDiagnosticBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform.path.ecg")
                .foregroundStyle(AthlyTheme.Color.primary)
            Text(message)
                .font(AthlyTheme.Typography.body(12))
                .foregroundStyle(AthlyTheme.Color.text1)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(AthlyTheme.Color.surface.opacity(0.96))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
        )
    }
    #endif
}

// MARK: - History rows

/// The one row anatomy for both History tabs: what and when on the left, the number that
/// matters on the right. Everything else lives on the detail screen.
struct HistoryRow<Subtitle: View, Trailing: View>: View {
    let title: String
    @ViewBuilder let subtitle: () -> Subtitle
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: AthlyTheme.Space.s3) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(AthlyTheme.Typography.semibold(16))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                subtitle()
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.text3)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 3) {
                trailing()
            }
            .layoutPriority(1)

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AthlyTheme.Color.text3)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.vertical, 14)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Rows share one surface; the pressed row lifts one tone instead of the whole group.
struct HistoryRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? AthlyTheme.Color.card : Color.clear)
            .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dFast), value: configuration.isPressed)
    }
}

/// A week's rows on one surface, separated by inset hairlines.
struct HistoryGroup<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                row(item)
                if index < items.count - 1 { RunDetailDivider() }
            }
        }
        .athlyCard()
    }
}

/// History › Plano: the workout, its day and outcome, and the one comparison that matters.
struct PlanHistoryRow: View {
    let workout: WorkoutModel
    let outcome: PlanOutcome
    let executed: ExecutedRunValues?
    let needsRunData: Bool

    var body: some View {
        HistoryRow(title: workout.title) {
            Text(HistoryRowFormat.day(workout.parsedDate)) + Text(" · ") +
                Text(outcome.label).foregroundColor(outcome.color)
        } trailing: {
            trailing
        }
    }

    /// Distance when the plan set one, else time; the run's value over the plan's, then Δ.
    @ViewBuilder
    private var trailing: some View {
        let rows = PlanVsRunMetric.rows(planned: workout.plannedTargets, executed: executed)
        let primary = rows.first { $0.kind == .distance && $0.planned != "—" }
            ?? rows.first { $0.kind == .time && $0.planned != "—" }

        if needsRunData && executed == nil {
            Label("Adicionar dados", systemImage: "doc.badge.plus")
                .font(AthlyTheme.Typography.semibold(13))
                .foregroundStyle(AthlyTheme.Color.primaryInk)
        } else if let primary {
            let unit = primary.kind == .distance ? " km" : ""
            if primary.executed == "—" {
                Text(primary.planned + unit)
                    .font(AthlyTheme.Typography.mono(14))
                    .foregroundStyle(AthlyTheme.Color.text3)
            } else {
                (Text(primary.executed).foregroundColor(AthlyTheme.Color.text1)
                    + Text(" / \(primary.planned)\(unit)").foregroundColor(AthlyTheme.Color.text3))
                    .font(AthlyTheme.Typography.mono(14))
                if let delta = primary.delta {
                    Text(delta)
                        .font(AthlyTheme.Typography.mono(12))
                        .foregroundStyle(primary.onTarget == true ? AthlyTheme.Color.success : AthlyTheme.Color.warn)
                }
            }
        } else if let executed {
            Text("\(PlanVsRunMetric.km(executed.distanceKm)) km")
                .font(AthlyTheme.Typography.mono(14))
                .foregroundStyle(AthlyTheme.Color.text1)
            Text(PlanVsRunMetric.clock(executed.durationSeconds))
                .font(AthlyTheme.Typography.mono(12))
                .foregroundStyle(AthlyTheme.Color.text3)
        }
    }
}

/// History › Corridas: the day, the time and source, the distance and pace.
struct RunHistoryRow: View {
    let startDate: Date
    let executed: ExecutedRunValues
    let source: String
    /// Shown in place of the source when the run still needs attention (e.g. Apple Health pending).
    var status: (text: String, color: Color)? = nil

    var body: some View {
        HistoryRow(title: HistoryRowFormat.day(startDate)) {
            Text(startDate.formatted(date: .omitted, time: .shortened)) + Text(" · ") +
                (status.map { Text($0.text).foregroundColor($0.color) } ?? Text(source))
        } trailing: {
            Text("\(PlanVsRunMetric.km(executed.distanceKm)) km")
                .font(AthlyTheme.Typography.mono(14))
                .foregroundStyle(AthlyTheme.Color.text1)
            Text("\(RunSummaryFormatting.pace(executed.paceSecPerKm)) /km")
                .font(AthlyTheme.Typography.mono(12))
                .foregroundStyle(AthlyTheme.Color.text3)
        }
    }
}

enum HistoryRowFormat {
    /// "qui., 11 de dez." — "Hoje" / "Ontem" when recent.
    static func day(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return String(localized: "Hoje") }
        if calendar.isDateInYesterday(date) { return String(localized: "Ontem") }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
}

extension RunSession {
    /// The sync state worth flagging in a list row; nil when the run is fine where it is.
    var historyStatus: (text: String, color: Color)? {
        switch healthKitSyncStatus {
        case .failed: return (String(localized: "Pendente Apple Health"), AthlyTheme.Color.warn)
        case .pending: return (String(localized: "Sincronizando"), AthlyTheme.Color.text2)
        default: return nil
        }
    }
}

// MARK: - Plano vs feito

/// What the runner actually did, normalized from any source (Apple Health, Athly tracker, or the
/// actuals saved on the workout).
struct ExecutedRunValues: Equatable {
    let distanceKm: Double
    let durationSeconds: Double
    let paceSecPerKm: Double

    init(distanceKm: Double, durationSeconds: Double, paceSecPerKm: Double? = nil) {
        self.distanceKm = distanceKm
        self.durationSeconds = durationSeconds
        if let paceSecPerKm, paceSecPerKm > 0, paceSecPerKm.isFinite {
            self.paceSecPerKm = paceSecPerKm
        } else {
            self.paceSecPerKm = distanceKm > 0 ? durationSeconds / distanceKm : 0
        }
    }

    init(_ run: HealthKitRunItem) {
        self.init(distanceKm: run.distanceKm, durationSeconds: run.durationSeconds, paceSecPerKm: run.averagePaceSecondsPerKm)
    }

    init(_ session: RunSession) {
        self.init(distanceKm: session.distanceMeters / 1000, durationSeconds: session.durationSeconds, paceSecPerKm: session.averagePaceSecondsPerKm)
    }

    /// Actuals stored on the workout itself (manual completion without a linked run).
    init?(savedOn workout: WorkoutModel) {
        guard let meters = workout.actualDistanceMeters, meters > 0 else { return nil }
        self.init(distanceKm: meters / 1000, durationSeconds: workout.actualDurationSeconds ?? 0)
    }
}

/// One metric compared: the plan's value, the run's value and how far apart they are.
struct PlanVsRunMetric: Identifiable {
    enum Kind { case distance, time, pace }

    let kind: Kind
    let planned: String
    let executed: String
    let delta: String?
    /// nil when there is nothing to judge (no plan value or no run value).
    let onTarget: Bool?

    var id: Kind { kind }

    /// Distance and time pass within 5%, pace within 5% of the slower bound: the same tolerance
    /// `WorkoutObjectiveValidator` uses to decide a goal attempt.
    static let tolerance = 0.05

    static func rows(planned: PlannedTargets, executed: ExecutedRunValues?) -> [PlanVsRunMetric] {
        [distance(planned.distanceKm, executed?.distanceKm),
         time(planned.durationSeconds, executed?.durationSeconds),
         pace(planned.paceMin, planned.paceMax, executed?.paceSecPerKm)]
    }

    private static func distance(_ plan: Double?, _ run: Double?) -> PlanVsRunMetric {
        let planText = plan.map(km) ?? "—"
        let runText = run.flatMap { $0 > 0 ? km($0) : nil } ?? "—"
        guard let plan, plan > 0, let run, run > 0 else {
            return PlanVsRunMetric(kind: .distance, planned: planText, executed: runText, delta: nil, onTarget: nil)
        }
        let ratio = (run - plan) / plan
        let percent = Int((ratio * 100).rounded())
        return PlanVsRunMetric(
            kind: .distance, planned: planText, executed: runText,
            delta: percent == 0 ? "0%" : "\(percent > 0 ? "+" : "−")\(abs(percent))%",
            onTarget: abs(ratio) <= tolerance
        )
    }

    private static func time(_ plan: Double?, _ run: Double?) -> PlanVsRunMetric {
        let planText = plan.map(clock) ?? "—"
        let runText = run.flatMap { $0 > 0 ? clock($0) : nil } ?? "—"
        guard let plan, plan > 0, let run, run > 0 else {
            return PlanVsRunMetric(kind: .time, planned: planText, executed: runText, delta: nil, onTarget: nil)
        }
        let diff = run - plan
        let delta = abs(diff) < 30 ? "0:00" : "\(diff > 0 ? "+" : "−")\(clock(abs(diff)))"
        return PlanVsRunMetric(kind: .time, planned: planText, executed: runText, delta: delta, onTarget: abs(diff) / plan <= tolerance)
    }

    private static func pace(_ lo: Double?, _ hi: Double?, _ run: Double?) -> PlanVsRunMetric {
        let planText: String = {
            guard let lo, let hi else { return "—" }
            return lo == hi ? RunSummaryFormatting.pace(lo) : "\(RunSummaryFormatting.pace(lo))–\(RunSummaryFormatting.pace(hi))"
        }()
        let runText = run.flatMap { $0 > 0 ? RunSummaryFormatting.pace($0) : nil } ?? "—"
        guard let lo, let hi, let run, run > 0, run.isFinite else {
            return PlanVsRunMetric(kind: .pace, planned: planText, executed: runText, delta: nil, onTarget: nil)
        }
        // Positive = slower than the plan. Inside the range counts as zero.
        let diff: Double = run > hi ? run - hi : (run < lo ? run - lo : 0)
        let seconds = Int(diff.rounded())
        let delta = abs(seconds) < 3 ? String(localized: "no alvo") : "\(seconds > 0 ? "+" : "−")\(abs(seconds))s"
        return PlanVsRunMetric(kind: .pace, planned: planText, executed: runText, delta: delta, onTarget: abs(diff) <= hi * tolerance)
    }

    /// One decimal, locale-aware ("12,0" in pt-BR), so planned and run distances line up.
    static func km(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }

    var isEmpty: Bool { planned == "—" && executed == "—" }

    /// "48:30", or "1:05:00" from one hour.
    static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

/// The compared table: one row per metric, columns Plano · Feito · Δ, every number in JetBrains Mono.
struct PlanVsRunTable: View {
    let planned: PlannedTargets
    let executed: ExecutedRunValues?

    private static let planWidth: CGFloat = 80
    private static let runWidth: CGFloat = 62
    private static let deltaWidth: CGFloat = 58

    private var rows: [PlanVsRunMetric] {
        PlanVsRunMetric.rows(planned: planned, executed: executed).filter { !$0.isEmpty }
    }

    var body: some View {
        if !rows.isEmpty { table }
    }

    private var table: some View {
        VStack(spacing: 0) {
            HStack(spacing: AthlyTheme.Space.s2) {
                Spacer(minLength: 0)
                columnHeader("Plano", width: Self.planWidth)
                columnHeader("Feito", width: Self.runWidth)
                columnHeader("Δ", width: Self.deltaWidth)
            }
            .padding(.bottom, 6)
            .accessibilityHidden(true)

            ForEach(rows) { row in
                metricRow(row)
            }
        }
    }

    private func columnHeader(_ text: LocalizedStringKey, width: CGFloat) -> some View {
        Text(text)
            .font(AthlyTheme.Typography.mono(11))
            .foregroundStyle(AthlyTheme.Color.text3)
            .frame(width: width, alignment: .trailing)
    }

    private func metricRow(_ row: PlanVsRunMetric) -> some View {
        HStack(spacing: AthlyTheme.Space.s2) {
            HStack(spacing: 4) {
                Text(label(row.kind))
                    .foregroundStyle(AthlyTheme.Color.text2)
                if let unit = unit(row.kind) {
                    Text(unit).foregroundStyle(AthlyTheme.Color.text3)
                }
            }
            .font(AthlyTheme.Typography.body(13))
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)

            value(row.planned, color: AthlyTheme.Color.text2, width: Self.planWidth)
            value(row.executed, color: AthlyTheme.Color.text1, width: Self.runWidth)
            value(row.delta ?? "", color: deltaColor(row), width: Self.deltaWidth)
        }
        .frame(minHeight: 30)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label(row.kind)))
        .accessibilityValue(accessibilityValue(row))
    }

    private func value(_ text: String, color: Color, width: CGFloat) -> some View {
        Text(text)
            .font(AthlyTheme.Typography.mono(13))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(width: width, alignment: .trailing)
    }

    private func deltaColor(_ row: PlanVsRunMetric) -> Color {
        switch row.onTarget {
        case true?: return AthlyTheme.Color.success
        case false?: return AthlyTheme.Color.warn
        case nil: return AthlyTheme.Color.text3
        }
    }

    private func label(_ kind: PlanVsRunMetric.Kind) -> LocalizedStringKey {
        switch kind {
        case .distance: return "Distância"
        case .time: return "Tempo"
        case .pace: return "Pace"
        }
    }

    private func unit(_ kind: PlanVsRunMetric.Kind) -> String? {
        switch kind {
        case .distance: return "km"
        case .time: return nil
        case .pace: return "/km"
        }
    }

    private func accessibilityValue(_ row: PlanVsRunMetric) -> String {
        var parts = [String(localized: "plano \(row.planned)"), String(localized: "feito \(row.executed)")]
        if let delta = row.delta { parts.append(delta) }
        return parts.joined(separator: ", ")
    }
}

/// How a prescribed workout ended up, for the History's plan tab.
enum PlanOutcome {
    case done, partial, skipped, missed

    var label: String {
        switch self {
        case .done: return String(localized: "Concluído")
        case .partial: return String(localized: "Parcial")
        case .skipped: return String(localized: "Pulado")
        case .missed: return String(localized: "Não feito")
        }
    }

    var color: Color {
        switch self {
        case .done: return AthlyTheme.Color.success
        case .partial: return AthlyTheme.Color.warn
        case .skipped: return AthlyTheme.Color.dangerInk
        case .missed: return AthlyTheme.Color.text2
        }
    }
}

/// A week heading with its totals, set on the page above the week's rows.
struct HistoryWeekHeader: View {
    let title: String
    let stats: [(label: LocalizedStringKey, value: String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AthlyTheme.Typography.heading(18))
                .foregroundStyle(AthlyTheme.Color.text1)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: AthlyTheme.Space.s4) {
                ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
                    HStack(spacing: 5) {
                        Text(stat.label)
                            .font(AthlyTheme.Typography.body(12))
                            .foregroundStyle(AthlyTheme.Color.text3)
                        Text(stat.value)
                            .font(AthlyTheme.Typography.mono(12))
                            .foregroundStyle(AthlyTheme.Color.text2)
                    }
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AthlyTheme.Space.s1)
        .accessibilityElement(children: .combine)
    }
}

struct HealthKitRunsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            HealthKitRunsView()
        }
        .environmentObject(TrainingPlanViewModel())
        .environmentObject(RunStore())
    }
}
