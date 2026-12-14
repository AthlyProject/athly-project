import SwiftUI

/// Folha de edição dos dados pessoais coletados no onboarding (nome, gênero, peso, altura e FC).
struct EditProfileView: View {
    let profile: UserProfile?
    var suggestedMaximum: Int? = nil
    let onSaved: (UserProfile) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var gender: String = ""
    @State private var weightKg: Int?
    @State private var heightCm: Int?
    @State private var restingHeartRate: Int?
    @State private var maxHeartRate: Int?
    @State private var birthDate: Date?
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

    private let genders: [(value: String, label: LocalizedStringKey)] = [
        ("male",   "Masculino"),
        ("female", "Feminino"),
        ("other",  "Outro"),
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                AthlyTheme.Color.bg
                    .ignoresSafeArea()

                RadialGradient(
                    colors: [AthlyTheme.Color.primary.opacity(0.12), .clear],
                    center: .init(x: 0.0, y: 0.0),
                    startRadius: 0, endRadius: 220
                )
                .ignoresSafeArea()

                VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: AthlyTheme.Space.s5) {
                        AthlyAvatar(name: trimmedName, size: 64)
                            .padding(.top, AthlyTheme.Space.s1)
                            .accessibilityHidden(true)

                        field("Nome completo") {
                            TextField("", text: $name)
                                .textContentType(.name)
                                .textInputAutocapitalization(.words)
                                .submitLabel(.done)
                                .focused($nameFocused)
                                .foregroundStyle(AthlyTheme.Color.text1)
                                .tint(AthlyTheme.Color.primary)
                                .font(AthlyTheme.Typography.body(16))
                                .padding(.horizontal, AthlyTheme.Space.s4)
                                .frame(height: 52)
                                .background(AthlyTheme.Color.surface)
                                .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                                        .stroke(nameFocused ? AthlyTheme.Color.primary : AthlyTheme.Color.borderMid, lineWidth: 1)
                                )
                                .accessibilityLabel(Text("Nome completo"))
                        }

                        field("Gênero") {
                            HStack(spacing: AthlyTheme.Space.s2) {
                                ForEach(genders, id: \.value) { option in
                                    genderOption(value: option.value, label: option.label)
                                }
                            }
                        }

                        HStack(alignment: .top, spacing: AthlyTheme.Space.s3) {
                            field("Peso") {
                                AthlyStepperField(value: $weightKg, unit: "kg", defaultValue: 70, range: 30...250,
                                                  accessibilityName: String(localized: "Peso"))
                            }
                            field("Altura") {
                                AthlyStepperField(value: $heightCm, unit: "cm", defaultValue: 175, range: 100...250,
                                                  accessibilityName: String(localized: "Altura"))
                            }
                        }

                        field("Data de nascimento") {
                            if birthDate != nil {
                                DatePicker("Data de nascimento", selection: Binding(
                                    get: { birthDate ?? Date() },
                                    set: { birthDate = $0 }
                                ), in: ...Date(), displayedComponents: .date)
                                .labelsHidden()
                                .tint(AthlyTheme.Color.primary)
                            } else {
                                Button("Informar data de nascimento") {
                                    birthDate = Calendar.current.date(byAdding: .year, value: -25, to: Date())
                                }
                                .buttonStyle(AthlyGhostButtonStyle())
                            }
                        }

