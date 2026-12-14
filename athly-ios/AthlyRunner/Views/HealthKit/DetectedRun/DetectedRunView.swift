import SwiftUI
import CoreLocation

/// S1 · Revelação de uma corrida que o Athly não iniciou: do Apple Health ou enviada pelo campo de
/// dados da Athly no Garmin.
/// Pergunta "este treino estava no seu plano?" e encaminha para corrida livre ou vínculo.
struct DetectedRunView: View {
    @StateObject private var viewModel: DetectedRunViewModel

    @EnvironmentObject private var planVM: TrainingPlanViewModel
    @EnvironmentObject private var runStore: RunStore

    /// Chamado quando o fluxo termina (salvou, vinculou ou ignorou).
    let onFinish: () -> Void
    /// Abre o treino vinculado no Plano.
    var onOpenPlan: (() -> Void)?

    init(run: HealthKitRunItem, onFinish: @escaping () -> Void, onOpenPlan: (() -> Void)? = nil) {
        _viewModel = StateObject(wrappedValue: DetectedRunViewModel(run: run))
        self.onFinish = onFinish
        self.onOpenPlan = onOpenPlan
    }

    init(candidate: DetectedRunCandidate, onFinish: @escaping () -> Void, onOpenPlan: (() -> Void)? = nil) {
        _viewModel = StateObject(wrappedValue: DetectedRunViewModel(candidate: candidate))
        self.onFinish = onFinish
        self.onOpenPlan = onOpenPlan
    }

    var body: some View {
        ZStack {
            AthlyTheme.Color.bg
                .ignoresSafeArea()

            switch viewModel.step {
            case .reveal:
                revealContent
            case .linked:
                DetectedRunLinkedView(
                    run: viewModel.run,
                    workout: viewModel.linkedWorkout,
                    isFromGarmin: viewModel.garmin != nil,
                    heartRateSuggestion: viewModel.heartRateSuggestion,
                    onOpenPlan: {
                        onFinish()
                        onOpenPlan?()
                    },
                    onDismiss: onFinish
                )
            }
        }
        .task {
            viewModel.preselectPlannedWorkout(from: planVM.allWorkouts)
            await viewModel.loadDetail()
        }
        .sheet(isPresented: $viewModel.isShowingLinkSheet) {
            DetectedRunLinkSheet(viewModel: viewModel)
                .environmentObject(planVM)
                .environmentObject(runStore)
        }
    }

    // MARK: - S1 · Reveal

