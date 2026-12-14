import SwiftUI

/// Paywall do Athly. A proposta é a própria semana do corredor: os treinos que o plano já montou
/// aparecem trancados, e a doca fixa embaixo oferece os planos.
///
/// - `.blocking`: trial acabou e não há assinatura. Ocupa o app inteiro (ver `RootView`), sem
///   fechar; restaurar, sair e excluir a conta continuam acessíveis (App Store 5.1.1(v)).
/// - `.dismissible`: aberto pelo usuário (banner do trial, Ajustes), com botão de fechar.
struct AthlyPaywallView: View {
    enum Mode { case blocking, dismissible }

    let mode: Mode

    @EnvironmentObject private var entitlementManager: EntitlementManager
    @EnvironmentObject private var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum PlansState: Equatable {
        case loading
        case loaded([PaywallPlan])
        case unavailable
    }

    @State private var plansState: PlansState = .loading
    @State private var selectedPlanId: String?
    @State private var upcoming: [WorkoutModel] = []
    @State private var previewLoaded = false
    @State private var isPurchasing = false
    @State private var isRestoring = false
    @State private var errorMessage: String?
    @State private var infoMessage: String?
    @State private var confirmDelete = false
    @State private var isDeleting = false

    private static let termsURL = URL(string: "https://athlyproject.app/terms")!
    private static let privacyURL = URL(string: "https://athlyproject.app/privacy")!

