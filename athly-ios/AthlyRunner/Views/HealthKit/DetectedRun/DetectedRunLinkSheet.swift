import SwiftUI

/// S2 · Folha de calendário para atribuir a corrida detectada a um treino planejado.
///
/// A faixa de semana é local a esta tela: `PlanView.weekStrip` é privado e acoplado à navegação
/// do Plano, e `CalendarDayCellView` recebe `day: Int` em vez de `Date` — nenhum dos dois é
/// reaproveitável aqui sem refatorar o Plano, o que está fora do escopo desta mudança.
struct DetectedRunLinkSheet: View {
    @ObservedObject var viewModel: DetectedRunViewModel

    @EnvironmentObject private var planVM: TrainingPlanViewModel
    @EnvironmentObject private var runStore: RunStore
    @Environment(\.dismiss) private var dismiss

    @State private var visibleWeekStart: Date

    init(viewModel: DetectedRunViewModel) {
        self.viewModel = viewModel
        _visibleWeekStart = State(initialValue: Self.weekStart(for: viewModel.selectedDay))
    }

    private static var calendar: Calendar {
        var cal = Calendar.current
        cal.firstWeekday = 2 // segunda-feira, como no Plano
        return cal
    }

    var body: some View {
        ZStack {
            AthlyTheme.Color.surface
                .ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
                weekNav
                weekStrip
                Rectangle()
                    .fill(AthlyTheme.Color.border)
                    .frame(height: 1)
                    .padding(.top, AthlyTheme.Space.s2)
                workoutList
                footer
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack {
            Text("Calendário")
                .font(AthlyTheme.Typography.heading(22))
                .foregroundStyle(AthlyTheme.Color.text1)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .frame(width: 32, height: 32)
                    .background(AthlyTheme.Color.card2)
                    .clipShape(Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Fechar"))
        }
        .padding(.leading, AthlyTheme.Space.s4)
        .padding(.trailing, AthlyTheme.Space.s2)
        .padding(.top, AthlyTheme.Space.s3)
    }

    private var weekNav: some View {
        HStack {
            navButton(icon: "chevron.left") { shiftWeek(by: -1) }
                .accessibilityLabel(Text("Semana anterior"))
            Spacer()
            Text(weekLabel)
                .font(AthlyTheme.Typography.semibold(15))
                .foregroundStyle(AthlyTheme.Color.text1)
            Spacer()
            navButton(icon: "chevron.right") { shiftWeek(by: 1) }
                .accessibilityLabel(Text("Próxima semana"))
        }
        .padding(.horizontal, AthlyTheme.Space.s2)
        .padding(.bottom, AthlyTheme.Space.s2)
    }

    private func navButton(icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AthlyTheme.Color.text2)
                .frame(width: 32, height: 32)
                .background(AthlyTheme.Color.card)
                .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous)
                        .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
                )
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Faixa da semana

    private var weekStrip: some View {
        let cal = Self.calendar
        let days = weekDays
        let marked = viewModel.daysWithWorkouts(from: planVM.allWorkouts, in: days)

        return HStack(spacing: 6) {
            ForEach(days, id: \.timeIntervalSince1970) { day in
                let isSelected = cal.isDate(day, inSameDayAs: viewModel.selectedDay)
                Button {
                    viewModel.selectedDay = cal.startOfDay(for: day)
                    viewModel.selectedWorkout = nil
                } label: {
                    VStack(spacing: AthlyTheme.Space.s1) {
                        Text(weekdayLabel(day))
                            .font(AthlyTheme.Typography.mono(11))
                            .textCase(.uppercase)
                            .foregroundStyle(isSelected ? AthlyTheme.Color.primary : AthlyTheme.Color.text3)
                        Text("\(cal.component(.day, from: day))")
                            .font(AthlyTheme.Typography.mono(14))
                            .foregroundStyle(AthlyTheme.Color.text1)
                        Circle()
                            .fill(marked.contains(cal.startOfDay(for: day))
                                  ? AthlyTheme.Color.primary
                                  : Color.clear)
                            .frame(width: 6, height: 6)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AthlyTheme.Space.s2)
                    .background(isSelected ? AthlyTheme.Color.primarySoft : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                            .stroke(isSelected ? AthlyTheme.Color.primary : Color.clear, lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide))))
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.horizontal, AthlyTheme.Space.s3)
    }

    // MARK: - Treinos do dia

