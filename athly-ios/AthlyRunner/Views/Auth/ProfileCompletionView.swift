import SwiftUI

struct ProfileCompletionView: View {
    @EnvironmentObject var authViewModel: AuthViewModel

    private enum Field: Hashable { case name }

    @State private var name         = ""
    @State private var gender       = ""
    @State private var birthDate    = Calendar.current.date(byAdding: .year, value: -25, to: Date()) ?? Date()
    @State private var weightKg     = 70
    @State private var heightCm     = 175
    @State private var nameTouched  = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @FocusState private var focused: Field?

    private static let birthDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let birthDateRange: ClosedRange<Date> = {
        let cal = Calendar.current
        let now = Date()
        return cal.date(byAdding: .year, value: -100, to: now)!...cal.date(byAdding: .year, value: -5, to: now)!
    }()

    private var nameError: String? { nameTouched ? OBValidation.name(name) : nil }

    private static let genders: [(label: String, value: String)] = [
        (String(localized: "Masculino"), "male"),
        (String(localized: "Feminino"), "female"),
        (String(localized: "Outro"), "other")
    ]

    var body: some View {
        OBScaffold {
            Color.clear.frame(height: 52)
        } content: {
            OBHeader(title: Text("Seus dados"), subtitle: Text("A IA usa esses dados para personalizar seu plano"))

            VStack(alignment: .leading, spacing: 16) {
                OBTextField(label: Text("Nome"), text: $name, kind: .name,
                            error: nameError, focus: $focused, field: .name)
                    .submitLabel(.done)

                genderSection
                birthDateSection

                VStack(spacing: 0) {
                    drumRow(label: Text("Peso"), selection: $weightKg, range: 30...200, unit: Text("kg"))
                    Rectangle().fill(OB.C.borderMid).frame(height: 1)
                    drumRow(label: Text("Altura"), selection: $heightCm, range: 100...250, unit: Text("cm"))
                }
                .overlay(alignment: .top) { Rectangle().fill(OB.C.borderMid).frame(height: 1) }
                .overlay(alignment: .bottom) { Rectangle().fill(OB.C.borderMid).frame(height: 1) }

                if let errorMessage {
                    OBBanner(message: errorMessage)
                }
            }
        } footer: {
            OBPrimaryButton("Continuar", systemImage: "arrow.right", isLoading: isSubmitting) {
                Task { await submit() }
            }
        }
        .onAppear { if name.isEmpty { name = authViewModel.userName } }
        .onChange(of: focused) { current in if current == nil, !name.isEmpty { nameTouched = true } }
    }

    // MARK: - Gênero

    private var genderSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Gênero")
                .font(OB.font(14, .semibold))
            HStack(spacing: 8) {
                ForEach(Self.genders, id: \.value) { option in
                    let selected = gender == option.value
                    Button { gender = option.value } label: {
                        Text(option.label)
                            .font(OB.font(16, .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(OB.C.text)
                            .padding(.horizontal, 8)
                            .obChoice(selected: selected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    // MARK: - Data de nascimento

    private var birthDateSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Data de nascimento")
                .font(OB.font(14, .semibold))
            HStack {
                DatePicker("", selection: $birthDate, in: Self.birthDateRange, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .tint(OB.C.primary)
                Spacer(minLength: 0)
                Image(systemName: "calendar")
                    .font(.system(size: 16))
                    .foregroundStyle(OB.C.text2)
                    .accessibilityHidden(true)
            }
            .padding(.leading, 10)
            .padding(.trailing, 16)
            .frame(minHeight: 52)
            .obControl()
        }
    }

    // MARK: - Cilindros (peso / altura)

    private func drumRow(label: Text, selection: Binding<Int>, range: ClosedRange<Int>, unit: Text) -> some View {
        HStack(spacing: 12) {
            label
                .font(OB.font(16, .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
            Picker(selection: selection) {
                ForEach(range, id: \.self) { value in
                    Text("\(value)")
                        .font(OB.mono(22))
                        .foregroundStyle(OB.C.text)
                        .tag(value)
                }
            } label: {
                label
            }
            .pickerStyle(.wheel)
            .frame(width: 84, height: 132)
            .clipped()
            unit
                .font(OB.font(14, .semibold))
                .foregroundStyle(OB.C.text2)
                .frame(minWidth: 48, alignment: .leading)
        }
        .padding(.vertical, 8)
    }

    // MARK: - Submit

    @MainActor
    private func submit() async {
        nameTouched = true
        guard nameError == nil else {
            focused = .name
            OB.haptic(.error)
            return
        }
        focused = nil
        isSubmitting = true
        errorMessage = nil
        do {
            let request = UpdateProfileRequest(
                name: name.trimmingCharacters(in: .whitespaces),
                weight: Double(weightKg),
                height: Double(heightCm),
                dateOfBirth: Self.birthDateFormatter.string(from: birthDate),
                gender: gender.isEmpty ? nil : gender
            )
            let profile = try await APIClient.shared.updateProfile(request)
            UserMetrics.weightKg = profile.weight ?? 0
            authViewModel.applyProfile(profile)
        } catch {
            errorMessage = error.localizedDescription
        }
        isSubmitting = false
    }
}
