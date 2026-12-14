import SwiftUI

struct AssessmentView: View {
    /// Nome exibido na tela final ("Plano pronto, Ana!"). Opcional.
    var userName: String = ""
    let onCompleted: () -> Void

    private enum Phase { case questions, building, done }
    private enum InputField: Hashable { case distance }

    // MARK: - Navigation state
    @State private var phase: Phase = .questions
    @State private var step = 0
    @State private var movingForward = true
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var buildProgress = 0
    @FocusState private var focusedInput: InputField?
    @State private var touchedInputs: Set<InputField> = []

    // MARK: - P3: Nível
    @State private var fitnessLevel = ""

    // MARK: - P4: Pace (seconds/km)
    @State private var paceSeconds = 345  // default 5:45/km

    // MARK: - P5: Objetivos
    @State private var objective = ""
    @State private var objectiveDistance = ""
    @State private var objectiveType = ""
    @State private var targetTimeText = ""

    // MARK: - P9: Dias disponíveis (último passo em ambos os finais)
    @State private var availableDays: Set<String> = ["monday", "tuesday", "wednesday", "friday", "saturday"]

    @State private var customDistance = ""
    @State private var useCustomGoal = false
    @State private var showGoalEditor = false
    @State private var guidedReview = AssessmentGoalDraft()
    @State private var editorDraft = AssessmentGoalDraft()
    @State private var interpretedText: String?
    @State private var interpretationWarnings: [String] = []
    @State private var lastGuidedSignature = ""
    @State private var reviewedGoal = AssessmentGoalDraft()
    private var steps: [Int] {
        useCustomGoal ? [0, 1, 5, 6] : (objective == "personal" ? [0, 1, 2, 3, 4, 5, 6] : [0, 1, 2, 5, 6])
    }
    private var currentStep: Int { steps[min(step, steps.count - 1)] }
    private var totalSteps: Int { steps.count }
    private var isLastStep: Bool { step == totalSteps - 1 }

    private let screenMeta: [(title: String, subtitle: String)] = [
        (String(localized: "Seu nível\nno momento"),       String(localized: "Seja honesto — vamos ajustar seus treinos")),
        (String(localized: "Seu pace\nconfortável"),       String(localized: "Ritmo em que você corre sentindo-se bem — sem forçar")),
        (String(localized: "Seus\nObjetivos"),             String(localized: "O que você quer alcançar correndo?")),
        (String(localized: "Sua\nDistância"),              String(localized: "Para qual distância você quer treinar?")),
        (String(localized: "Tipo de\nObjetivo"),           String(localized: "Como você quer que a IA monte seu treino?")),
    ]

    // MARK: - Body

    var body: some View {
        ZStack {
            OB.C.bg.ignoresSafeArea()
            switch phase {
            case .questions:
                questions.transition(.opacity)
            case .building:
                building.transition(.opacity)
            case .done:
                done.transition(.opacity)
            }
        }
        .foregroundStyle(OB.C.text)
        .animation(.easeOut(duration: 0.24), value: phase)
        .sheet(isPresented: $showGoalEditor) {
            CustomGoalEditor(draft: $editorDraft, interpretedText: $interpretedText, warnings: $interpretationWarnings, onGuided: returnToGuided) {
                let previousStep = currentStep
                if !useCustomGoal { guidedReview = reviewedGoal }
                useCustomGoal = true
                reviewedGoal = editorDraft
                step = steps.firstIndex(of: previousStep) ?? 2
                showGoalEditor = false
            }
        }
    }

    // MARK: - Perguntas