    private var workoutList: some View {
        let candidates = viewModel.candidateWorkouts(from: planVM.allWorkouts, on: viewModel.selectedDay)

        return ScrollView {
            VStack(alignment: .leading, spacing: AthlyTheme.Space.s2) {
                Text(selectedDayLabel)
                    .font(AthlyTheme.Typography.semibold(17))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, AthlyTheme.Space.s4)
                    .padding(.bottom, AthlyTheme.Space.s1)

                if candidates.isEmpty {
                    Text("Sem treino planejado neste dia")
                        .font(AthlyTheme.Typography.medium(15))
                        .foregroundStyle(AthlyTheme.Color.text2)
                    Text("Escolha outro dia na faixa acima para ver os treinos planejados.")
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text3)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(candidates) { workout in
                        planOptionRow(workout)
                    }
                }

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.dangerInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, AthlyTheme.Space.s1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AthlyTheme.Space.s4)
        }
        .scrollContentBackground(.hidden)
    }

    private func planOptionRow(_ workout: WorkoutModel) -> some View {
        let isSelected = viewModel.selectedWorkout?.id == workout.id

        return Button {
            viewModel.selectedWorkout = workout
        } label: {
            HStack(spacing: AthlyTheme.Space.s3) {
                Circle()
                    .fill(workout.accentColor)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(workout.title)
                        .font(AthlyTheme.Typography.semibold(15))
                        .foregroundStyle(AthlyTheme.Color.text1)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let meta = workoutMeta(workout) {
                        Text(meta)
                            .font(AthlyTheme.Typography.mono(12))
                            .foregroundStyle(AthlyTheme.Color.text2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                DetectedRunCheckCircle(isSelected: isSelected, size: 22)
            }
            .padding(AthlyTheme.Space.s3)
            .frame(minHeight: 56)
            .background(isSelected ? AthlyTheme.Color.primarySoft : AthlyTheme.Color.card)
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                    .stroke(isSelected ? AthlyTheme.Color.primary : AthlyTheme.Color.borderMid, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var footer: some View {
        Button {
            guard let workout = viewModel.selectedWorkout else { return }
            Task {
                _ = await viewModel.link(to: workout, planVM: planVM, runStore: runStore)
            }
        } label: {
            HStack(spacing: 7) {
                if viewModel.isSubmitting {
                    ProgressView().tint(.white).scaleEffect(0.85)
                }
                Text("Vincular treino")
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(AthlyGradientButtonStyle())
        .disabled(viewModel.selectedWorkout == nil || viewModel.isSubmitting)
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.vertical, 12)
    }

    // MARK: - Helpers de data

    private static func weekStart(for date: Date) -> Date {
        let cal = calendar
        let components = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return cal.date(from: components) ?? cal.startOfDay(for: date)
    }

    private var weekDays: [Date] {
        let cal = Self.calendar
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: visibleWeekStart) }
    }

    private func shiftWeek(by delta: Int) {
        guard let next = Self.calendar.date(byAdding: .weekOfYear, value: delta, to: visibleWeekStart) else { return }
        visibleWeekStart = next
    }

    private func weekdayLabel(_ date: Date) -> String {
        let df = DateFormatter()
        df.locale = .current
        df.dateFormat = "EEE"
        return String(df.string(from: date).prefix(3))
    }

    /// "Setembro · 09–15"
    private var weekLabel: String {
        let cal = Self.calendar
        guard let last = cal.date(byAdding: .day, value: 6, to: visibleWeekStart) else { return "" }
        let month = DateFormatter()
        month.locale = .current
        month.setLocalizedDateFormatFromTemplate("MMMM")
        let first = cal.component(.day, from: visibleWeekStart)
        let lastDay = cal.component(.day, from: last)
        return "\(month.string(from: visibleWeekStart).capitalized) · \(String(format: "%02d", first))–\(String(format: "%02d", lastDay))"
    }

    private var selectedDayLabel: String {
        let df = DateFormatter()
        df.locale = .current
        df.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return df.string(from: viewModel.selectedDay).capitalized
    }

    private func workoutMeta(_ workout: WorkoutModel) -> String? {
        var parts: [String] = []
        if let km = workout.totalDistanceKm {
            parts.append("\(LocalizedFormatting.formattedDistanceKm(km)) km")
        }
        if let minutes = workout.totalDurationMinutes {
            parts.append("\(minutes) min")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
