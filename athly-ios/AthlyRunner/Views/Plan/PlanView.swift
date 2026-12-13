import SwiftUI

struct PlanView: View {
    @Environment(\.isAppTabActive) private var isTabActive
    @EnvironmentObject var planVM: TrainingPlanViewModel
    @EnvironmentObject var entitlementManager: EntitlementManager
    @EnvironmentObject var runStore: RunStore
    @EnvironmentObject var authVM: AuthViewModel

    /// Inicia a corrida de um treino (passado pelo MainTabView: seta pendingWorkout + troca p/ aba Run).
    var onStartWorkout: ((WorkoutModel) -> Void)? = nil

    @State private var visibleWeekStart: Date = PlanView.weekStart(for: Date())
    @State private var showAssessment = false
    @State private var workoutToComplete: WorkoutModel?
    /// Treino concluído aguardando confirmação para ter a corrida desvinculada (menu de contexto).
    @State private var workoutToUnlink: WorkoutModel?
    /// Dia atualmente sob o cursor durante um drag de reagendamento (destaque visual).
    @State private var dropTargetDay: Date?

    private var calendar: Calendar {
        var cal = Calendar.current
        cal.firstWeekday = 2 // segunda-feira
        return cal
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AthlyTheme.Color.bg
                    .ignoresSafeArea()

                RadialGradient(
                    colors: [AthlyTheme.Color.violet.opacity(0.14), .clear],
                    center: .init(x: 0.0, y: 0.0),
                    startRadius: 0, endRadius: 220
                )
                .ignoresSafeArea()

                if planVM.isLoading {
                    ProgressView()
                        .tint(AthlyTheme.Color.primary)
                } else {
                    VStack(spacing: 0) {
                        if let days = entitlementManager.trialDaysRemaining, days > 0 {
                            trialBanner(days: days)
                                .padding(.horizontal, AthlyTheme.Space.s4)
                                .padding(.top, 8)
                        }

                        if planVM.isRescheduling {
                            HStack(spacing: AthlyTheme.Space.s2) {
                                ProgressView()
                                    .tint(AthlyTheme.Color.text2)
                                Text("Reagendando treino…")
                                    .font(AthlyTheme.Typography.medium(13))
                                    .foregroundStyle(AthlyTheme.Color.text2)
                            }
                            .padding(.vertical, AthlyTheme.Space.s2)
                            .accessibilityElement(children: .combine)
                        }

                        if let pending = planVM.pendingWeekGeneration, !planVM.isGeneratingInBackground {
                            Button(pending.buttonTitle) { planVM.presentWeekGenerationConfirmation() }
                                .buttonStyle(AthlyPrimaryButtonStyle())
                                .disabled(planVM.isResumingPlan || planVM.isConfirmingWeek)
                                .opacity(planVM.isResumingPlan || planVM.isConfirmingWeek ? 0.5 : 1)
                                .padding(.horizontal, AthlyTheme.Space.s4)
                                .padding(.top, AthlyTheme.Space.s2)
                        }

                        if planVM.trainingPlanResponse == nil {
                            if planVM.isGeneratingInBackground {
                                firstPlanGeneratingState
                            } else {
                                noGoalState
                            }
                        } else {
                            if planVM.isGeneratingInBackground {
                                PlanGeneratingBanner()
                                    .padding(.horizontal, AthlyTheme.Space.s4)
                                    .padding(.top, AthlyTheme.Space.s2)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                            planContent
                        }
                    }
                    .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dMed), value: planVM.isGeneratingInBackground)
                }
            }
            .navigationTitle("Plano")
            .toolbar(.hidden, for: .navigationBar)
            .task(id: isTabActive) {
                guard isTabActive else { return }
                await planVM.loadIfNeeded()
            }
            .fullScreenCover(isPresented: $showAssessment) {
                AssessmentView(userName: authVM.userName) {
                    authVM.markAssessmentCompleted()
                    showAssessment = false
                    // Objetivo já foi criado no backend; gera a primeira semana
                    // automaticamente (com dados do Apple Health) sem exigir toque manual.
                    Task { await planVM.generateNextWeekWithHealth() }
                }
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
            .alert("Desvincular corrida?", isPresented: unlinkAlertBinding, presenting: workoutToUnlink) { workout in
                Button("Cancelar", role: .cancel) { workoutToUnlink = nil }
                Button("Desvincular", role: .destructive) {
                    Task {
                        await planVM.uncompleteWorkout(workout, runStore: runStore)
                        workoutToUnlink = nil
                    }
                }
            } message: { _ in
                Text("O treino volta para agendado e você poderá assinalar outra corrida. As métricas e o feedback enviados serão apagados.")
            }
        }
    }

    private var unlinkAlertBinding: Binding<Bool> {
        Binding(
            get: { workoutToUnlink != nil },
            set: { if !$0 { workoutToUnlink = nil } }
        )
    }

    // MARK: - Plan content (week strip + day list)

    private var planContent: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                weekStrip(interactive: true) { day in
                    withAnimation(.easeInOut(duration: 0.25)) {
                        proxy.scrollTo(dayID(day), anchor: .top)
                    }
                }
                .padding(.horizontal, AthlyTheme.Space.s4)
                .padding(.top, 8)
                .padding(.bottom, 4)
                .background(AthlyTheme.Color.bg)

                ScrollView {
                    VStack(spacing: 12) {
                        dayList
                    }
                    .padding(.horizontal, AthlyTheme.Space.s4)
                    .padding(.top, 8)
                }
                .athlyTabBarContentClearance()
                .scrollContentBackground(.hidden)
            }
        }
    }

    // MARK: - Week strip

    private func weekStrip(interactive: Bool, onSelectDay: @escaping (Date) -> Void) -> some View {
        let onCurrentWeek = calendar.isDate(visibleWeekStart, equalTo: Date(), toGranularity: .weekOfYear)
        return VStack(spacing: AthlyTheme.Space.s3) {
            HStack(spacing: AthlyTheme.Space.s1) {
                Text(monthLabel)
                    .font(AthlyTheme.Typography.heading(20))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: AthlyTheme.Space.s2)

                // Hidden (not removed) on the current week so the controls never shift.
                Button {
                    withAnimation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dMed)) {
                        visibleWeekStart = Self.weekStart(for: Date())
                    }
                } label: {
                    Text("Hoje")
                        .font(AthlyTheme.Typography.semibold(13))
                        .foregroundStyle(AthlyTheme.Color.primaryInk)
                        .padding(.horizontal, AthlyTheme.Space.s3)
                        .frame(height: 32)
                        .background(AthlyTheme.Color.primarySoft)
                        .overlay(Capsule().stroke(AthlyTheme.Color.primaryB, lineWidth: 1))
                        .clipShape(Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(onCurrentWeek ? 0 : 1)
                .disabled(onCurrentWeek)
                .accessibilityHidden(onCurrentWeek)

                navButton(icon: "chevron.left", label: "Semana anterior") {
                    shiftWeek(by: -7)
                }
                navButton(icon: "chevron.right", label: "Próxima semana") {
                    shiftWeek(by: 7)
                }

                if interactive, planVM.trainingPlanResponse != nil {
                    NavigationLink {
                        TrainingPlanDetailView()
                            .environmentObject(planVM)
                    } label: {
                        controlChrome(icon: "list.bullet")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Plano completo"))
                }
            }

            HStack(spacing: 2) {
                ForEach(weekDays, id: \.self) { day in
                    dropTarget(day) {
                        Button { onSelectDay(day) } label: { weekCell(day) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func shiftWeek(by days: Int) {
        withAnimation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dMed)) {
            visibleWeekStart = calendar.date(byAdding: .day, value: days, to: visibleWeekStart) ?? visibleWeekStart
        }
    }

    /// 36 pt visible tile inside a 44 pt hit area.
    private func controlChrome(icon: String) -> some View {
        Image(systemName: icon)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(AthlyTheme.Color.text2)
            .frame(width: 36, height: 36)
            .background(AthlyTheme.Color.card)
            .overlay(
                RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous)
                    .stroke(AthlyTheme.Color.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private func navButton(icon: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            controlChrome(icon: icon)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }

    private func weekCell(_ day: Date) -> some View {
        let isToday = calendar.isDateInToday(day)
        let isPast = day < calendar.startOfDay(for: Date())
        let dayWorkouts = workouts(on: day)
        let done = !dayWorkouts.isEmpty && dayWorkouts.allSatisfy { $0.status == .done }
        let dotColor: Color = done
            ? AthlyTheme.Color.success
            : dayWorkouts.isEmpty ? .clear
            : (isToday ? AthlyTheme.Color.primary : AthlyTheme.Color.text3)

        return VStack(spacing: AthlyTheme.Space.s1) {
            Text(dayAbbr(day))
                .font(AthlyTheme.Typography.mono(11))
                .textCase(.uppercase)
                .foregroundStyle(isToday ? AthlyTheme.Color.primaryInk : AthlyTheme.Color.text3)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text("\(calendar.component(.day, from: day))")
                .font(AthlyTheme.Typography.mono(15))
                // `bg` on sky reads at ~7:1; white on sky would sit below 3:1.
                .foregroundStyle(isToday ? AthlyTheme.Color.bg : isPast ? AthlyTheme.Color.text3 : AthlyTheme.Color.text1)
                .frame(width: 34, height: 34)
                .background(
                    Circle()
                        .fill(isToday ? AthlyTheme.Color.primary : Color.clear)
                )

            Circle()
                .fill(dotColor)
                .frame(width: 5, height: 5)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.vertical, AthlyTheme.Space.s2)
        .background(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                .fill(isToday ? AthlyTheme.Color.card : Color.clear)
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(weekCellAccessibilityLabel(day, workouts: dayWorkouts, done: done)))
        .accessibilityAddTraits(isToday ? [.isSelected] : [])
    }

    private func weekCellAccessibilityLabel(_ day: Date, workouts: [WorkoutModel], done: Bool) -> String {
        let date = Self.accessibilityDateFormatter.string(from: day)
        if workouts.isEmpty { return "\(date), \(String(localized: "Descanso"))" }
        let titles = workouts.map(\.title).joined(separator: ", ")
        return done ? "\(date), \(titles), \(String(localized: "Concluído"))" : "\(date), \(titles)"
    }

    // MARK: - Day list

    private var dayList: some View {
        VStack(spacing: AthlyTheme.Space.s3) {
            ForEach(weekDays, id: \.self) { day in
                daySection(day)
                    .id(dayID(day))
            }
        }
    }

    private func daySection(_ day: Date) -> some View {
        let isToday = calendar.isDateInToday(day)
        let isPast = day < calendar.startOfDay(for: Date())
        let dayWorkouts = workouts(on: day)
        let allDone = !dayWorkouts.isEmpty && dayWorkouts.allSatisfy { $0.status == .done }
        return dropTarget(day) {
            VStack(alignment: .leading, spacing: AthlyTheme.Space.s2) {
                HStack(spacing: AthlyTheme.Space.s2) {
                    Text(dayHeaderLabel(day))
                        .font(AthlyTheme.Typography.semibold(14))
                        .foregroundStyle(
                            isToday ? AthlyTheme.Color.text1
                            : isPast ? AthlyTheme.Color.text3
                            : AthlyTheme.Color.text2
                        )
                        .accessibilityAddTraits(.isHeader)

                    if allDone {
                        tag("Concluído", color: AthlyTheme.Color.success,
                            bg: AthlyTheme.Color.successSoft, border: AthlyTheme.Color.successB)
                    } else if isToday {
                        tag("Hoje", color: AthlyTheme.Color.primaryInk,
                            bg: AthlyTheme.Color.primarySoft, border: AthlyTheme.Color.primaryB)
                    }

                    Spacer()
                }
                .padding(.horizontal, AthlyTheme.Space.s1)

                if dayWorkouts.isEmpty {
                    restSlot
                } else {
                    ForEach(dayWorkouts) { workout in
                        if workout.status == .scheduled && !planVM.isRescheduling {
                            workoutRow(workout)
                                .draggable(workout) {
                                    workoutCard(workout)
                                        .frame(width: 260)
                                }
                        } else {
                            workoutRow(workout)
                        }
                    }
                }
            }
            .padding(2)
        }
    }

    /// A lista e o calendário superior usam exatamente a mesma validação e área de drop.
    private func dropTarget<Content: View>(_ day: Date, @ViewBuilder content: () -> Content) -> some View {
        let available = !planVM.isRescheduling && workouts(on: day).isEmpty
        let targeted = available && dropTargetDay == day
        return content()
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous).fill(targeted ? AthlyTheme.Color.primarySoft : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous).stroke(targeted ? AthlyTheme.Color.primary : Color.clear, lineWidth: 1))
            .animation(.easeInOut(duration: 0.15), value: targeted)
            .dropDestination(for: WorkoutModel.self) { items, _ in
                dropTargetDay = nil
                guard !planVM.isRescheduling, items.count == 1, let dragged = items.first else { return false }
                let decision = planVM.rescheduleDecision(workoutID: dragged.id, day: day)
                guard decision == .allowed else {
                    if let message = decision.message { planVM.errorMessage = message }
                    return false
                }
                let dayString = Self.idFormatter.string(from: day)
                Task { await planVM.rescheduleWorkout(dragged, toDay: dayString) }
                return true
            } isTargeted: { targeted in
                if targeted && available { dropTargetDay = day }
                else if dropTargetDay == day { dropTargetDay = nil }
            }
    }

    @ViewBuilder
    private func workoutRow(_ workout: WorkoutModel) -> some View {
        if workout.status == .done || workout.status == .partial {
            workoutLink(workout)
                .contextMenu {
                    Button(role: .destructive) {
                        workoutToUnlink = workout
                    } label: {
                        Label("Desvincular corrida", systemImage: "xmark.circle")
                    }
                }
        } else {
            workoutLink(workout)
        }
    }

    private func workoutLink(_ workout: WorkoutModel) -> some View {
        return NavigationLink {
            WorkoutDetailView(
                workout: workout,
                onComplete: { workoutToComplete = workout },
                onStart: onStartWorkout,
                onSkip: { Task { await planVM.skipWorkout(workout) } },
                onUnlink: { await planVM.uncompleteWorkout(workout, runStore: runStore) }
            )
        } label: {
            workoutCard(workout)
        }
        .buttonStyle(.plain)
    }

    private func workoutCard(_ workout: WorkoutModel) -> some View {
        let isDone = workout.status == .done
        // Done rows recede through tone, not opacity, so their text keeps its contrast.
        let accent = isDone ? AthlyTheme.Color.text3 : workout.accentColor
        return HStack(spacing: AthlyTheme.Space.s3) {
                Image(systemName: workout.sportType.sfSymbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(accent)
                    .frame(width: 44, height: 44)
                    .background(accent.opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                            .stroke(accent.opacity(0.22), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(workout.title)
                        .font(AthlyTheme.Typography.semibold(15))
                        .foregroundStyle(isDone ? AthlyTheme.Color.text2 : AthlyTheme.Color.text1)
                        .lineLimit(2)

                    HStack(spacing: AthlyTheme.Space.s2) {
                        Text(LocalizedStringKey(workout.sportType.label))
                            .font(AthlyTheme.Typography.medium(13))
                        if let minutes = workout.totalDurationMinutes {
                            Circle()
                                .fill(AthlyTheme.Color.text3)
                                .frame(width: 3, height: 3)
                                .accessibilityHidden(true)
                            Text("\(minutes) min")
                                .font(AthlyTheme.Typography.mono(12))
                        }
                    }
                    .foregroundStyle(AthlyTheme.Color.text3)
                }

                Spacer(minLength: AthlyTheme.Space.s1)

                Image(systemName: isDone ? "checkmark.circle.fill" : "chevron.right")
                    .font(.system(size: isDone ? 18 : 13, weight: .semibold))
                    .foregroundStyle(isDone ? AthlyTheme.Color.success : AthlyTheme.Color.text3)
                    .accessibilityLabel(Text("Concluído"))
                    .accessibilityHidden(!isDone)
            }
            .padding(AthlyTheme.Space.s3)
            .frame(minHeight: 68)
            .background(isDone ? AthlyTheme.Color.surface : AthlyTheme.Color.card)
            .overlay(
                RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                    .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
            .accessibilityElement(children: .combine)
    }

    private var restSlot: some View {
        HStack(spacing: AthlyTheme.Space.s2) {
            Image(systemName: "moon.zzz")
                .font(.system(size: 14))
            Text("Descanso")
                .font(AthlyTheme.Typography.medium(14))
        }
        .foregroundStyle(AthlyTheme.Color.text3)
        .frame(maxWidth: .infinity)
        .frame(height: 48)
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .foregroundStyle(AthlyTheme.Color.borderMid)
        )
        .accessibilityElement(children: .combine)
    }


    // MARK: - First plan generating (no plan yet)

    /// The first week is on its way: the screen keeps its shape (dimmed strip) and says why it is empty,
    /// instead of a banner over a blank page.
    private var firstPlanGeneratingState: some View {
        VStack(spacing: 0) {
            weekStrip(interactive: false) { _ in }
                .padding(.horizontal, AthlyTheme.Space.s4)
                .padding(.top, AthlyTheme.Space.s2)
                .opacity(0.4)
                .disabled(true)
                .accessibilityHidden(true)

            Spacer()

            VStack(spacing: 0) {
                PlanGeneratingMark(size: 72)
                    .padding(.bottom, AthlyTheme.Space.s5)

                Text("Seu treino está sendo preparado")
                    .font(AthlyTheme.Typography.heading(22))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, AthlyTheme.Space.s2)
                    .accessibilityAddTraits(.isHeader)

                Text("Isso pode levar até 3 minutos. Você será notificado quando estiver pronto.")
                    .font(AthlyTheme.Typography.body(15))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
            }
            .padding(.horizontal, AthlyTheme.Space.s5)

            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - No-goal state (S3)

    private var noGoalState: some View {
        VStack(spacing: 0) {
            weekStrip(interactive: false) { _ in }
                .padding(.horizontal, AthlyTheme.Space.s4)
                .padding(.top, AthlyTheme.Space.s2)
                .opacity(0.4)
                .disabled(true)
                .accessibilityHidden(true)

            Spacer()

            VStack(spacing: 0) {
                Image(systemName: "target")
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(AthlyTheme.Color.primaryInk)
                    .frame(width: 72, height: 72)
                    .background(AthlyTheme.Color.primarySoft)
                    .overlay(Circle().stroke(AthlyTheme.Color.primaryB, lineWidth: 1))
                    .clipShape(Circle())
                    .padding(.bottom, AthlyTheme.Space.s5)
                    .accessibilityHidden(true)

                Text("Sem meta definida")
                    .font(AthlyTheme.Typography.heading(22))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .padding(.bottom, AthlyTheme.Space.s2)
                    .accessibilityAddTraits(.isHeader)

                Text("Responda à avaliação para criarmos seu plano de treino personalizado com base no seu nível e objetivos.")
                    .font(AthlyTheme.Typography.body(15))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
                    .padding(.bottom, AthlyTheme.Space.s6)

                Button {
                    showAssessment = true
                } label: {
                    HStack(spacing: AthlyTheme.Space.s2) {
                        Text("Fazer Avaliação")
                        Image(systemName: "arrow.right")
                            .font(.system(size: 14, weight: .bold))
                    }
                }
                .buttonStyle(AthlyPrimaryButtonStyle())
                .frame(maxWidth: 300)

                Text("Leva apenas 2 minutos")
                    .font(AthlyTheme.Typography.medium(13))
                    .foregroundStyle(AthlyTheme.Color.text3)
                    .padding(.top, AthlyTheme.Space.s3)
            }
            .padding(.horizontal, AthlyTheme.Space.s5)

            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Trial banner

    /// Informational, not an action: neutral surface so today's sky focal point stays the only one.
    private func trialBanner(days: Int) -> some View {
        HStack(spacing: AthlyTheme.Space.s2) {
            Image(systemName: "hourglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AthlyTheme.Color.text3)
                .accessibilityHidden(true)
            Text(days == 1
                 ? String(localized: "Último dia do seu período de teste")
                 : String(localized: "Período de teste: \(days) dias restantes"))
                .font(AthlyTheme.Typography.medium(14))
                .foregroundStyle(AthlyTheme.Color.text2)
            Spacer(minLength: 0)
        }
        .padding(.vertical, AthlyTheme.Space.s3)
        .padding(.horizontal, AthlyTheme.Space.s3)
        .background(AthlyTheme.Color.surface)
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Helpers

    /// Status pill beside a day header (DESIGN.md badge: mono 600 caps, 12% tint, 25% border).
    private func tag(_ text: LocalizedStringKey, color: Color, bg: Color, border: Color) -> some View {
        Text(text)
            .font(AthlyTheme.Typography.mono(11))
            .textCase(.uppercase)
            .tracking(11 * 0.06)
            .foregroundStyle(color)
            .padding(.horizontal, AthlyTheme.Space.s2)
            .frame(height: 20)
            .background(bg)
            .overlay(Capsule().stroke(border, lineWidth: 1))
            .clipShape(Capsule())
    }

    private var weekDays: [Date] {
        (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: visibleWeekStart) }
    }

    private func workouts(on day: Date) -> [WorkoutModel] {
        planVM.workouts(on: day)
    }

    private func dayID(_ day: Date) -> String {
        Self.idFormatter.string(from: day)
    }

    private func dayAbbr(_ day: Date) -> String {
        Self.weekdayFormatter.string(from: day)
    }

    private func dayHeaderLabel(_ day: Date) -> String {
        "\(dayAbbr(day)), \(calendar.component(.day, from: day)) \(Self.monthAbbrFormatter.string(from: day))"
    }

    private var monthLabel: String {
        Self.monthYearFormatter.string(from: visibleWeekStart).capitalized
    }

    static func weekStart(for date: Date) -> Date {
        var cal = Calendar.current
        cal.firstWeekday = 2
        return cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
    }

    private static let idFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = .current
        f.dateFormat = "EEE"
        return f
    }()

    private static let monthAbbrFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = .current
        f.dateFormat = "MMM"
        return f
    }()

    private static let accessibilityDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = .current
        f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return f
    }()

    private static let monthYearFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = .current
        f.dateFormat = "MMMM yyyy"
        return f
    }()
}

// MARK: - Plan generation (AI) components

/// The AI mark for a week being generated: violet (DESIGN.md reserves violet for AI) sparkles that
/// breathe while the work runs. Static under Reduce Motion.
struct PlanGeneratingMark: View {
    var size: CGFloat = 40
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false

    var body: some View {
        Image(systemName: "sparkles")
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(AthlyTheme.Color.violetText)
            .opacity(breathing ? 0.4 : 1)
            .frame(width: size, height: size)
            .background(AthlyTheme.Color.violetSoft)
            .overlay(Circle().stroke(AthlyTheme.Color.violetB, lineWidth: 1))
            .clipShape(Circle())
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                    breathing = true
                }
            }
    }
}

/// Shown above the week while the next week is generated and the current plan stays usable.
struct PlanGeneratingBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: AthlyTheme.Space.s3) {
            PlanGeneratingMark(size: 36)
            VStack(alignment: .leading, spacing: AthlyTheme.Space.s1) {
                Text("Seu treino está sendo preparado")
                    .font(AthlyTheme.Typography.semibold(15))
                    .foregroundStyle(AthlyTheme.Color.text1)
                Text("Isso pode levar até 3 minutos. Você será notificado quando estiver pronto.")
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(AthlyTheme.Space.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .athlyInsightCard()
        .accessibilityElement(children: .combine)
    }
}

/// Floating notice shown over every tab. Generating uses the AI (violet) callout; a failure uses the
/// danger banner, with a retry when the week can be requested again.
struct PlanGenerationNotice: View {
    let isError: Bool
    let message: String
    var canRetry = false
    var retryDisabled = false
    var onRetry: () -> Void = {}
    var onClose: () -> Void = {}

    var body: some View {
        HStack(alignment: .top, spacing: AthlyTheme.Space.s3) {
            if isError {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AthlyTheme.Color.dangerInk)
                    .frame(width: 36, height: 36)
                    .background(AthlyTheme.Color.dangerSoft)
                    .clipShape(Circle())
                    .accessibilityHidden(true)
            } else {
                PlanGeneratingMark(size: 36)
            }

            VStack(alignment: .leading, spacing: 0) {
                Text(message)
                    .font(AthlyTheme.Typography.medium(14))
                    .foregroundStyle(isError ? AthlyTheme.Color.dangerText : AthlyTheme.Color.text1)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, AthlyTheme.Space.s2)

                if canRetry {
                    Button {
                        onRetry()
                    } label: {
                        HStack(spacing: AthlyTheme.Space.s1) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Tentar novamente")
                                .font(AthlyTheme.Typography.semibold(14))
                        }
                        .foregroundStyle(AthlyTheme.Color.primaryInk)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(retryDisabled)
                    .opacity(retryDisabled ? 0.5 : 1)
                }
            }

            Spacer(minLength: 0)

            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AthlyTheme.Color.text3)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, -4)
            .padding(.trailing, -AthlyTheme.Space.s2)
            .accessibilityLabel(Text("Fechar"))
        }
        .padding(.vertical, AthlyTheme.Space.s3)
        .padding(.leading, AthlyTheme.Space.s3)
        .padding(.trailing, AthlyTheme.Space.s2)
        .background(isError ? AthlyTheme.Color.dangerSoft : AthlyTheme.Color.violetSoft)
        // Opaque base: the notice floats over content and must not let it bleed through.
        .background(AthlyTheme.Color.card)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                .stroke(isError ? AthlyTheme.Color.dangerB : AthlyTheme.Color.violetB, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }
}