    private var questions: some View {
        OBScaffold {
            VStack(spacing: 0) {
                OBTopBar(onBack: step == 0 ? nil : { goBack() }) {
                    Text("\(step + 1)/\(totalSteps)")
                        .font(OB.font(14, .semibold).monospacedDigit())
                        .foregroundStyle(OB.C.text2)
                        .frame(minWidth: 44, alignment: .trailing)
                        .padding(.trailing, 8)
                        .accessibilityLabel(Text("Passo \(step + 1) de \(totalSteps)"))
                }
                OBProgressSegments(count: totalSteps, current: step)
                    .padding(.horizontal, OB.hPad)
                    .padding(.bottom, 16)
            }
        } content: {
            Group {
                OBHeader(title: Text(currentMeta.title), subtitle: Text(currentMeta.subtitle))
                stepContent
            }
            .id(currentStep)
            .transition(.asymmetric(
                insertion: .offset(x: movingForward ? 24 : -24).combined(with: .opacity),
                removal: .opacity
            ))

            if let errorMessage {
                OBBanner(message: errorMessage).padding(.top, 16)
            }
        } footer: {
            HStack(spacing: 4) {
                OBLinkButton(text: useCustomGoal ? Text("Editar meu objetivo") : Text("Escrever meu objetivo")) {
                    showGoalEditor = true
                }
                if useCustomGoal {
                    Text("·").foregroundStyle(OB.C.text3)
                    OBLinkButton("Voltar ao guiado") { returnToGuided() }
                }
            }
            .frame(maxWidth: .infinity)
            .disabled(isSubmitting)

            OBPrimaryButton(text: isLastStep ? Text("Gerar meu plano") : Text("Continuar"), action: advance)
                .disabled(isSubmitting || !canContinue)
        }
        .onChange(of: focusedInput) { current in
            if current != .distance, !customDistance.isEmpty { touchedInputs.insert(.distance) }
        }
    }

    // O passo de dias é sempre o último e seu índice varia por caminho (3 fitness / 5 pessoal),
    // então não pode ser indexado direto em `screenMeta` (índice trocado/fora de faixa).
    private var currentMeta: (title: String, subtitle: String) {
        if currentStep == 5 {
            return (String(localized: "Seus dias\nde treino"), String(localized: "Quais dias da semana você quer treinar?"))
        }
        if currentStep == 6 { return (String(localized: "Revise seu objetivo"), String(localized: "Confira os detalhes antes de criar seus treinos")) }
        return screenMeta[currentStep]
    }

    // MARK: - Step router

    @ViewBuilder
    private var stepContent: some View {
        switch currentStep {
        case 0: step4
        case 1: step5
        case 2: step6
        case 3: stepDistancia
        case 4: stepTipo
        case 5: stepDays
        default: GoalDraftFields(draft: $reviewedGoal)
        }
    }

    // MARK: - Navegação

    private func goBack() {
        guard step > 0, !isSubmitting else { return }
        movingForward = false
        withAnimation(.easeOut(duration: 0.24)) { step -= 1 }
    }

    private func advance() {
        guard canContinue, !isSubmitting else { return }
        focusedInput = nil
        if isLastStep {
            Task { await submit() }
            return
        }
        if steps[step + 1] == 6 {
            let signature = [objective, objectiveDistance, customDistance, objectiveType, targetTimeText].joined(separator: "|")
            if !useCustomGoal && signature != lastGuidedSignature {
                lastGuidedSignature = signature
                reviewedGoal.summary = objective == "personal" ? String(localized: "Completar a distância e evoluir na corrida") : String(localized: "Melhorar fitness e endurance")
                let distances = ["5k": "5km", "10k": "10km", "half": "21.0975km", "42k": "42.195km"]
                reviewedGoal.targetDistance = objective == "personal" ? (distances[objectiveDistance] ?? customDistance.replacingOccurrences(of: ",", with: ".") + "km") : nil
                reviewedGoal.targetTime = objective == "personal" && objectiveType == "target_time" ? targetTimeText : nil
            }
        }
        movingForward = true
        withAnimation(.easeOut(duration: 0.24)) { step += 1 }
    }

    private func returnToGuided() {
        guard useCustomGoal else { return }
        let previousStep = currentStep
        useCustomGoal = false
        reviewedGoal = guidedReview
        step = previousStep < 2 ? previousStep : 2
    }

    private var customDistanceIsValid: Bool {
        guard let value = Double(customDistance.replacingOccurrences(of: ",", with: ".")) else { return false }
        return value.isFinite && value > 0
    }

    private var targetTimeIsValid: Bool {
        AssessmentGoalDraft(summary: "goal", targetTime: targetTimeText.isEmpty ? "invalid" : targetTimeText).isValid
    }

    private var canContinue: Bool {
        switch currentStep {
        case 0: return !fitnessLevel.isEmpty
        case 2: return !objective.isEmpty
        case 3:
            if objectiveDistance == "custom" || objectiveDistance == "ultra" { return customDistanceIsValid }
            return !objectiveDistance.isEmpty
        case 4:
            return !objectiveType.isEmpty && (objectiveType != "target_time" || targetTimeIsValid)
        case 5: return !availableDays.isEmpty
        case 6: return reviewedGoal.isValid
        default: return true
        }
    }

    // MARK: - Submit

