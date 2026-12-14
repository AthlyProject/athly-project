import SwiftUI

struct DashboardView: View {
    @Environment(\.isAppTabActive) private var isTabActive
    @EnvironmentObject var planVM: TrainingPlanViewModel
    @EnvironmentObject var authVM: AuthViewModel
    @EnvironmentObject var runStore: RunStore
    @Binding var selectedTab: AppTab
    @Binding var pendingWorkout: WorkoutModel?
    var onOpenPlanCalendar: (() -> Void)? = nil

    @State private var workoutToComplete: WorkoutModel?

    private var recentRuns: [RunSession] { runStore.sortedSessions }

    /// Segunda a domingo, abreviados pelo idioma do aparelho ("Seg", "Mon", "Mo").
    private static var weekdayLabels: [String] {
        let symbols = Calendar.current.shortStandaloneWeekdaySymbols.map {
            $0.replacingOccurrences(of: ".", with: "").capitalized
        }
        return Array(symbols[1...] + symbols[..<1])
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AthlyTheme.Color.bg
                    .ignoresSafeArea()

                // Ambient glows (tokens v2)
                RadialGradient(
                    colors: [AthlyTheme.Color.primary.opacity(0.13), .clear],
                    center: .init(x: 0.0, y: 0.0),
                    startRadius: 0, endRadius: 220
                )
                .ignoresSafeArea()

                RadialGradient(
                    colors: [AthlyTheme.Color.violet.opacity(0.09), .clear],
                    center: .init(x: 1.0, y: 1.0),
                    startRadius: 0, endRadius: 200
                )
                .ignoresSafeArea()

                if planVM.isLoading {
                    ProgressView()
                        .tint(AthlyTheme.Color.primary)
                } else {
                    ScrollView {
                        VStack(spacing: AthlyTheme.Space.s3) {
                            greetingSection.modifier(DBGWidthProbe(name: "greeting"))

                            if let workout = planVM.todayWorkout {
                                todayCard(workout).modifier(DBGWidthProbe(name: "today"))
                            } else {
                                restDayCard.modifier(DBGWidthProbe(name: "rest"))
                            }

                            if !todayFreeRuns.isEmpty {
                                freeRunsCard
                            }

                            weeklyCard.modifier(DBGWidthProbe(name: "weekly"))

                            if let plan = planVM.trainingPlanResponse {
                                planCard(plan).modifier(DBGWidthProbe(name: "plan"))
                            }

                            if let insight = insightText {
                                insightCard(insight).modifier(DBGWidthProbe(name: "insight"))
                            }

                            GeneralProgressCard(
                                streak: planVM.currentStreak,
                                achievements: planVM.achievementCount
                            ).modifier(DBGWidthProbe(name: "progress"))
                        }
                        .padding(AthlyTheme.Space.s4)
                        .modifier(DBGWidthProbe(name: "stack"))
                    }
                    .athlyTabBarContentClearance()
                    .scrollContentBackground(.hidden)
                    .modifier(DBGScrollProbe())
                }
            }
            .navigationTitle("Athly")
            .toolbar(.hidden, for: .navigationBar)
            .task(id: isTabActive) {
                guard isTabActive else { return }
                await planVM.loadIfNeeded()
            }
            .sheet(item: $workoutToComplete) { workout in
                WorkoutCompletionSheet(
                    workout: workout,
                    onComplete: { selection, fallback in
                        let outcome = await planVM.completeWorkoutSelection(
                            workout,
                            selection: selection,
                            fallback: fallback,
                            runStore: runStore
                        )

                        return outcome
                    },
                    onDismiss: { workoutToComplete = nil }
                )
            }
        }
    }

    // MARK: - Greeting

    private var greetingSection: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(todayLongDate)
                    .font(AthlyTheme.Typography.body(14))
                    .foregroundStyle(AthlyTheme.Color.text2)
                Text("\(greetingPrefix), \(firstName)")
                    .font(AthlyTheme.Typography.heading(26))
                    .tracking(-0.4)
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            AthlyAvatar(name: authVM.userName, size: 44)
                .accessibilityHidden(true)
        }
        .padding(.top, AthlyTheme.Space.s2)
        .padding(.bottom, AthlyTheme.Space.s2)
    }

    private var firstName: String {
        let name = authVM.userName.split(separator: " ").first.map(String.init) ?? ""
        return name.isEmpty ? String(localized: "Atleta") : name
    }

    private var todayLongDate: String {
        // Só a primeira letra: `.capitalized` viraria "Domingo, 13 De Dez." em pt-BR.
        let text = Date().formatted(Date.FormatStyle().weekday(.wide).day().month(.abbreviated))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private var greetingPrefix: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 6..<12: return String(localized: "Bom dia")
        case 12..<18: return String(localized: "Boa tarde")
        default: return String(localized: "Boa noite")
        }
    }

    // MARK: - Today's Workout (hero)

    private func todayCard(_ workout: WorkoutModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Título (toque → detalhe) com largura total; dia e modalidade ficam abaixo, nunca acima.
            NavigationLink {
                WorkoutDetailView(
                    workout: workout,
                    onComplete: { workoutToComplete = workout },
                    onStart: { startWorkout($0) },
                    onUnlink: { await planVM.uncompleteWorkout(workout, runStore: runStore) }
                )
                .environmentObject(planVM)
            } label: {
                VStack(alignment: .leading, spacing: AthlyTheme.Space.s1) {
                    HStack(alignment: .top, spacing: AthlyTheme.Space.s3) {
                        Text(workout.title)
                            .font(AthlyTheme.Typography.heading(20))
                            .foregroundStyle(AthlyTheme.Color.text1)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AthlyTheme.Color.text3)
                            .padding(.top, 5)
                            .accessibilityHidden(true)
                    }
                    Text("Hoje · \(workout.sportType.label)")
                        .font(AthlyTheme.Typography.mono(12))
                        .textCase(.uppercase)
                        .kerning(0.5)
                        .foregroundStyle(AthlyTheme.Color.text2)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.bottom, AthlyTheme.Space.s5)

            // Stats
            HStack(spacing: 0) {
                todayStat(
                    value: workout.totalDurationMinutes.map(String.init) ?? "—",
                    label: "min"
                )
                statDivider
                todayStat(
                    value: workout.totalDistanceKm.map { LocalizedFormatting.formattedDistanceKm($0) } ?? "—",
                    label: "km"
                )
                statDivider
                todayStat(
                    value: workout.intensity.map { String(Int($0)) } ?? "—",
                    label: "intensidade",
                    color: workout.intensity.map(intensityColor) ?? AthlyTheme.Color.text1
                )
            }
            .padding(.bottom, AthlyTheme.Space.s4)

            // CTA
            if workout.status == .done {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                    Text("Treino concluído")
                }
                .font(AthlyTheme.Typography.semibold(16))
                .foregroundStyle(AthlyTheme.Color.success)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(AthlyTheme.Color.successSoft)
                .overlay(
                    RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                        .stroke(AthlyTheme.Color.successB, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
            } else {
                Button {
                    startWorkout(workout)
                } label: {
                    HStack(spacing: AthlyTheme.Space.s2) {
                        Text("Iniciar Treino")
                        Image(systemName: "arrow.right")
                            .font(.system(size: 14, weight: .bold))
                    }
                }
                .buttonStyle(AthlyPrimaryButtonStyle())
            }
        }
        .padding(AthlyTheme.Space.s4)
        .athlyCard()
    }

    private func todayStat(value: String, label: LocalizedStringKey, color: Color = AthlyTheme.Color.text1) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(AthlyTheme.Typography.mono(20))
                .foregroundStyle(color)
            Text(label)
                .font(AthlyTheme.Typography.label())
                .textCase(.uppercase)
                .kerning(0.5)
                .foregroundStyle(AthlyTheme.Color.text3)
        }
        .frame(maxWidth: .infinity)
    }

    private var statDivider: some View {
        Rectangle()
            .fill(AthlyTheme.Color.borderMid)
            .frame(width: 1, height: 36)
    }

    // MARK: - Rest Day

    private var restDayCard: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { selectedTab = .plan }
        } label: {
            HStack(spacing: AthlyTheme.Space.s3) {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(AthlyTheme.Color.text3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Dia de descanso")
                        .font(AthlyTheme.Typography.semibold(17))
                        .foregroundStyle(AthlyTheme.Color.text1)
                    Text("Aproveite para recuperar. Toque para ver seu plano.")
                        .font(AthlyTheme.Typography.body(14))
                        .foregroundStyle(AthlyTheme.Color.text2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AthlyTheme.Color.text3)
                    .accessibilityHidden(true)
            }
            .padding(AthlyTheme.Space.s4)
            .athlyCard()
        }
        .buttonStyle(.plain)
    }

    // MARK: - Free runs

    /// Corridas de hoje fora do plano ("Corrida livre" no relógio ou "Corri por conta própria").
    private var todayFreeRuns: [RunSession] {
        recentRuns.filter { $0.isFreeRun && Calendar.current.isDateInToday($0.startDate) }
    }

    private var freeRunsCard: some View {
        VStack(spacing: AthlyTheme.Space.s3) {
            ForEach(todayFreeRuns, id: \.id) { session in
                NavigationLink {
                    RunSessionDetailView(session: session)
                } label: {
                    freeRunRow(session)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(AthlyTheme.Space.s4)
        .athlyCard()
    }

    private func freeRunRow(_ session: RunSession) -> some View {
        HStack(spacing: AthlyTheme.Space.s3) {
            Image(systemName: "heart.fill")
                .font(.system(size: 14))
                .foregroundStyle(AthlyTheme.Color.warn)
                .frame(width: 32, height: 32)
                .background(AthlyTheme.Color.warnSoft)
                .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Corrida livre")
                    .font(AthlyTheme.Typography.semibold(15))
                    .foregroundStyle(AthlyTheme.Color.text1)
                Text(session.startDate.formatted(date: .omitted, time: .shortened))
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.text2)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(verbatim: "\(session.formattedDistance) km")
                    .font(AthlyTheme.Typography.mono(15))
                    .foregroundStyle(AthlyTheme.Color.text1)
                Text(verbatim: session.formattedDuration)
                    .font(AthlyTheme.Typography.mono(12))
                    .foregroundStyle(AthlyTheme.Color.text2)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AthlyTheme.Color.text3)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    // MARK: - Weekly progress

    private var weeklyCard: some View {
        Button {
            onOpenPlanCalendar?()
        } label: {
            VStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Esta semana")
                        .font(AthlyTheme.Typography.semibold(17))
                        .foregroundStyle(AthlyTheme.Color.text1)
                    Spacer()
                    Text("\(LocalizedFormatting.formattedDistanceKm(weekKm)) km")
                        .font(AthlyTheme.Typography.mono(15))
                        .foregroundStyle(AthlyTheme.Color.text2)
                }

                HStack(spacing: 4) {
                    ForEach(Array(weekDayStates.enumerated()), id: \.offset) { idx, state in
                        VStack(spacing: 4) {
                            weekDot(state)
                            Text(Self.weekdayLabels[idx])
                                .font(AthlyTheme.Typography.label())
                                .foregroundStyle(Calendar.current.isDateInToday(weekDays[idx])
                                    ? AthlyTheme.Color.primary : AthlyTheme.Color.text3)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(weekDays[idx].formatted(.dateTime.weekday(.wide))))
                        .accessibilityValue(Text(dayStateSpoken(state)))
                    }
                }

                HStack(spacing: AthlyTheme.Space.s2) {
                    weekChip(
                        value: "\(planVM.thisWeekCompleted)/\(planVM.thisWeekTotal)",
                        label: "Treinos"
                    )
                    weekChip(
                        value: planVM.lastAnalysis?.avgPace ?? "—",
                        label: "Pace méd."
                    )
                    trendChip
                }
            }
            .padding(AthlyTheme.Space.s4)
            .athlyCard()
        }
        .buttonStyle(.plain)
    }

    private enum DayState { case done, freeRun, today, rest, upcoming }

    /// Segunda a domingo da semana atual.
    private var weekDays: [Date] {
        var cal = Calendar.current
        cal.firstWeekday = 2
        guard let interval = cal.dateInterval(of: .weekOfYear, for: Date()) else { return [] }
        return (0..<7).map { offset in
            cal.date(byAdding: .day, value: offset, to: interval.start) ?? interval.start
        }
    }

    private var weekDayStates: [DayState] {
        let cal = Calendar.current
        let freeRunDays = Set(recentRuns.filter(\.isFreeRun).map { cal.startOfDay(for: $0.startDate) })
        return weekDays.map { day in
            let isToday = cal.isDateInToday(day)
            let dayWorkouts = planVM.workouts(on: day)
            let done = !dayWorkouts.isEmpty && dayWorkouts.allSatisfy { $0.status == .done }
            if done { return .done }
            if freeRunDays.contains(cal.startOfDay(for: day)) { return .freeRun }
            if isToday { return .today }
            if dayWorkouts.isEmpty { return .rest }
            return .upcoming
        }
    }

    private func dayStateSpoken(_ state: DayState) -> String {
        switch state {
        case .done: return String(localized: "Concluído")
        case .freeRun: return String(localized: "Corrida livre")
        case .today: return String(localized: "Hoje")
        case .rest: return String(localized: "Descanso")
        case .upcoming: return String(localized: "Planejado")
        }
    }

    @ViewBuilder
    private func weekDot(_ state: DayState) -> some View {
        switch state {
        case .done:
            ZStack {
                Circle().fill(AthlyTheme.Color.success)
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 24, height: 24)
        case .freeRun:
            ZStack {
                Circle().fill(AthlyTheme.Color.warn.opacity(0.18))
                Circle().stroke(AthlyTheme.Color.warn, lineWidth: 1)
                Image(systemName: "heart.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(AthlyTheme.Color.warn)
            }
            .frame(width: 24, height: 24)
        case .today:
            Circle()
                .fill(AthlyTheme.Color.primarySoft)
                .overlay(Circle().stroke(AthlyTheme.Color.primary, lineWidth: 1))
                .frame(width: 24, height: 24)
        case .rest:
            Circle()
                .stroke(style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                .foregroundStyle(AthlyTheme.Color.borderMid)
                .frame(width: 24, height: 24)
        case .upcoming:
            Circle()
                .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
                .frame(width: 24, height: 24)
        }
    }

    private func weekChip(value: String, label: LocalizedStringKey, color: Color = AthlyTheme.Color.text1) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(AthlyTheme.Typography.mono(15))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 20, alignment: .leading)
            Text(label)
                .font(AthlyTheme.Typography.label())
                .textCase(.uppercase)
                .kerning(0.4)
                .foregroundStyle(AthlyTheme.Color.text3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AthlyTheme.Space.s3)
        .padding(.vertical, AthlyTheme.Space.s2)
        .background(AthlyTheme.Color.card)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var weekKm: Double {
        var cal = Calendar.current
        cal.firstWeekday = 2
        return recentRuns
            .filter { cal.isDate($0.startDate, equalTo: Date(), toGranularity: .weekOfYear) }
            .reduce(0.0) { $0 + $1.distanceKm }
    }

    /// Mesmo desenho do `weekChip`, com a tendência como SF Symbol (nunca um glifo unicode).
    private var trendChip: some View {
        VStack(alignment: .leading, spacing: 2) {
            Group {
                if let symbol = evolutionSymbol {
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .bold))
                } else {
                    Text(verbatim: "—")
                        .font(AthlyTheme.Typography.mono(15))
                }
            }
            .foregroundStyle(evolutionColor)
            .frame(height: 20, alignment: .leading)
            Text("Evolução")
                .font(AthlyTheme.Typography.label())
                .textCase(.uppercase)
                .kerning(0.4)
                .foregroundStyle(AthlyTheme.Color.text3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AthlyTheme.Space.s3)
        .padding(.vertical, AthlyTheme.Space.s2)
        .background(AthlyTheme.Color.card)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Evolução"))
        .accessibilityValue(Text(evolutionSpoken))
    }

    private var evolutionSymbol: String? {
        switch planVM.lastAnalysis?.trend {
        case nil: return nil
        case "improving": return "arrow.up.right"
        case "declining": return "arrow.down.right"
        default: return "arrow.right"
        }
    }

    private var evolutionSpoken: String {
        switch planVM.lastAnalysis?.trend {
        case nil: return String(localized: "Sem dados")
        case "improving": return String(localized: "Melhorando")
        case "declining": return String(localized: "Em queda")
        default: return String(localized: "Estável")
        }
    }

    private var evolutionColor: Color {
        switch planVM.lastAnalysis?.trend {
        case "improving": return AthlyTheme.Color.success
        case "declining": return AthlyTheme.Color.dangerInk
        default: return AthlyTheme.Color.text2
        }
    }

    // MARK: - AI Insight

    private var insightText: String? {
        guard let insight = planVM.lastAnalysis?.fitnessInsights, !insight.isEmpty else { return nil }
        return insight
    }

    private func insightCard(_ text: String) -> some View {
        HStack(alignment: .top, spacing: AthlyTheme.Space.s3) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(AthlyTheme.Color.violetText)
                .frame(width: 32, height: 32)
                .background(AthlyTheme.Color.violetSoft)
                .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AthlyTheme.Space.s1) {
                Text("IA Athly")
                    .athlyLabelStyle(color: AthlyTheme.Color.violetText)
                Text(text)
                    .font(AthlyTheme.Typography.body(15))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(AthlyTheme.Space.s4)
        .athlyInsightCard()
    }

    // MARK: - Plan card

    private func planCard(_ plan: TrainingPlanResponse) -> some View {
        NavigationLink {
            TrainingPlanDetailView()
                .environmentObject(planVM)
        } label: {
            VStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
                HStack(alignment: .top, spacing: AthlyTheme.Space.s3) {
                    Text(plan.objective)
                        .font(AthlyTheme.Typography.semibold(17))
                        .foregroundStyle(AthlyTheme.Color.text1)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AthlyTheme.Color.text3)
                        .padding(.top, 3)
                        .accessibilityHidden(true)
                }

                HStack(spacing: AthlyTheme.Space.s2) {
                    if let status = plan.status {
                        let (label, color) = planStatusInfo(status)
                        // Mesmo desenho do StatusBadgeView (DESIGN.md › Badges).
                        Text(label)
                            .font(.custom("JetBrainsMono-SemiBold", size: 12))
                            .textCase(.uppercase)
                            .tracking(0.6)
                            .lineLimit(1)
                            .foregroundStyle(color)
                            .padding(.horizontal, AthlyTheme.Space.s3)
                            .frame(minHeight: 28)
                            .background(color.opacity(0.12))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(color.opacity(0.25), lineWidth: 1))
                    }
                    if !planVM.weeks.isEmpty {
                        Text(String(localized: "\(planVM.weeks.count) semanas"))
                            .font(AthlyTheme.Typography.mono(13))
                            .foregroundStyle(AthlyTheme.Color.text2)
                            .lineLimit(1)
                    }
                    Text(planVM.weeks.isEmpty
                         ? "Desde \(shortDate(plan.startDate))"
                         : "· desde \(shortDate(plan.startDate))")
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text3)
                        .lineLimit(1)
                }
            }
            .padding(AthlyTheme.Space.s4)
            .athlyCard()
        }
        .buttonStyle(.plain)
    }

    private func planStatusInfo(_ status: String) -> (String, Color) {
        switch status.uppercased() {
        case "ACTIVE":    return (String(localized: "Ativo"), AthlyTheme.Color.success)
        case "DRAFT":     return (String(localized: "Rascunho"), AthlyTheme.Color.text2)
        case "COMPLETED": return (String(localized: "Concluído"), AthlyTheme.Color.primary)
        case "CANCELLED": return (String(localized: "Cancelado"), AthlyTheme.Color.warn)
        case "LOCKED":    return (String(localized: "Bloqueado"), AthlyTheme.Color.warn)
        default:          return (status.capitalized, AthlyTheme.Color.text2)
        }
    }

    private func shortDate(_ iso: String) -> String {
        let inFmt = DateFormatter()
        inFmt.dateFormat = "yyyy-MM-dd"
        guard let date = inFmt.date(from: String(iso.prefix(10))) else { return iso }
        let outFmt = DateFormatter()
        outFmt.locale = .current
        outFmt.dateFormat = "d MMM"
        return outFmt.string(from: date)
    }

    // MARK: - Actions

    private func startWorkout(_ workout: WorkoutModel) {
        pendingWorkout = workout
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedTab = .run
        }
    }

    private func intensityColor(_ value: Double) -> Color {
        switch Int(value) {
        case 1...3: return AthlyTheme.Color.success
        case 4...6: return AthlyTheme.Color.warn
        default: return AthlyTheme.Color.dangerInk
        }
    }
}