    private var revealContent: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    header
                    hero
                        .padding(.horizontal, AthlyTheme.Space.s4)
                    stats
                        .padding(.horizontal, AthlyTheme.Space.s4)
                        .padding(.top, AthlyTheme.Space.s3)
                    question
                    options
                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(AthlyTheme.Typography.body(12))
                            .foregroundStyle(AthlyTheme.Color.dangerInk)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, AthlyTheme.Space.s4)
                            .padding(.top, 12)
                    }
                }
                .padding(.bottom, AthlyTheme.Space.s4)
            }
            .scrollContentBackground(.hidden)

            footer
        }
    }

    private var header: some View {
        VStack(spacing: AthlyTheme.Space.s1) {
            Text("Nova atividade encontrada")
                .font(AthlyTheme.Typography.heading(22))
                .foregroundStyle(AthlyTheme.Color.text1)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text(formattedRunDate)
                .font(AthlyTheme.Typography.body(14))
                .foregroundStyle(AthlyTheme.Color.text2)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.top, AthlyTheme.Space.s3)
        .padding(.bottom, AthlyTheme.Space.s4)
    }

    private var hero: some View {
        ZStack {
            if let coordinates = routeCoordinates {
                SummaryMapView(coordinates: coordinates)
                    .allowsHitTesting(false)
            } else {
                heroPlaceholder
            }

            // Scrim para a legenda permanecer legível sobre o mapa ou o gradiente.
            VStack {
                Spacer()
                LinearGradient(
                    colors: [Color.clear, AthlyTheme.Color.bg.opacity(0.86)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 88)
            }

            VStack {
                HStack {
                    sourceBadge
                    Spacer()
                    detectedBadge
                }
                Spacer()
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(runTitle)
                            .font(AthlyTheme.Typography.heading(20))
                            .foregroundStyle(AthlyTheme.Color.text1)
                        // Só afirma "ao ar livre" quando há rota: esteira e relógios sem GPS não têm.
                        if routeCoordinates != nil {
                            Text("Corrida ao ar livre")
                                .font(AthlyTheme.Typography.body(13))
                                .foregroundStyle(AthlyTheme.Color.text2)
                        }
                    }
                    Spacer()
                }
            }
            .padding(AthlyTheme.Space.s3)
        }
        .frame(height: 186)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
        )
    }

    /// Fundo usado quando a corrida não tem rota (esteira, Garmin/Nike sem GPS exportado).
    private var heroPlaceholder: some View {
        ZStack {
            AthlyTheme.Color.surface

            GeometryReader { geo in
                Path { path in
                    let step: CGFloat = 22
                    var x: CGFloat = 0
                    while x <= geo.size.width {
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: geo.size.height))
                        x += step
                    }
                    var y: CGFloat = 0
                    while y <= geo.size.height {
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geo.size.width, y: y))
                        y += step
                    }
                }
                .stroke(AthlyTheme.Color.border, lineWidth: 1)
            }

            if viewModel.isLoadingDetail {
                ProgressView()
                    .tint(AthlyTheme.Color.text3)
            } else {
                Image(systemName: "figure.run")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(AthlyTheme.Color.text3.opacity(0.5))
                    .accessibilityHidden(true)
            }
        }
    }

    private var sourceBadge: some View {
        HStack(spacing: 6) {
            if viewModel.garmin != nil {
                Image(systemName: "watch.analog")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AthlyTheme.Color.text2)
                Text(verbatim: "Garmin")
            } else {
                Image(systemName: "heart.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AthlyTheme.Color.text2)
                Text("Apple Saúde")
            }
        }
        .font(AthlyTheme.Typography.semibold(13))
        .foregroundStyle(AthlyTheme.Color.text1)
        .padding(.horizontal, AthlyTheme.Space.s3)
        .frame(height: 28)
        .background(AthlyTheme.Color.bg.opacity(0.72))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(AthlyTheme.Color.borderMid, lineWidth: 1))
    }

    private var detectedBadge: some View {
        Text("Detectada")
            .font(AthlyTheme.Typography.mono(12))
            .textCase(.uppercase)
            .foregroundStyle(AthlyTheme.Color.success)
            .padding(.horizontal, AthlyTheme.Space.s3)
            .frame(height: 28)
            .background(AthlyTheme.Color.successSoft)
            .background(AthlyTheme.Color.bg.opacity(0.72))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(AthlyTheme.Color.successB, lineWidth: 1))
    }

    private var stats: some View {
        DetectedRunStatsRow {
            DetectedRunStatCell(value: viewModel.run.formattedDuration, key: "Tempo")
            DetectedRunStatDivider()
            DetectedRunStatCell(value: viewModel.run.formattedDistance, unit: "km", key: "Distância")
            DetectedRunStatDivider()
            DetectedRunStatCell(value: viewModel.run.formattedPace, key: "Pace /km")
            DetectedRunStatDivider()
            DetectedRunStatCell(
                value: viewModel.averageHeartRate.map(String.init) ?? "--",
                key: "FC média"
            )
        }
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s1) {
            Text("Este treino estava no seu plano?")
                .font(AthlyTheme.Typography.semibold(17))
                .foregroundStyle(AthlyTheme.Color.text1)
                .accessibilityAddTraits(.isHeader)
            Text("Vincule a um treino planejado ou marque como corrida livre.")
                .font(AthlyTheme.Typography.body(14))
                .foregroundStyle(AthlyTheme.Color.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.top, AthlyTheme.Space.s6)
    }

    private var options: some View {
        VStack(spacing: AthlyTheme.Space.s2) {
            DetectedRunOptionCard(
                systemImage: "figure.run",
                iconTint: AthlyTheme.Color.text2,
                title: "Corri por conta própria",
                subtitle: "Fora do plano — mas todo quilômetro conta pra sua evolução.",
                isSelected: viewModel.choice == .freeRun,
                showsChevron: false,
                action: { viewModel.choice = .freeRun }
            )

            DetectedRunOptionCard(
                systemImage: "calendar",
                iconTint: AthlyTheme.Color.text2,
                title: "Vincular a um treino",
                subtitle: "Escolha o treino planejado no calendário.",
                isSelected: viewModel.choice == .linkToWorkout,
                showsChevron: true,
                action: {
                    viewModel.choice = .linkToWorkout
                    viewModel.isShowingLinkSheet = true
                }
            )
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.top, AthlyTheme.Space.s3)
    }

    private var footer: some View {
        VStack(spacing: AthlyTheme.Space.s1) {
            Button {
                Task { await primaryAction() }
            } label: {
                HStack(spacing: 7) {
                    if viewModel.isSubmitting {
                        ProgressView().tint(.white).scaleEffect(0.85)
                    }
                    Text("Continuar")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(AthlyGradientButtonStyle())
            .disabled(viewModel.isSubmitting)

            Button {
                viewModel.ignore()
                onFinish()
            } label: {
                Text("Ignorar esta atividade")
                    .font(AthlyTheme.Typography.semibold(15))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isSubmitting)
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.top, AthlyTheme.Space.s3)
        .padding(.bottom, AthlyTheme.Space.s2)
        .background(AthlyTheme.Color.bg)
        .overlay(alignment: .top) {
            Rectangle().fill(AthlyTheme.Color.border).frame(height: 1)
        }
    }

    // MARK: - Ações

    private func primaryAction() async {
        switch viewModel.choice {
        case .freeRun:
            if await viewModel.saveAsFreeRun(runStore: runStore) {
                onFinish()
            }
        case .linkToWorkout:
            // Sem treino escolhido ainda, "Continuar" reabre o calendário.
            if let workout = viewModel.selectedWorkout {
                _ = await viewModel.link(to: workout, planVM: planVM, runStore: runStore)
            } else {
                viewModel.isShowingLinkSheet = true
            }
        }
    }

    // MARK: - Helpers

    private var routeCoordinates: [CLLocationCoordinate2D]? {
        guard let detail = viewModel.routeDetail, detail.hasRoute else { return nil }
        return detail.coordinates.map {
            CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
        }
    }

    /// "Quarta · 9 de setembro"
    private var formattedRunDate: String {
        let weekday = DateFormatter()
        weekday.locale = .current
        weekday.dateFormat = "EEEE"

        let day = DateFormatter()
        day.locale = .current
        day.setLocalizedDateFormatFromTemplate("dMMMM")

        return "\(weekday.string(from: viewModel.run.startDate).capitalized) · \(day.string(from: viewModel.run.startDate))"
    }

    /// "Corrida da manhã" / "da tarde" / "da noite", pelo horário de início.
    private var runTitle: String {
        let hour = Calendar.current.component(.hour, from: viewModel.run.startDate)
        switch hour {
        case 5..<12:  return String(localized: "Corrida da manhã")
        case 12..<18: return String(localized: "Corrida da tarde")
        default:      return String(localized: "Corrida da noite")
        }
    }
}
