import SwiftUI

/// Perfil do atleta (design v2): identidade, estatísticas de vida, meta ativa, dias de treino
/// e recordes pessoais. Atalho para integrações e acesso aos ajustes.
struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var runStore: RunStore
    @EnvironmentObject var planVM: TrainingPlanViewModel
    @Environment(\.isAppTabActive) private var isTabActive
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var heartRateZones = HeartRateZonesViewModel()
    @State private var isProfileVisible = false

    @State private var userProfile: UserProfile?
    @State private var selectedDays: Set<String> = []
    @State private var savedDays: Set<String> = []
    @State private var isSavingDays = false
    @State private var daysError: String?
    @State private var showDaysSaved = false
    @State private var showEditProfile = false
    @State private var suggestedMaximum: Int?
    @State private var records: [PersonalRecord] = []
    @State private var totalDistance = 0.0
    @State private var totalTime = 0.0
    @State private var totalElevation = 0.0
    @State private var recentDistance = 0.0
    @State private var statsKey: String?
    @State private var lastProfileLoaded: Date?

    private var allRuns: [RunSession] { runStore.sortedSessions }

    private struct Weekday {
        let key: String
        /// Já localizado ("Seg", "Mon", "Mo"…); a pílula usa só a primeira letra.
        let label: String
        /// Nome completo para o VoiceOver ("segunda-feira"); índice 0 = domingo, como `weekdaySymbols`.
        let index: Int
        var fullName: String {
            let symbols = Calendar.current.weekdaySymbols
            return symbols.indices.contains(index) ? symbols[index] : label
        }
    }

    private var weekdays: [Weekday] {
        [
            Weekday(key: "sunday",    label: String(localized: "Dom"), index: 0),
            Weekday(key: "monday",    label: String(localized: "Seg"), index: 1),
            Weekday(key: "tuesday",   label: String(localized: "Ter"), index: 2),
            Weekday(key: "wednesday", label: String(localized: "Qua"), index: 3),
            Weekday(key: "thursday",  label: String(localized: "Qui"), index: 4),
            Weekday(key: "friday",    label: String(localized: "Sex"), index: 5),
            Weekday(key: "saturday",  label: String(localized: "Sáb"), index: 6),
        ]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AthlyTheme.Color.bg
                    .ignoresSafeArea()

                RadialGradient(
                    colors: [AthlyTheme.Color.primary.opacity(0.13), .clear],
                    center: .init(x: 0.0, y: 0.0),
                    startRadius: 0, endRadius: 220
                )
                .ignoresSafeArea()

                RadialGradient(
                    colors: [AthlyTheme.Color.violet.opacity(0.10), .clear],
                    center: .init(x: 1.0, y: 0.0),
                    startRadius: 0, endRadius: 200
                )
                .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: AthlyTheme.Space.s6) {
                        identityHeader

                        lifetimeStats

                        if let goal = goalSnapshot {
                            section("Meta ativa") { goalCard(goal) }
                        }

                        section("Dias disponíveis para treinar") { trainingDaysSection }

                        IntegrationsShortcut()

                        if heartRateZones.zones?.shouldShowInProfile == true {
                            HeartRateZonesCard(model: heartRateZones) { suggestedMaximum = $0; showEditProfile = true }
                        }

                        if !records.isEmpty {
                            section("Recordes pessoais") { recordsList }
                        }
                    }
                    .padding(.horizontal, AthlyTheme.Space.s4)
                    .padding(.top, AthlyTheme.Space.s3)
                }
                .scrollContentBackground(.hidden)
                .athlyTabBarContentClearance()
            }
            .navigationTitle("Perfil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink {
                        SettingsView(userProfile: userProfile)
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(AthlyTheme.Color.text2)
                    }
                    .accessibilityLabel(Text("Ajustes"))
                }
            }
            .task(id: isTabActive) {
                guard isTabActive else { heartRateZones.cancel(); return }
                await runStore.loadIfNeeded()
                await loadProfile()
                await heartRateZones.refreshIfNeeded()
                await planVM.loadActiveGoalIfNeeded()
            }
            .onChange(of: scenePhase) { phase in
                // Returning from the HealthKit authorization sheet must not cancel its sync.
                if phase == .active, isTabActive, isProfileVisible, !heartRateZones.isLoading {
                    Task { await heartRateZones.refresh() }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .athlyHeartRateChanged)) { _ in
                Task { await loadProfile(); await heartRateZones.refresh(syncHealth: false) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .athlyAuthChanged)) { _ in
                heartRateZones.cancel(clear: true)
            }
            .onDisappear { isProfileVisible = false; heartRateZones.cancel() }
            .onAppear { isProfileVisible = true }
            .task(id: "\(isTabActive)-\(runStore.revision)-\(planVM.workoutsRevision)") {
                guard isTabActive else { return }
                let key = "\(runStore.revision)-\(Calendar.current.startOfDay(for: Date()))"
                guard statsKey != key else { return }
                let snapshots = runStore.sessions.map(RunSessionSnapshot.init)
                let revision = runStore.revision
                let cutoff = Calendar.current.date(byAdding: .day, value: -28, to: Date()) ?? Date()
                let result = await Task.detached(priority: .utility) {
                    let totals = snapshots.reduce(into: (distance: 0.0, duration: 0.0, elevation: 0.0, recent: 0.0)) { sum, run in
                        sum.distance += run.distanceMeters / 1000
                        sum.duration += run.durationSeconds
                        sum.elevation += run.elevationGainMeters
                        if run.startDate >= cutoff { sum.recent += run.distanceMeters / 1000 }
                    }
                    return (PersonalRecordCalculator.records(from: snapshots), totals)
                }.value
                guard !Task.isCancelled, revision == runStore.revision else { return }
                statsKey = key
                records = result.0
                totalDistance = result.1.distance
                totalTime = result.1.duration
                totalElevation = result.1.elevation
                recentDistance = result.1.recent
            }
            .sheet(isPresented: $showEditProfile, onDismiss: { suggestedMaximum = nil }) {
                EditProfileView(profile: userProfile, suggestedMaximum: suggestedMaximum) { updated in
                    applyProfile(updated)
                    Task { await heartRateZones.refresh(syncHealth: false) }
                }
            }
        }
    }

    // MARK: - Identidade

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
            AthlySectionHeading(title)
            content()
        }
    }

    private var identityHeader: some View {
        VStack(spacing: 0) {
            Button {
                showEditProfile = true
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    AthlyAvatar(name: displayName)

                    Image(systemName: "pencil")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AthlyTheme.Color.text1)
                        .frame(width: 26, height: 26)
                        .background(AthlyTheme.Color.card2)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(AthlyTheme.Color.bg, lineWidth: 2))
                        .offset(x: 2, y: 2)
                }
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Editar perfil"))

            Text(displayName)
                .font(AthlyTheme.Typography.heading(22))
                .foregroundStyle(AthlyTheme.Color.text1)
                .multilineTextAlignment(.center)
                .padding(.top, AthlyTheme.Space.s3)
                .accessibilityAddTraits(.isHeader)

            if let email = userProfile?.email {
                Text(email)
                    .font(AthlyTheme.Typography.body(14))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.top, 2)
            }

            if levelLabel != nil || goalChipLabel != nil {
                HStack(spacing: AthlyTheme.Space.s2) {
                    if let level = levelLabel {
                        AthlyChip(text: String(localized: "Nível · \(level)"))
                    }
                    if let goal = goalChipLabel {
                        AthlyChip(text: String(localized: "Meta · \(goal)"))
                    }
                }
                .padding(.top, AthlyTheme.Space.s3)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Estatísticas

    /// Distância total como leitura principal e os demais totais abaixo de uma hairline,
    /// no mesmo desenho de `RunHeadlineMetrics` do Histórico.
    private var lifetimeStats: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: AthlyTheme.Space.s1) {
                HStack(alignment: .firstTextBaseline, spacing: AthlyTheme.Space.s1) {
                    Text(LocalizedFormatting.formattedDistanceKm(totalDistance))
                        .font(AthlyTheme.Typography.mono(34))
                        .foregroundStyle(AthlyTheme.Color.text1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(verbatim: "km")
                        .font(AthlyTheme.Typography.mono(15))
                        .foregroundStyle(AthlyTheme.Color.text3)
                }
                Text("Distância total")
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.text3)
                Text(lastFourWeeksSummary)
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .padding(.top, AthlyTheme.Space.s2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AthlyTheme.Space.s4)
            .accessibilityElement(children: .combine)

            Rectangle().fill(AthlyTheme.Color.border).frame(height: 1)

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: AthlyTheme.Space.s3, alignment: .leading), count: 2),
                alignment: .leading,
                spacing: AthlyTheme.Space.s4
            ) {
                statCell(icon: "figure.run", value: "\(allRuns.count)", caption: String(localized: "Corridas"))
                statCell(icon: "clock", value: formatDuration(totalTime), caption: String(localized: "Tempo total"))
                statCell(icon: "speedometer", value: formatPace(averagePace), caption: String(localized: "Pace médio /km"))
                statCell(icon: "mountain.2", value: formatElevation(totalElevation), caption: String(localized: "Elevação total"))
            }
            .padding(AthlyTheme.Space.s4)
        }
        .athlyCard()
    }

    private func statCell(icon: String, value: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(AthlyTheme.Typography.mono(17))
                .foregroundStyle(AthlyTheme.Color.text1)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            HStack(alignment: .firstTextBaseline, spacing: AthlyTheme.Space.s1) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .accessibilityHidden(true)
                Text(caption)
                    .font(AthlyTheme.Typography.body(13))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(AthlyTheme.Color.text3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Meta ativa

    private struct GoalSnapshot {
        let title: String
        let subtitle: String
        let badge: (label: String, color: Color)?
        let weekText: String?
        let progress: Double?
    }

    private var goalSnapshot: GoalSnapshot? {
        let parsed = planVM.activeGoal?.parsedGoal
        let plan = planVM.trainingPlanResponse
        guard parsed != nil || plan != nil else { return nil }

        let title: String
        if let parsed {
            if let distance = parsed.targetDistance?.uppercased(), let time = parsed.targetTime, !time.isEmpty {
                title = "\(distance) · \(time)"
            } else if let event = parsed.eventName, !event.isEmpty {
                title = event
            } else if let distance = parsed.targetDistance?.uppercased(), !distance.isEmpty {
                title = distance
            } else {
                title = parsed.summary
            }
        } else {
            title = objectiveLabel(plan?.objective)
        }

        let weeks = planWeekProgress
        var subtitleParts: [String] = [objectiveLabel(plan?.objective)]
        if let weeks {
            subtitleParts.append(String(localized: "\(weeks.total) semanas"))
        }

        var badge: (String, Color)?
        if let verdict = planVM.activeGoal?.feasibility?.verdict {
            badge = Self.verdictInfo(verdict)
        }

        return GoalSnapshot(
            title: title,
            subtitle: subtitleParts.joined(separator: " · "),
            badge: badge,
            weekText: weeks.map { String(localized: "Semana \($0.current)/\($0.total)") },
            progress: weeks.map { Double($0.current) / Double(max($0.total, 1)) }
        )
    }

    private func goalCard(_ goal: GoalSnapshot) -> some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s4) {
            HStack(alignment: .top, spacing: AthlyTheme.Space.s3) {
                AthlyIconTile(systemImage: "target", tint: AthlyTheme.Color.violetText, background: AthlyTheme.Color.violetSoft, size: 36)

                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.title)
                        .font(AthlyTheme.Typography.semibold(16))
                        .foregroundStyle(AthlyTheme.Color.text1)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(goal.subtitle)
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: AthlyTheme.Space.s1)

                if let badge = goal.badge {
                    Text(badge.label)
                        .font(AthlyTheme.Typography.mono(11))
                        .textCase(.uppercase)
                        .foregroundStyle(badge.color)
                        .lineLimit(1)
                        .padding(.horizontal, AthlyTheme.Space.s2)
                        .frame(height: 22)
                        .background(badge.color.opacity(0.12))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(badge.color.opacity(0.25), lineWidth: 1))
                }
            }

            if let progress = goal.progress {
                VStack(alignment: .leading, spacing: AthlyTheme.Space.s2) {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(AthlyTheme.Color.card2)
                            Capsule()
                                .fill(AthlyTheme.Color.primary)
                                .frame(width: max(0, min(1, progress)) * proxy.size.width)
                        }
                    }
                    .frame(height: 6)

                    HStack {
                        if let weekText = goal.weekText {
                            Text(weekText)
                        }
                        Spacer()
                        Text(verbatim: "\(Int((progress * 100).rounded()))%")
                    }
                    .font(AthlyTheme.Typography.mono(12))
                    .foregroundStyle(AthlyTheme.Color.text3)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(goal.weekText ?? ""))
                .accessibilityValue(Text(verbatim: "\(Int((progress * 100).rounded()))%"))
            }
        }
        .padding(AthlyTheme.Space.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .athlyCard()
    }

    // MARK: - Dias de treino

    private var trainingDaysSection: some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
            HStack(spacing: 6) {
                ForEach(weekdays, id: \.key) { day in
                    dayToggleButton(day)
                }
            }
            .disabled(!isProfileLoaded || isSavingDays)
            .redacted(reason: isProfileLoaded ? [] : .placeholder)

            HStack(spacing: AthlyTheme.Space.s3) {
                Group {
                    if showDaysSaved {
                        Label {
                            Text("Dias de treino salvos!")
                        } icon: {
                            Image(systemName: "checkmark.circle.fill")
                        }
                        .foregroundStyle(AthlyTheme.Color.success)
                        .transition(.opacity)
                    } else {
                        Text(String(localized: "\(selectedDays.count) dia selecionado"))
                            .foregroundStyle(AthlyTheme.Color.text2)
                    }
                }
                .font(AthlyTheme.Typography.body(14))
                .frame(maxWidth: .infinity, alignment: .leading)

                if hasUnsavedDays {
                    Button {
                        Task { await saveDays() }
                    } label: {
                        ZStack {
                            Text("Salvar").opacity(isSavingDays ? 0 : 1)
                            if isSavingDays {
                                ProgressView().tint(AthlyTheme.Color.primary)
                            }
                        }
                        .font(AthlyTheme.Typography.semibold(15))
                        .foregroundStyle(AthlyTheme.Color.primary)
                        .padding(.horizontal, AthlyTheme.Space.s5)
                        .frame(minHeight: 44)
                        .background(AthlyTheme.Color.primarySoft)
                        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                                .stroke(AthlyTheme.Color.primaryB, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isSavingDays || selectedDays.isEmpty)
                    .opacity(selectedDays.isEmpty ? 0.5 : 1)
                    .transition(.opacity)
                }
            }
            .frame(minHeight: 44)
            .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dFast), value: hasUnsavedDays)

            if let daysError {
                Text(daysError)
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.dangerInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AthlyTheme.Space.s4)
        .athlyCard()
    }

    private func dayToggleButton(_ day: Weekday) -> some View {
        let isSelected = selectedDays.contains(day.key)
        return Button {
            withAnimation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dFast)) {
                if isSelected {
                    selectedDays.remove(day.key)
                } else {
                    selectedDays.insert(day.key)
                }
            }
            daysError = nil
            showDaysSaved = false
        } label: {
            Text(day.label)
                .font(AthlyTheme.Typography.semibold(13))
                .foregroundStyle(isSelected ? AthlyTheme.Color.primary : AthlyTheme.Color.text2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isSelected ? AthlyTheme.Color.primarySoft : AthlyTheme.Color.bgAlt)
                .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous)
                        .stroke(isSelected ? AthlyTheme.Color.primary : AthlyTheme.Color.borderMid, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(day.fullName))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Recordes

    private var recordsList: some View {
        VStack(spacing: 0) {
            ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                recordRow(record)
                if index < records.count - 1 {
                    AthlyRowDivider()
                }
            }
        }
        .athlyCard()
    }

    private func recordRow(_ record: PersonalRecord) -> some View {
        HStack(spacing: AthlyTheme.Space.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(record.label)
                    .font(AthlyTheme.Typography.semibold(15))
                    .foregroundStyle(AthlyTheme.Color.text1)
                Text(record.date.formatted(Date.FormatStyle().day().month(.abbreviated).year()))
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.text3)
            }

            Spacer(minLength: 0)

            Text(record.isEstimated ? "≈ " + record.formattedTime : record.formattedTime)
                .font(AthlyTheme.Typography.mono(17))
                .foregroundStyle(AthlyTheme.Color.text1)
                .accessibilityLabel(
                    record.isEstimated
                        ? Text("Tempo estimado: \(record.formattedTime)")
                        : Text(record.formattedTime)
                )
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.vertical, AthlyTheme.Space.s3)
        .frame(minHeight: 56)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Ações

    private func loadProfile() async {
        guard !hasUnsavedDays else { return }
        if let lastProfileLoaded, Date().timeIntervalSince(lastProfileLoaded) < 60 { return }
        let session = await APIClient.shared.heartRateSessionIdentifier
        do {
            let profile = try await APIClient.shared.getUserProfile()
            guard !Task.isCancelled, session == (await APIClient.shared.heartRateSessionIdentifier), !hasUnsavedDays else { return }
            applyProfile(profile)
        } catch {
            // Silencioso: as estatísticas continuam saindo do RunStore local.
        }
    }

    private func applyProfile(_ profile: UserProfile) {
        userProfile = profile
        lastProfileLoaded = Date()
        // Mantém o nome exibido no restante do app (ex.: saudação do Dashboard) em dia.
        authViewModel.updateDisplayName(profile.name)
        let days = Set(profile.availableDays ?? [])
        selectedDays = days
        savedDays = days
        if let weight = profile.weight {
            UserMetrics.weightKg = weight
        }
    }

    private func saveDays() async {
        isSavingDays = true
        daysError = nil
        showDaysSaved = false

        do {
            let request = UpdateProfileRequest(availableDays: Array(selectedDays))
            let updated = try await APIClient.shared.updateProfile(request)
            applyProfile(updated)
            withAnimation { showDaysSaved = true }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            withAnimation { showDaysSaved = false }
        } catch {
            daysError = error.localizedDescription
        }

        isSavingDays = false
    }


    // MARK: - Derivados

    private var hasUnsavedDays: Bool { selectedDays != savedDays }

    /// Os dias só ficam editáveis depois que o perfil chega: salvar antes disso apagaria os dias do servidor.
    private var isProfileLoaded: Bool { userProfile != nil }

    private var displayName: String {
        let name = userProfile?.name ?? authViewModel.userName
        return name.isEmpty ? String(localized: "Atleta") : name
    }

    private var levelLabel: String? {
        guard let raw = userProfile?.fitnessLevel else { return nil }
        switch raw {
        case "beginning":    return String(localized: "Começando")
        case "beginner":     return String(localized: "Iniciante")
        case "hobby":        return String(localized: "Hobby")
        case "intermediate": return String(localized: "Intermediário")
        case "advanced":     return String(localized: "Avançado")
        case "pro":          return String(localized: "Pro")
        default:             return nil
        }
    }

    private var goalChipLabel: String? {
        if let distance = planVM.activeGoal?.parsedGoal.targetDistance, !distance.isEmpty {
            return distance.uppercased()
        }
        if let event = planVM.activeGoal?.parsedGoal.eventName, !event.isEmpty {
            return event
        }
        return nil
    }

    private var planWeekProgress: (current: Int, total: Int)? {
        let weeks = planVM.weeks
        guard !weeks.isEmpty else { return nil }

        let today = Date()
        var current = weeks.count
        for (index, week) in weeks.enumerated() {
            guard let goal = week.weeklyGoal else { continue }
            if today >= goal.parsedStartDate && today <= goal.parsedEndDate {
                current = index + 1
                break
            }
        }

        var total = weeks.count
        if let plan = planVM.trainingPlanResponse,
           let start = Self.parseDate(plan.startDate),
           let target = Self.parseDate(plan.targetDate) {
            let weeksToTarget = Int((target.timeIntervalSince(start) / (7 * 24 * 3600)).rounded(.up))
            total = max(total, weeksToTarget)
        }

        return (min(current, total), max(total, 1))
    }

    private var averagePace: Double {
        guard totalDistance > 0 else { return 0 }
        return totalTime / totalDistance
    }

    private var lastFourWeeksSummary: String {
        let distance = recentDistance
        guard distance > 0 else {
            return String(localized: "Nenhuma corrida nas últimas 4 semanas")
        }
        let formatted = LocalizedFormatting.formattedDistanceKm(distance)
        return String(localized: "\(formatted) km nas últimas 4 semanas")
    }

    // MARK: - Formatação

    private func objectiveLabel(_ objective: String?) -> String {
        switch objective {
        case "personal": return String(localized: "Objetivo pessoal")
        case "fitness":  return String(localized: "Melhorar fitness")
        case let other?: return other
        case nil:        return String(localized: "Plano de treino")
        }
    }

    private static func verdictInfo(_ verdict: String) -> (String, Color)? {
        switch verdict {
        case "ready":       return (String(localized: "Pronto"), AthlyTheme.Color.success)
        case "feasible":    return (String(localized: "Viável"), AthlyTheme.Color.success)
        case "ambitious":   return (String(localized: "Ambicioso"), AthlyTheme.Color.warn)
        case "unrealistic": return (String(localized: "Inviável no prazo"), AthlyTheme.Color.dangerInk)
        default:            return nil
        }
    }

    private static func parseDate(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: String(raw.prefix(10)))
    }

    private func formatDuration(_ seconds: Double) -> String {
        let h = Int(seconds) / 3600
        let m = (Int(seconds) % 3600) / 60
        if h > 0 { return String(format: "%dh %02d", h, m) }
        return String(format: "%dmin", m)
    }

    private func formatPace(_ pace: Double) -> String {
        guard pace > 0, pace.isFinite else { return "--:--" }
        return String(format: "%d:%02d", Int(pace) / 60, Int(pace) % 60)
    }

    private func formatElevation(_ meters: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = .current
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        let value = formatter.string(from: NSNumber(value: meters)) ?? String(format: "%.0f", meters)
        return value + " m"
    }
}