// TEMP-STUB-HARNESS (remove before commit)
#if DEBUG
struct DBGScrollProbe: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: String.self) { g in
                "content=\(g.contentSize) container=\(g.containerSize) offset=\(g.contentOffset) insets=\(g.contentInsets)"
            } action: { _, v in NSLog("DBGPROBE %@", v) }
        } else { content }
    }
}

struct DBGWidthProbe: ViewModifier {
    let name: String
    func body(content: Content) -> some View {
        content.background(GeometryReader { g in
            SwiftUI.Color.clear.onAppear { NSLog("DBGPROBE %@ width=%.1f minX=%.1f", name, g.size.width, g.frame(in: .global).minX) }
        })
    }
}

struct DashboardStubHarness: View {
    @StateObject private var planVM = TrainingPlanViewModel()
    @StateObject private var authVM = AuthViewModel()
    @StateObject private var runStore = RunStore()
    @State private var tab: AppTab = .dashboard
    @State private var pending: WorkoutModel?
    @State private var ready = false
    let variant: String

    var body: some View {
        Group {
            if ready {
                DashboardView(selectedTab: $tab, pendingWorkout: $pending)
                    .environment(\.isAppTabActive, false)
                    .environmentObject(planVM).environmentObject(authVM).environmentObject(runStore)
            } else { SwiftUI.Color.black }
        }
        .preferredColorScheme(.dark)
        .onAppear { seed(); ready = true }
    }