                        field("Frequência cardíaca") {
                            HStack(spacing: AthlyTheme.Space.s3) {
                                AthlyStepperField(
                                    value: $restingHeartRate,
                                    unit: String(localized: "rep"),
                                    defaultValue: 60,
                                    range: 20...150,
                                    accessibilityName: String(localized: "Frequência cardíaca de repouso")
                                )
                                AthlyStepperField(
                                    value: $maxHeartRate,
                                    unit: String(localized: "máx"),
                                    defaultValue: 190,
                                    range: 100...240,
                                    accessibilityName: String(localized: "Frequência cardíaca máxima")
                                )
                            }
                            Text("Valores informados por você têm prioridade. Use o automático para ler o repouso do Apple Health e estimar a FC máxima pela idade.")
                                .font(AthlyTheme.Typography.body(13))
                                .foregroundStyle(AthlyTheme.Color.text2)
                                .fixedSize(horizontal: false, vertical: true)
                            if restingHeartRate != nil || maxHeartRate != nil {
                                VStack(alignment: .leading, spacing: 0) {
                                    if restingHeartRate != nil {
                                        linkButton("Usar FC de repouso automática") { restingHeartRate = nil }
                                    }
                                    if maxHeartRate != nil {
                                        linkButton("Usar FC máxima estimada pela idade") { maxHeartRate = nil }
                                    }
                                }
                            }
                            ObservedHeartRatePeakView(savedMaximum: profile?.maxHeartRate, draftMaximum: maxHeartRate, isEditing: true) { maxHeartRate = $0 }
                                .padding(.top, AthlyTheme.Space.s1)
                        }
                    }
                    .padding(AthlyTheme.Space.s4)
                }
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)

                footer
                }
            }
            .navigationTitle("Editar perfil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancelar") { dismiss() }
                        .foregroundStyle(AthlyTheme.Color.primary)
                        .disabled(isSaving)
                }
            }
            .onAppear(perform: hydrate)
            .interactiveDismissDisabled(isSaving)
        }
    }

    // MARK: - Blocos

    private func field<Content: View>(
        _ label: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s2) {
            Text(label)
                .font(AthlyTheme.Typography.medium(14))
                .foregroundStyle(AthlyTheme.Color.text2)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func linkButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(AthlyTheme.Typography.semibold(14))
            .foregroundStyle(AthlyTheme.Color.primaryInk)
            .frame(minHeight: 44, alignment: .leading)
    }

    private func genderOption(value: String, label: LocalizedStringKey) -> some View {
        let isSelected = gender == value
        return Button {
            gender = value
        } label: {
            Text(label)
                .font(AthlyTheme.Typography.semibold(15))
                .foregroundStyle(isSelected ? AthlyTheme.Color.primary : AthlyTheme.Color.text1)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(isSelected ? AthlyTheme.Color.primarySoft : AthlyTheme.Color.surface)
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

    /// Ação primária presa ao rodapé, como no onboarding: o formulário é longo e o salvar fica sempre à mão.
    private var footer: some View {
        VStack(spacing: AthlyTheme.Space.s2) {
            if let errorMessage {
                Text(errorMessage)
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.dangerInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                nameFocused = false
                Task { await save() }
            } label: {
                ZStack {
                    Text("Salvar alterações").opacity(isSaving ? 0 : 1)
                    if isSaving {
                        ProgressView().tint(AthlyTheme.Color.onGrad)
                    }
                }
            }
            .buttonStyle(AthlyPrimaryButtonStyle())
            .disabled(isSaving || trimmedName.isEmpty)
            .opacity(trimmedName.isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.top, AthlyTheme.Space.s3)
        .padding(.bottom, AthlyTheme.Space.s2)
        .background(AthlyTheme.Color.bg.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(AthlyTheme.Color.border).frame(height: 1)
        }
    }

    // MARK: - Ações

    private func hydrate() {
        name = profile?.name ?? ""
        gender = profile?.gender ?? ""
        weightKg = profile?.weight.map { Int($0.rounded()) }
        heightCm = profile?.height.map { Int($0.rounded()) }
        restingHeartRate = profile?.restingHeartRate
        maxHeartRate = suggestedMaximum ?? profile?.maxHeartRate
        birthDate = profile?.dateOfBirth.flatMap { Self.birthDateFormatter.date(from: String($0.prefix(10))) }
    }

    private func save() async {
        guard trimmedName.count >= 2 else {
            errorMessage = String(localized: "Informe seu nome completo.")
            return
        }
        if let resting = restingHeartRate, let maximum = maxHeartRate, resting >= maximum {
            errorMessage = String(localized: "A FC de repouso precisa ser menor que a FC máxima.")
            return
        }

        isSaving = true
        errorMessage = nil

        let request = UpdateProfileRequest(
            name: trimmedName,
            weight: weightKg.map(Double.init),
            height: heightCm.map(Double.init),
            dateOfBirth: birthDate.map { Self.birthDateFormatter.string(from: $0) },
            gender: gender.isEmpty ? nil : gender,
            restingHeartRate: restingHeartRate,
            maxHeartRate: maxHeartRate,
            clearRestingHeartRate: restingHeartRate == nil && profile?.restingHeartRate != nil,
            clearMaxHeartRate: maxHeartRate == nil && profile?.maxHeartRate != nil
        )

        do {
            let updated = try await APIClient.shared.updateProfile(request)
            if let weight = updated.weight {
                UserMetrics.weightKg = weight
            }
            NotificationCenter.default.post(name: .athlyHeartRateChanged, object: nil)
            onSaved(updated)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }

        isSaving = false
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let birthDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

}

/// Stepper "− valor +" do design system. `value == nil` mostra "—" até o primeiro toque.
struct AthlyStepperField: View {
    @Binding var value: Int?
    let unit: String
    let defaultValue: Int
    let range: ClosedRange<Int>
    var step: Int = 1
    var accessibilityName: String?

    var body: some View {
        HStack(spacing: 0) {
            button(systemImage: "minus", delta: -step, label: String(localized: "Diminuir"))

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value.map(String.init) ?? "—")
                    .font(AthlyTheme.Typography.mono(17))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .contentTransition(.numericText())
                Text(unit)
                    .font(AthlyTheme.Typography.mono(12))
                    .foregroundStyle(AthlyTheme.Color.text3)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)

            button(systemImage: "plus", delta: step, label: String(localized: "Aumentar"))
        }
        .frame(height: 52)
        .background(AthlyTheme.Color.surface)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
        )
        .accessibilityValue(Text(value.map(String.init) ?? "—"))
    }

    private func button(systemImage: String, delta: Int, label: String) -> some View {
        Button {
            let current = value ?? defaultValue
            let next = value == nil ? defaultValue : current + delta
            value = min(max(next, range.lowerBound), range.upperBound)
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AthlyTheme.Color.text2)
                .frame(width: 44, height: 52)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(label) \(accessibilityName ?? unit)"))
    }
}