    var body: some View {
        Group {
            switch mode {
            case .blocking:
                content
            case .dismissible:
                NavigationStack {
                    content
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) { closeButton }
                        }
                        .toolbarBackground(AthlyTheme.Color.bg, for: .navigationBar)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(mode == .blocking ? "paywall.blocking" : "paywall.dismissible")
        .task { await loadPreview() }
        .task(id: entitlementManager.isFounderEligible) { await loadPlans() }
        .onChange(of: entitlementManager.isBlocked) { blocked in
            if !blocked, mode == .dismissible { dismiss() }
        }
        .confirmationDialog(
            String(localized: "Excluir sua conta?"),
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button(String(localized: "Excluir conta e dados"), role: .destructive) {
                Task { await deleteAccount() }
            }
            .accessibilityIdentifier("paywall.deleteAccount.confirm")
            Button(String(localized: "Cancelar"), role: .cancel) {}
        } message: {
            Text("Seus treinos, planos e histórico serão apagados de forma permanente. Uma assinatura ativa continua na App Store até você cancelar lá.")
        }
    }

    private var content: some View {
        ZStack {
            AthlyTheme.Color.bg.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: AthlyTheme.Space.s5) {
                    header
                    if previewLoaded {
                        if upcoming.isEmpty { capabilities } else { lockedWeek }
                    }
                    if mode == .blocking { accountActions }
                }
                .padding(.horizontal, AthlyTheme.Space.s4)
                .padding(.top, mode == .blocking ? AthlyTheme.Space.s6 : AthlyTheme.Space.s3)
                .padding(.bottom, AthlyTheme.Space.s5)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollContentBackground(.hidden)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { dock }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
            Text(upcoming.isEmpty
                 ? String(localized: "Seu plano continua daqui")
                 : String(localized: "Sua próxima semana já está pronta"))
                .font(AthlyTheme.Typography.heading(28))
                .foregroundStyle(AthlyTheme.Color.text1)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("paywall.title")

            Text(upcoming.isEmpty
                 ? String(localized: "Assine para receber uma semana nova toda segunda, ajustada às corridas que você fez.")
                 : String(localized: "O Athly montou estes treinos a partir das suas corridas. Assine para liberar esta semana e as próximas, refeitas toda segunda."))
                .font(AthlyTheme.Typography.body(15))
                .foregroundStyle(AthlyTheme.Color.text2)
                .fixedSize(horizontal: false, vertical: true)

            if entitlementManager.isFounderEligible {
                Text("Preço Founder: você entrou na lista de espera.")
                    .font(AthlyTheme.Typography.semibold(13))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .accessibilityIdentifier("paywall.founder")
            }

            if mode == .dismissible, let days = entitlementManager.trialDaysRemaining {
                Text(days == 1
                     ? String(localized: "Seu teste grátis termina amanhã.")
                     : String(localized: "Seu teste grátis termina em \(days) dias."))
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.text3)
            }
        }
    }

    // MARK: - Proof: the runner's own week

    private var lockedWeek: some View {
        VStack(spacing: 0) {
            ForEach(Array(upcoming.enumerated()), id: \.element.id) { index, workout in
                if index > 0 {
                    Rectangle().fill(AthlyTheme.Color.border).frame(height: 1)
                }
                workoutRow(workout, index: index)
            }
        }
        .background(AthlyTheme.Color.surface)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                .stroke(AthlyTheme.Color.border, lineWidth: 1)
        )
    }

    private func workoutRow(_ workout: WorkoutModel, index: Int) -> some View {
        let date = workout.parsedDate
        return HStack(alignment: .center, spacing: AthlyTheme.Space.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(date.formatted(.dateTime.weekday(.abbreviated)).replacingOccurrences(of: ".", with: "").uppercased())
                    .font(AthlyTheme.Typography.mono(12))
                    .foregroundStyle(AthlyTheme.Color.text2)
                Text(date.formatted(.dateTime.day(.twoDigits).month(.twoDigits)))
                    .font(AthlyTheme.Typography.mono(11))
                    .foregroundStyle(AthlyTheme.Color.text3)
            }
            .frame(width: 48, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(workout.title)
                    .font(AthlyTheme.Typography.semibold(16))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .lineLimit(1)
                if let description = workout.description, !description.isEmpty {
                    Text(description)
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text3)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: AthlyTheme.Space.s2)

            Image(systemName: "lock.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AthlyTheme.Color.text3)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.vertical, AthlyTheme.Space.s3)
        .frame(minHeight: 60)
        .modifier(RowEntrance(index: index, reduceMotion: reduceMotion))
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Bloqueado até assinar"))
        .accessibilityIdentifier("paywall.preview.workout")
    }

    /// Sem plano no cache (conta nova, cache limpo): o mesmo layout, com o que o plano faz.
    private var capabilities: some View {
        VStack(spacing: 0) {
            capabilityRow("calendar", String(localized: "Uma semana nova toda segunda"))
            Rectangle().fill(AthlyTheme.Color.border).frame(height: 1)
            capabilityRow("heart.text.square", String(localized: "Carga ajustada às corridas do Apple Health"))
            Rectangle().fill(AthlyTheme.Color.border).frame(height: 1)
            capabilityRow("chart.line.uptrend.xyaxis", String(localized: "Evolução e aderência semana a semana"))
        }
        .background(AthlyTheme.Color.surface)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                .stroke(AthlyTheme.Color.border, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywall.capabilities")
    }

    private func capabilityRow(_ icon: String, _ text: String) -> some View {
        HStack(spacing: AthlyTheme.Space.s3) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(AthlyTheme.Color.text2)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text)
                .font(AthlyTheme.Typography.medium(15))
                .foregroundStyle(AthlyTheme.Color.text1)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.vertical, AthlyTheme.Space.s3)
        .frame(minHeight: 52)
    }

    // MARK: - Account (blocking only)

    private var accountActions: some View {
        HStack(spacing: AthlyTheme.Space.s5) {
            Button {
                Task { await authViewModel.logout() }
            } label: {
                Text("Sair da conta")
                    .font(AthlyTheme.Typography.semibold(14))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("paywall.signOut")

            Button {
                confirmDelete = true
            } label: {
                HStack(spacing: AthlyTheme.Space.s2) {
                    if isDeleting { ProgressView().tint(AthlyTheme.Color.dangerInk).scaleEffect(0.8) }
                    Text("Excluir conta")
                }
                .font(AthlyTheme.Typography.semibold(14))
                .foregroundStyle(AthlyTheme.Color.dangerInk)
                .frame(minHeight: 44)
            }
            .disabled(isDeleting)
            .accessibilityIdentifier("paywall.deleteAccount")
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .padding(.top, AthlyTheme.Space.s2)
    }

    // MARK: - Dock

    private var dock: some View {
        VStack(spacing: AthlyTheme.Space.s3) {
            switch plansState {
            case .loading:
                ProgressView()
                    .tint(AthlyTheme.Color.text2)
                    .frame(maxWidth: .infinity, minHeight: 136)
                    .accessibilityIdentifier("paywall.loading")
            case .unavailable:
                unavailable
            case .loaded(let plans):
                VStack(spacing: AthlyTheme.Space.s2) {
                    ForEach(plans) { planRow($0) }
                }
                cta(plans)
            }

            messages

            footerLinks
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.top, AthlyTheme.Space.s4)
        .padding(.bottom, AthlyTheme.Space.s2)
        .background(
            AthlyTheme.Color.bgAlt
                .overlay(alignment: .top) {
                    Rectangle().fill(AthlyTheme.Color.borderMid).frame(height: 1)
                }
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func planRow(_ plan: PaywallPlan) -> some View {
        let selected = plan.id == selectedPlanId
        return Button {
            withAnimation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dFast)) {
                selectedPlanId = plan.id
                errorMessage = nil
                infoMessage = nil
            }
        } label: {
            HStack(spacing: AthlyTheme.Space.s3) {
                ZStack {
                    Circle()
                        .stroke(selected ? AthlyTheme.Color.primary : AthlyTheme.Color.borderMid, lineWidth: 2)
                        .frame(width: 20, height: 20)
                    if selected {
                        Circle().fill(AthlyTheme.Color.primary).frame(width: 10, height: 10)
                    }
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: AthlyTheme.Space.s2) {
                        Text(title(for: plan))
                            .font(AthlyTheme.Typography.semibold(16))
                            .foregroundStyle(AthlyTheme.Color.text1)
                        if let savings = plan.savingsPercent {
                            // DESIGN.md §Badges: mono 600 12, pill de 28 pt, 12% tint + 25% borda.
                            Text("−\(savings)%")
                                .font(AthlyTheme.Typography.mono(12).weight(.semibold))
                                .foregroundStyle(AthlyTheme.Color.success)
                                .padding(.horizontal, 12)
                                .frame(height: 28)
                                .background(AthlyTheme.Color.successSoft)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(AthlyTheme.Color.successB, lineWidth: 1))
                                .accessibilityLabel(Text("Economia de \(savings)%"))
                        }
                    }
                    if let monthly = plan.monthlyEquivalentText {
                        Text("≈ \(monthly)/mês")
                            .font(AthlyTheme.Typography.mono(12))
                            .foregroundStyle(AthlyTheme.Color.text3)
                    } else if plan.period == .monthly {
                        Text("Cancele quando quiser")
                            .font(AthlyTheme.Typography.body(12))
                            .foregroundStyle(AthlyTheme.Color.text3)
                    }
                }

                Spacer(minLength: AthlyTheme.Space.s2)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(plan.priceText)
                        .font(AthlyTheme.Typography.mono(17).weight(.semibold))
                        .foregroundStyle(AthlyTheme.Color.text1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(periodSuffix(for: plan))
                        .font(AthlyTheme.Typography.mono(11))
                        .foregroundStyle(AthlyTheme.Color.text3)
                }
            }
            .padding(.horizontal, AthlyTheme.Space.s4)
            .padding(.vertical, AthlyTheme.Space.s3)
            .frame(minHeight: 64)
            .background(selected ? AthlyTheme.Color.primarySoft : AthlyTheme.Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                    .stroke(selected ? AthlyTheme.Color.primary : AthlyTheme.Color.borderMid, lineWidth: selected ? 1.5 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isPurchasing || isRestoring)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("paywall.plan.\(plan.period == .other ? plan.id : plan.period.rawValue)")
    }

    @ViewBuilder
    private var messages: some View {
        if let errorMessage {
            Text(errorMessage)
                .font(AthlyTheme.Typography.body(13))
                .foregroundStyle(AthlyTheme.Color.dangerInk)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("paywall.error")
        } else if let infoMessage {
            Text(infoMessage)
                .font(AthlyTheme.Typography.body(13))
                .foregroundStyle(AthlyTheme.Color.text2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("paywall.message")
        }
    }

    private func cta(_ plans: [PaywallPlan]) -> some View {
        Button {
            guard let plan = plans.first(where: { $0.id == selectedPlanId }) else { return }
            Task { await purchase(plan) }
        } label: {
            HStack(spacing: AthlyTheme.Space.s2) {
                if isPurchasing {
                    ProgressView().tint(AthlyTheme.Color.onGrad).scaleEffect(0.85)
                    Text("Confirmando…")
                } else {
                    Text(upcoming.isEmpty ? String(localized: "Assinar") : String(localized: "Desbloquear plano"))
                }
            }
        }
        .buttonStyle(AthlyPrimaryButtonStyle())
        .disabled(selectedPlanId == nil || isPurchasing || isRestoring)
        .accessibilityIdentifier("paywall.cta")
    }

    private var unavailable: some View {
        VStack(spacing: AthlyTheme.Space.s3) {
            Text("Não foi possível carregar os planos agora.")
                .font(AthlyTheme.Typography.medium(15))
                .foregroundStyle(AthlyTheme.Color.text1)
                .multilineTextAlignment(.center)
            Text("Confira sua conexão e tente de novo.")
                .font(AthlyTheme.Typography.body(13))
                .foregroundStyle(AthlyTheme.Color.text2)
            Button(String(localized: "Tentar novamente")) {
                Task { await loadPlans() }
            }
            .buttonStyle(AthlySecondaryButtonStyle())
            .accessibilityIdentifier("paywall.retry")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AthlyTheme.Space.s2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywall.unavailable")
    }

    private var footerLinks: some View {
        VStack(spacing: AthlyTheme.Space.s1) {
            HStack(spacing: AthlyTheme.Space.s4) {
                Button {
                    Task { await restore() }
                } label: {
                    HStack(spacing: 6) {
                        if isRestoring { ProgressView().tint(AthlyTheme.Color.text2).scaleEffect(0.7) }
                        Text(isRestoring ? String(localized: "Restaurando…") : String(localized: "Restaurar compra"))
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .disabled(isPurchasing || isRestoring)
                .accessibilityIdentifier("paywall.restore")

                Link(String(localized: "Termos"), destination: Self.termsURL)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("paywall.terms")
                Link(String(localized: "Privacidade"), destination: Self.privacyURL)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("paywall.privacy")
            }
            .font(AthlyTheme.Typography.semibold(13))
            .foregroundStyle(AthlyTheme.Color.text2)

            Text("Cobrado pela Apple. Renova automaticamente até ser cancelado nos Ajustes da App Store.")
                .font(AthlyTheme.Typography.body(11))
                .foregroundStyle(AthlyTheme.Color.text3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AthlyTheme.Color.text2)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Fechar"))
        .accessibilityIdentifier("paywall.close")
    }

    // MARK: - Copy helpers

    private func title(for plan: PaywallPlan) -> String {
        switch plan.period {
        case .annual: return String(localized: "Anual")
        case .monthly: return String(localized: "Mensal")
        case .other: return plan.fallbackTitle.isEmpty ? String(localized: "Plano Athly") : plan.fallbackTitle
        }
    }

    private func periodSuffix(for plan: PaywallPlan) -> String {
        switch plan.period {
        case .annual: return String(localized: "por ano")
        case .monthly: return String(localized: "por mês")
        case .other: return ""
        }
    }

    // MARK: - Actions

    private func loadPreview() async {
        let snapshot = await TrainingPlanCache.shared.loadFromDisk()
        let today = Calendar.current.startOfDay(for: Date())
        upcoming = (snapshot?.allWorkouts ?? [])
            .filter { $0.status == .scheduled && $0.parsedDate >= today }
            .sorted { $0.parsedDate < $1.parsedDate }
            .prefix(4)
            .map { $0 }
        previewLoaded = true
    }

    private func loadPlans() async {
        plansState = .loading
        errorMessage = nil
        do {
            let plans = try await entitlementManager.loadPlans()
            guard !plans.isEmpty else { plansState = .unavailable; return }
            plansState = .loaded(plans)
            selectedPlanId = (plans.first { $0.period == .annual } ?? plans.first)?.id
        } catch {
            plansState = .unavailable
        }
    }

    private func purchase(_ plan: PaywallPlan) async {
        isPurchasing = true
        errorMessage = nil
        infoMessage = nil
        defer { isPurchasing = false }
        do {
            switch try await entitlementManager.purchase(plan) {
            case .purchased:
                if mode == .dismissible { dismiss() }
            case .cancelled:
                break
            }
        } catch {
            errorMessage = String(localized: "Não foi possível concluir a compra. Verifique a conexão e tente de novo.")
        }
    }

    private func restore() async {
        isRestoring = true
        errorMessage = nil
        infoMessage = nil
        defer { isRestoring = false }
        do {
            if try await entitlementManager.restore() {
                if mode == .dismissible { dismiss() }
            } else {
                infoMessage = String(localized: "Nenhuma assinatura encontrada para esta conta Apple.")
            }
        } catch {
            errorMessage = String(localized: "Não foi possível restaurar agora. Verifique a conexão e tente de novo.")
        }
    }

    private func deleteAccount() async {
        isDeleting = true
        defer { isDeleting = false }
        if !(await authViewModel.deleteAccount()) {
            errorMessage = authViewModel.errorMessage
                ?? String(localized: "Não foi possível excluir a conta agora. Tente de novo.")
        }
    }
}

/// A única animação autoral do paywall: as linhas da semana entram em sequência, uma vez.
private struct RowEntrance: ViewModifier {
    let index: Int
    let reduceMotion: Bool
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0.35)
            .offset(y: shown || reduceMotion ? 0 : 6)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dMed).delay(0.06 * Double(index))) {
                    shown = true
                }
            }
    }
}