    private func iso(_ offset: Int) -> String {
        let d = Calendar.current.date(byAdding: .day, value: offset, to: Date())!
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: d) + "T12:00:00.000Z"
    }

    private func seed() {
        authVM.userName = "Gabriel Ulbrich"
        func w(_ id: String, _ off: Int, _ title: String, _ status: String, _ int: Int) -> String {
            """
            {"id":"\(id)","date":"\(iso(off))","sportType":"running","title":"\(title)","description":null,
             "blocks":[{"type":"warmup","duration":10,"distance":1.5},{"type":"main","duration":25,"distance":5.2}],
             "segments":null,"status":"\(status)","trainingPlanId":"p","weeklyGoalId":null,"intensity":\(int),
             "isGoalAttempt":false,"actualDistanceMeters":null,"actualDurationSeconds":null,"stravaActivityId":null,"appleHealthWorkoutUUID":null}
            """
        }
        let items = [w("a", -2, "Rodagem leve", "done", 3), w("b", -1, "Intervalado 6x400m", "done", 7), w("t", 0, "Tempo run 5 km", "scheduled", 6)]
        planVM.allWorkouts = try! JSONDecoder().decode([WorkoutModel].self, from: Data(("[" + items.joined(separator: ",") + "]").utf8))
        planVM.refreshCalendar()
        planVM.achievementCount = 4
        let planJSON = """
        {"id":"p","startDate":"\(iso(-20))","objective":"Meia maratona em 1h55","targetDate":null,"sports":["running"],"autoGenerate":true,"status":"ACTIVE","createdAt":"x","updatedAt":"x"}
        """
        planVM.trainingPlanResponse = try! JSONDecoder().decode(TrainingPlanResponse.self, from: Data(planJSON.utf8))
        planVM.lastAnalysis = RunAnalysis(title: nil, runsAnalyzed: 5, period: "7d", avgDistanceKm: 6, avgPace: "5:42", avgHeartRate: nil, totalDistanceKm: 18, trend: "improving",
            fitnessInsights: "Seu pace médio caiu 8 s/km nas últimas duas semanas. Mantenha o longão leve no domingo para consolidar o ganho.")
    }
}
#endif