    @MainActor
    private func submit() async {
        guard !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        buildProgress = 0
        phase = .building

        let request = AssessmentSubmissionRequest(
            goal: reviewedGoal,
            gender: nil,
            weight: nil,
            height: nil,
            restingHeartRate: nil,
            maxHeartRate: nil,
            motivations: [],
            runningFrequency: nil,
            fitnessLevel: fitnessLevel.isEmpty ? nil : fitnessLevel,
            comfortPaceSeconds: paceSeconds,
            objective: objective.isEmpty ? nil : objective,
            objectiveDistance: objectiveDistance.isEmpty ? nil : objectiveDistance,
            objectiveType: objectiveType.isEmpty ? nil : objectiveType,
            targetTime: targetTimeText.isEmpty ? nil : targetTimeText,
            availableDays: Self.weekdays.map(\.key).filter { availableDays.contains($0) },
            termsAccepted: true
        )

        // A checklist de "Montando seu plano" anda em paralelo ao envio (duração mínima ~3 s).
        let checklist = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            for item in 1...Self.buildSteps.count {
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.16)) { buildProgress = item }
                try? await Task.sleep(nanoseconds: 700_000_000)
            }
        }

        do {
            try await APIClient.shared.submitAssessment(request)
            await checklist.value
            OB.haptic(.success)
            phase = .done
        } catch {
            checklist.cancel()
            OB.haptic(.error)
            errorMessage = error.localizedDescription
            phase = .questions
        }
        isSubmitting = false
    }
}

// MARK: - Montando o plano / Plano pronto

private extension AssessmentView {
    static let buildSteps: [String] = [
        String(localized: "Analisando seu nível e ritmo"),
        String(localized: "Calculando zonas de ritmo"),
        String(localized: "Distribuindo os treinos na semana"),
    ]

    var building: some View {
        VStack(spacing: 0) {
            BuildingRing()
                .padding(.bottom, 24)
            Text("Montando seu plano…")
                .font(OB.font(24, .bold))
                .padding(.bottom, 20)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(Self.buildSteps.enumerated()), id: \.offset) { index, label in
                    let isDone = index < buildProgress
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 19))
                            .foregroundStyle(isDone ? OB.C.success : OB.C.text3)
                        Text(label)
                            .font(OB.font(16))
                            .foregroundStyle(isDone ? OB.C.text : OB.C.text3)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(isDone ? Text("Concluído") : Text(""))
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var doneTitle: Text {
        let first = userName.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? Text("Plano pronto!") : Text("Plano pronto, \(first)!")
    }

    var done: some View {
        OBScaffold {
            Color.clear.frame(height: 52)
        } content: {
            OBSuccessHeader(
                title: doneTitle,
                message: Text("Sua primeira semana está sendo gerada agora. Você pode mudar tudo depois no Perfil.")
            )
            .padding(.top, 32)

            summary.padding(.top, 24)
        } footer: {
            OBPrimaryButton("Ver meu plano", action: onCompleted)
        }
    }

    var summaryRows: [(String, String)] {
        var rows: [(String, String)] = []
        if let level = Self.levelItems.first(where: { $0.value == fitnessLevel }) {
            rows.append((String(localized: "Nível"), level.name))
        }
        rows.append((String(localized: "Pace confortável"), "\(paceSeconds / 60):\(String(format: "%02d", paceSeconds % 60)) /km"))

        let objectiveLabel: String
        if useCustomGoal {
            objectiveLabel = reviewedGoal.summary
        } else {
            objectiveLabel = objective == "fitness" ? String(localized: "Fitness e endurance") : String(localized: "Objetivo pessoal")
        }
        rows.append((String(localized: "Objetivo"), objectiveLabel))

        if let distance = reviewedGoal.targetDistance, !distance.isEmpty {
            rows.append((String(localized: "Distância"), Self.distanceLabel(distance)))
        }
        if useCustomGoal || objective == "personal" {
            if let time = reviewedGoal.targetTime, !time.isEmpty {
                rows.append((String(localized: "Tipo"), String(localized: "Tempo alvo · \(time)")))
            } else {
                rows.append((String(localized: "Tipo"), String(localized: "Workload pela IA")))
            }
        }
        let days = Self.weekdays.filter { availableDays.contains($0.key) }.map(\.label).joined(separator: ", ")
        rows.append((String(localized: "Dias"), days))
        return rows
    }

    static func distanceLabel(_ raw: String) -> String {
        let known = ["5km": "5K", "10km": "10K", "21.0975km": String(localized: "Meia maratona"), "42.195km": String(localized: "Maratona")]
        if let label = known[raw.lowercased()] { return label }
        let numeric = raw.lowercased().replacingOccurrences(of: "km", with: "").trimmingCharacters(in: .whitespaces)
        guard let km = Double(numeric.replacingOccurrences(of: ",", with: ".")) else { return raw }
        return km.formatted(.number.precision(.fractionLength(0...2))) + " km"
    }

    var summary: some View {
        let rows = summaryRows
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(row.0)
                        .font(OB.font(14))
                        .foregroundStyle(OB.C.text2)
                        .fixedSize()
                    Text(row.1)
                        .font(OB.font(14, .semibold))
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
                if index < rows.count - 1 {
                    Rectangle().fill(OB.C.border).frame(height: 1)
                }
            }
        }
        .padding(.horizontal, 16)
        .athlyCard()
    }
}

private struct BuildingRing: View {
    @State private var spinning = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: 4)
            Circle()
                .trim(from: 0, to: 0.25)
                .stroke(OB.C.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(spinning ? 360 : 0))
        }
        .frame(width: 72, height: 72)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { spinning = true }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - P4: Nível

private extension AssessmentView {
    struct LevelItem {
        let rank: Int; let name: String; let desc: String; let value: String
    }

    static let levelItems: [LevelItem] = [
        .init(rank: 1, name: String(localized: "Começando"),     desc: String(localized: "Nunca corri de forma consistente"),       value: "beginning"),
        .init(rank: 2, name: String(localized: "Iniciante"),     desc: String(localized: "Consigo correr até 5 km"),                value: "beginner"),
        .init(rank: 3, name: String(localized: "Hobby"),         desc: String(localized: "Corro 10 km sem problema"),               value: "hobby"),
        .init(rank: 4, name: String(localized: "Intermediário"), desc: String(localized: "Participo de provas com preparação"),     value: "intermediate"),
        .init(rank: 5, name: String(localized: "Avançado"),      desc: String(localized: "Treino estruturado, meia-maratona+"),     value: "advanced"),
        .init(rank: 6, name: String(localized: "Pro"),           desc: String(localized: "Corrida é meu esporte principal"),        value: "pro"),
    ]

    var step4: some View {
        VStack(spacing: 8) {
            ForEach(Self.levelItems, id: \.value) { item in
                OBOptionRow(title: item.name, detail: item.desc, selected: fitnessLevel == item.value) {
                    LevelMeter(rank: item.rank, isSelected: fitnessLevel == item.value)
                } action: {
                    fitnessLevel = item.value
                }
            }
        }
    }
}

// MARK: - P5: Pace Confortável

private extension AssessmentView {
    // Faixa de minutos exibida no drum picker (3:00 a 15:59 /km cobre do elite ao caminhando).
    private static let paceMinuteRange = 3...15

    // Bindings que decompõem/recompõem `paceSeconds` (fonte da verdade) nos dois cilindros.
    private var paceMinutesBinding: Binding<Int> {
        Binding(
            get: { paceSeconds / 60 },
            set: { paceSeconds = $0 * 60 + (paceSeconds % 60) }
        )
    }

    private var paceSecondsBinding: Binding<Int> {
        Binding(
            get: { paceSeconds % 60 },
            set: { paceSeconds = (paceSeconds / 60) * 60 + $0 }
        )
    }

    var paceLabel: String {
        "\(paceSeconds / 60):\(String(format: "%02d", paceSeconds % 60))"
    }

    var step5: some View {
        VStack(spacing: 0) {
            VStack(spacing: 2) {
                (Text(paceLabel)
                    .font(OB.mono(44, .bold))
                 + Text(" min / km")
                    .font(OB.font(16, .semibold))
                    .foregroundColor(OB.C.text2))
                    .tracking(-0.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text("Pace confortável"))
            .accessibilityValue(Text(verbatim: "\(paceLabel) min/km"))
            .padding(.bottom, 12)

            HStack(spacing: 8) {
                paceWheel(selection: paceMinutesBinding, values: Array(Self.paceMinuteRange), label: Text("Minutos por quilômetro")) { "\($0)" }
                Text(":")
                    .font(OB.font(28, .bold))
                    .foregroundStyle(OB.C.text2)
                    .accessibilityHidden(true)
                paceWheel(selection: paceSecondsBinding, values: Array(0..<60), label: Text("Segundos por quilômetro")) { String(format: "%02d", $0) }
            }

            Text("Gire os cilindros para ajustar seu ritmo")
                .font(OB.font(12))
                .foregroundStyle(OB.C.text2)
                .padding(.top, 16)
        }
        .frame(maxWidth: .infinity)
    }

    func paceWheel(selection: Binding<Int>, values: [Int], label: Text, width: CGFloat = 96, height: CGFloat = 176,
                   format: @escaping (Int) -> String) -> some View {
        Picker(selection: selection) {
            ForEach(values, id: \.self) { value in
                Text(format(value))
                    .font(OB.mono(24))
                    .foregroundStyle(OB.C.text)
                    .tag(value)
            }
        } label: {
            label
        }
        .pickerStyle(.wheel)
        .frame(width: width, height: height)
        .clipped()
    }
}

// MARK: - P6: Objetivos

private extension AssessmentView {
    struct ObjectiveCard {
        let icon: String; let iconColor: Color; let title: String; let subtitle: String
        let value: String; let iconBg: Color
    }

    static let objectiveCards: [ObjectiveCard] = [
        .init(icon: "target", iconColor: AthlyTheme.Color.primaryInk,
              title: String(localized: "Objetivo pessoal"),
              subtitle: String(localized: "Definido por mim mesmo"),
              value: "personal", iconBg: AthlyTheme.Color.primarySoft),
        .init(icon: "chart.line.uptrend.xyaxis", iconColor: AthlyTheme.Color.success,
              title: String(localized: "Melhorar fitness e endurance"),
              subtitle: String(localized: "Evoluir sem meta específica"),
              value: "fitness",  iconBg: AthlyTheme.Color.successSoft),
    ]

    var step6: some View {
        VStack(spacing: 8) {
            ForEach(Self.objectiveCards, id: \.value) { card in
                OBOptionRow(title: card.title, detail: card.subtitle, selected: objective == card.value) {
                    OBIconTile(systemName: card.icon, color: card.iconColor, background: card.iconBg)
                } action: {
                    withAnimation(.easeOut(duration: 0.2)) {
                        objective = card.value
                        if card.value == "fitness" {
                            objectiveDistance = ""
                            objectiveType = ""
                            targetTimeText = ""
                        }
                    }
                }
            }
        }
    }
}

// MARK: - P7: Distância (personal path)

private extension AssessmentView {
    struct DistanceItem {
        let label: String; let description: String; let value: String
    }

    static let distanceItems: [DistanceItem] = [
        .init(label: "5K",                              description: String(localized: "5 quilômetros"),  value: "5k"),
        .init(label: "10K",                             description: String(localized: "10 quilômetros"), value: "10k"),
        .init(label: String(localized: "Meia"),         description: String(localized: "21 quilômetros"), value: "half"),
        .init(label: String(localized: "Maratona"),     description: String(localized: "42 quilômetros"), value: "42k"),
        .init(label: String(localized: "Ultra"),        description: String(localized: "Mais de 42 km"),  value: "ultra"),
        .init(label: String(localized: "Outra"),        description: String(localized: "Escolha quantos km"), value: "custom"),
    ]

    var stepDistancia: some View {
        VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                ForEach(Self.distanceItems, id: \.value) { item in
                    let selected = objectiveDistance == item.value
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { objectiveDistance = item.value }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.label)
                                .font(OB.font(22, .heavy))
                                .tracking(-0.4)
                                .foregroundStyle(OB.C.text)
                            Text(item.description)
                                .font(OB.font(14))
                                .foregroundStyle(OB.C.text2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .obChoice(selected: selected, minHeight: 84)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }

            if objectiveDistance == "custom" || objectiveDistance == "ultra" {
                OBTextField(
                    label: Text("Distância em km"),
                    text: $customDistance,
                    placeholder: String(localized: "Ex.: 15"),
                    kind: .decimal,
                    error: touchedInputs.contains(.distance) && !customDistanceIsValid
                        ? String(localized: "Informe uma distância maior que 0 km.") : nil,
                    suffix: Text("km"),
                    focus: $focusedInput,
                    field: .distance
                )
                .transition(.opacity)
            }
        }
    }
}

// MARK: - P8: Tipo de Objetivo (personal path)

private extension AssessmentView {
    struct ObjectiveTypeItem {
        let icon: String; let iconColor: Color; let title: String; let description: String; let value: String; let iconBg: Color
    }

    static let objectiveTypeItems: [ObjectiveTypeItem] = [
        .init(icon: "sparkles", iconColor: AthlyTheme.Color.violetText,
              title: String(localized: "Workload adaptado pela IA"),
              description: String(localized: "A IA define a carga com base na sua evolução"),
              value: "workload", iconBg: AthlyTheme.Color.violetSoft),
        .init(icon: "stopwatch", iconColor: AthlyTheme.Color.warn,
              title: String(localized: "Tempo alvo"),
              description: String(localized: "Defina um tempo e a IA cria um plano para você bater"),
              value: "target_time", iconBg: AthlyTheme.Color.warnSoft),
    ]

    var stepTipo: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 8) {
                ForEach(Self.objectiveTypeItems, id: \.value) { item in
                    OBOptionRow(title: item.title, detail: item.description, selected: objectiveType == item.value) {
                        OBIconTile(systemName: item.icon, color: item.iconColor, background: item.iconBg)
                    } action: {
                        withAnimation(.easeOut(duration: 0.2)) {
                            objectiveType = item.value
                            if item.value == "target_time" {
                                if targetTimeText.isEmpty { setTargetTime(seconds: suggestedTargetSeconds) }
                            } else {
                                targetTimeText = ""
                            }
                        }
                    }
                }
            }

            if objectiveType == "target_time" {
                targetTimePicker
                    .transition(.opacity)
            }
        }
    }

    // MARK: Tempo alvo (cilindros h : mm : ss)

    /// Sugestão inicial: distância escolhida × pace confortável, arredondada ao minuto.
    var suggestedTargetSeconds: Int {
        let km: Double
        switch objectiveDistance {
        case "5k": km = 5
        case "10k": km = 10
        case "half": km = 21.0975
        case "42k": km = 42.195
        default: km = Double(customDistance.replacingOccurrences(of: ",", with: ".")) ?? 10
        }
        let raw = Int((Double(paceSeconds) * km / 60).rounded()) * 60
        return min(max(raw, 60), Self.maxTargetSeconds)
    }

    static let maxTargetSeconds = 23 * 3600 + 59 * 60 + 59

    var targetTimeSeconds: Int {
        let parts = targetTimeText.split(separator: ":").compactMap { Int($0) }
        switch parts.count {
        case 3: return parts[0] * 3600 + parts[1] * 60 + parts[2]
        case 2: return parts[0] * 60 + parts[1]
        default: return 0
        }
    }

    func setTargetTime(seconds: Int) {
        let h = seconds / 3600, m = seconds % 3600 / 60, s = seconds % 60
        targetTimeText = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    func targetComponent(_ unit: Int, modulo: Int) -> Binding<Int> {
        Binding(
            get: { targetTimeSeconds / unit % modulo },
            set: { newValue in
                let current = targetTimeSeconds / unit % modulo
                setTargetTime(seconds: targetTimeSeconds + (newValue - current) * unit)
            }
        )
    }

    var targetTimePicker: some View {
        VStack(spacing: 0) {
            Text(verbatim: targetTimeText)
                .font(OB.mono(40, .bold))
                .foregroundStyle(OB.C.text)
                .tracking(-0.5)
                .accessibilityLabel(Text("Tempo alvo"))
                .accessibilityValue(Text(verbatim: targetTimeText))
                .padding(.bottom, 4)

            HStack(spacing: 4) {
                targetWheel(targetComponent(3600, modulo: 24), values: Array(0..<24), unit: "h",
                            label: Text("Horas")) { "\($0)" }
                colon
                targetWheel(targetComponent(60, modulo: 60), values: Array(0..<60), unit: "min",
                            label: Text("Minutos")) { String(format: "%02d", $0) }
                colon
                targetWheel(targetComponent(1, modulo: 60), values: Array(0..<60), unit: "s",
                            label: Text("Segundos")) { String(format: "%02d", $0) }
            }

            if !targetTimeIsValid {
                OBFieldError(message: String(localized: "Escolha um tempo maior que zero."))
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var colon: some View {
        Text(":")
            .font(OB.font(24, .bold))
            .foregroundStyle(OB.C.text2)
            .padding(.bottom, 22)
            .accessibilityHidden(true)
    }

    private func targetWheel(_ selection: Binding<Int>, values: [Int], unit: String, label: Text,
                             format: @escaping (Int) -> String) -> some View {
        VStack(spacing: 4) {
            paceWheel(selection: selection, values: values, label: label, width: 84, height: 140, format: format)
            Text(verbatim: unit)
                .font(OB.font(13, .semibold))
                .foregroundStyle(OB.C.text2)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - P9: Dias disponíveis (último passo em ambos os finais)

private extension AssessmentView {
    // Chaves em inglês minúsculo (contrato do backend / planner); rótulos pt-BR.
    static let weekdays: [(key: String, label: String)] = [
        ("sunday",    String(localized: "Dom")),
        ("monday",    String(localized: "Seg")),
        ("tuesday",   String(localized: "Ter")),
        ("wednesday", String(localized: "Qua")),
        ("thursday",  String(localized: "Qui")),
        ("friday",    String(localized: "Sex")),
        ("saturday",  String(localized: "Sáb")),
    ]

    var stepDays: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(Self.weekdays, id: \.key) { day in
                    dayToggle(key: day.key, label: day.label)
                }
            }

            Text("Selecione ao menos um dia — você pode ajustar depois no perfil.")
                .font(OB.font(12))
                .foregroundStyle(OB.C.text2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)

            if !availableDays.isEmpty {
                Text(availableDays.count == 1
                     ? String(localized: "1 dia por semana")
                     : String(localized: "\(availableDays.count) dias por semana"))
                    .font(OB.font(12))
                    .foregroundStyle(OB.C.success)
                    .padding(.top, 6)
            }
        }
    }

    func dayToggle(key: String, label: String) -> some View {
        let selected = availableDays.contains(key)
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                if selected { availableDays.remove(key) } else { availableDays.insert(key) }
            }
        } label: {
            Text(label)
                .font(OB.font(14, .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(OB.C.text)
                .obChoice(selected: selected, minHeight: 64)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Revisão do objetivo

private struct GoalDraftFields: View {
    @Binding var draft: AssessmentGoalDraft
    @FocusState private var focused: Field?

    private enum Field: Hashable { case summary, distance, time, eventName }

    private func optional(_ key: WritableKeyPath<AssessmentGoalDraft, String?>) -> Binding<String> {
        Binding(get: { draft[keyPath: key] ?? "" }, set: { draft[keyPath: key] = $0.isEmpty ? nil : $0 })
    }
    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd"; return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                label(Text("Descrição do objetivo"))
                TextField("", text: $draft.summary, prompt: Text("Seu objetivo").foregroundColor(OB.C.text3), axis: .vertical)
                    .lineLimit(3...6)
                    .font(OB.font(16))
                    .focused($focused, equals: .summary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .obControl(focused: focused == .summary)
                    .onChange(of: draft.summary) { value in draft.summary = String(value.prefix(500)) }
            }

            OBTextField(
                label: Text("Distância em km ") + Text("(opcional)").foregroundColor(OB.C.text2).fontWeight(.medium),
                text: Binding(
                    get: { (draft.targetDistance ?? "").replacingOccurrences(of: "km", with: "") },
                    set: { draft.targetDistance = $0.isEmpty ? nil : $0.replacingOccurrences(of: ",", with: ".") + "km" }
                ),
                placeholder: String(localized: "Ex.: 4 ou 30"),
                kind: .decimal,
                suffix: Text("km"),
                focus: $focused,
                field: .distance
            )

            OBTextField(
                label: Text("Tempo alvo ") + Text("(opcional)").foregroundColor(OB.C.text2).fontWeight(.medium),
                text: optional(\.targetTime),
                placeholder: String(localized: "MM:SS ou HH:MM:SS"),
                kind: .numbersAndPunctuation,
                focus: $focused,
                field: .time
            )

            Toggle(isOn: Binding(
                get: { draft.eventDate != nil },
                set: { enabled in
                    if enabled {
                        // Preserve the local civil date while keeping the wire format timezone-free.
                        let parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(secondsFromGMT: 0)!
                        draft.eventDate = Self.dateFormatter.string(from: utc.date(from: parts)!)
                    } else { draft.eventDate = nil; draft.eventName = nil }
                }
            )) {
                Text("Tenho uma prova marcada").font(OB.font(16, .semibold))
            }
            .tint(OB.C.primary)
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .obControl()

            if draft.eventDate != nil {
                HStack {
                    Text("Data da prova").font(OB.font(16))
                    Spacer()
                    DatePicker("", selection: Binding(
                        get: { Self.dateFormatter.date(from: draft.eventDate ?? "") ?? Date() },
                        set: { draft.eventDate = Self.dateFormatter.string(from: $0) }
                    ), displayedComponents: .date)
                    .labelsHidden()
                    .tint(OB.C.primary)
                    .environment(\.timeZone, TimeZone(secondsFromGMT: 0)!)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .obControl()

                OBTextField(
                    label: Text("Nome da prova ") + Text("(opcional)").foregroundColor(OB.C.text2).fontWeight(.medium),
                    text: optional(\.eventName),
                    focus: $focused,
                    field: .eventName
                )
                .onChange(of: draft.eventName) { value in draft.eventName = value.map { String($0.prefix(200)) } }
            }

            if !draft.isValid {
                OBFieldError(message: String(localized: "Confira a descrição, a distância e o formato do tempo."))
            }
        }
        .foregroundStyle(OB.C.text)
    }

    private func label(_ text: Text) -> some View {
        text.font(OB.font(14, .semibold)).foregroundStyle(OB.C.text)
    }
}

// MARK: - Objetivo escrito (interpretado pela IA)

private struct CustomGoalEditor: View {
    @Binding var draft: AssessmentGoalDraft
    @Binding var interpretedText: String?
    @Binding var warnings: [String]
    let onGuided: () -> Void
    let onUse: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var interpreted = false
    @State private var loading = false
    @State private var errorMessage: String?
    @FocusState private var editorFocused: Bool

    var body: some View {
        NavigationStack {
            OBScaffold {
                HStack {
                    Spacer()
                    Button("Fechar") { dismiss() }
                        .font(OB.font(16, .medium))
                        .foregroundStyle(OB.C.primaryInk)
                        .frame(minHeight: 44)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
            } content: {
                OBHeader(
                    title: Text("Meu objetivo"),
                    subtitle: Text("Escreva o que você quer alcançar correndo")
                )

                VStack(alignment: .leading, spacing: 6) {
                    ZStack(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("Ex.: Quero correr 4 km sem parar ou completar uma prova de 30 km.")
                                .font(OB.font(16))
                                .foregroundStyle(OB.C.text3)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .allowsHitTesting(false)
                        }
                        TextEditor(text: $text)
                            .font(OB.font(16))
                            .scrollContentBackground(.hidden)
                            .focused($editorFocused)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 4)
                            .disabled(loading)
                            .onChange(of: text) { value in
                                text = String(value.prefix(500))
                                if draft.rawText != text { draft.rawText = text; interpreted = false }
                            }
                    }
                    .frame(minHeight: 112)
                    .obControl(focused: editorFocused)

                    Text("\(text.count)/500")
                        .font(OB.font(12).monospacedDigit())
                        .foregroundStyle(OB.C.text2)
                }

                OBPrimaryButton("Interpretar objetivo", isLoading: loading, kind: interpreted ? .secondary : .primary) {
                    editorFocused = false
                    Task { await interpret() }
                }
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .padding(.top, 16)

                if let errorMessage {
                    OBBanner(message: errorMessage).padding(.top, 16)
                }
                ForEach(Array(warnings.enumerated()), id: \.offset) { _, warning in
                    Label(warning, systemImage: "info.circle")
                        .font(OB.font(12))
                        .foregroundStyle(OB.C.text2)
                        .padding(.top, 8)
                }
                if interpreted {
                    GoalDraftFields(draft: $draft).padding(.top, 24)
                }
            } footer: {
                if interpreted {
                    OBPrimaryButton("Usar este objetivo", action: onUse)
                        .disabled(!draft.isValid || loading)
                }
                OBLinkButton("Continuar pelo guiado") { onGuided(); dismiss() }
                    .frame(maxWidth: .infinity)
            }
            .onAppear { text = draft.rawText ?? ""; interpreted = draft.isValid && interpretedText == text }
        }
    }

    @MainActor private func interpret() async {
        loading = true; errorMessage = nil
        defer { loading = false }
        do {
            let response = try await APIClient.shared.interpretGoal(text)
            draft = response.goal; warnings = response.warnings; interpretedText = text; interpreted = true
        } catch { errorMessage = error.localizedDescription }
    }
}

/// Medidor de 6 barras crescentes: mostra a ordem dos níveis sem gastar uma cor por nível.
private struct LevelMeter: View {
    let rank: Int
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(1...6, id: \.self) { step in
                Capsule()
                    .fill(step <= rank
                          ? (isSelected ? AthlyTheme.Color.primary : AthlyTheme.Color.text2)
                          : AthlyTheme.Color.card2)
                    .frame(width: 3, height: CGFloat(4 + step * 2))
            }
        }
        .frame(width: 28, height: 16, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
