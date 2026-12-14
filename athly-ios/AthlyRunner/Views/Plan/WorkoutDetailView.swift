import SwiftUI

struct WorkoutDetailView: View {
    let workout: WorkoutModel
    var onComplete: (() -> Void)? = nil
    /// Inicia a corrida deste treino (janela de 2 dias). Quando nil, o botão "Iniciar" não aparece.
    var onStart: ((WorkoutModel) -> Void)? = nil
    /// Pula o treino agendado. Quando nil, o botão "Pular" não aparece.
    var onSkip: (() -> Void)? = nil
    /// Desvincula a corrida de um treino concluído. Retorna `true` quando o servidor confirmou —
    /// aí esta tela é fechada e o treino reaparece como agendado na lista.
    var onUnlink: (() async -> Bool)? = nil

    @EnvironmentObject private var planVM: TrainingPlanViewModel
    private var currentWorkout: WorkoutModel {
        planVM.workout(id: workout.id) ?? workout
    }

    @Environment(\.dismiss) private var dismiss
    @State private var showUnlinkConfirmation = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AthlyTheme.Space.s5) {
                headerSection
                if let desc = currentWorkout.description, !desc.isEmpty {
                    descriptionSection(desc)
                }
                if let ws = currentWorkout.segments, !ws.segments.isEmpty {
                    segmentsSection(ws)
                } else if !currentWorkout.blocks.isEmpty {
                    blocksSection
                } else {
                    noBlocksCard
                }
                if (currentWorkout.status == .done || currentWorkout.status == .partial),
                   let distM = currentWorkout.actualDistanceMeters,
                   let durSec = currentWorkout.actualDurationSeconds {
                    runSummarySection(distanceM: distM, durationSec: durSec)
                }
                if currentWorkout.canStartNow, let onStart {
                    Button {
                        onStart(currentWorkout)
                    } label: {
                        HStack {
                            Image(systemName: "figure.run")
                            Text("Iniciar treino")
                        }
                    }
                    .buttonStyle(AthlyGradientButtonStyle())
                    .padding(.top, 8)
                }
                if currentWorkout.status == .scheduled, let onComplete {
                    if currentWorkout.canStartNow {
                        Button {
                            onComplete()
                        } label: {
                            HStack {
                                Image(systemName: "checkmark.circle.fill")
                                Text("Concluir treino")
                            }
                        }
                        .buttonStyle(AthlySecondaryButtonStyle())
                    } else {
                        Button {
                            onComplete()
                        } label: {
                            HStack {
                                Image(systemName: "checkmark.circle.fill")
                                Text("Concluir treino")
                            }
                        }
                        .buttonStyle(AthlyGradientButtonStyle())
                        .padding(.top, 8)
                    }
                }
                if currentWorkout.status == .scheduled, let onSkip {
                    Button {
                        onSkip()
                    } label: {
                        HStack {
                            Image(systemName: "forward.fill")
                            Text("Pular treino")
                        }
                    }
                    .buttonStyle(AthlyGhostButtonStyle())
                    .padding(.top, 8)
                }
                if currentWorkout.sportType == .running,
                   (currentWorkout.status == .done || currentWorkout.status == .partial),
                   let onComplete {
                    Button {
                        onComplete()
                    } label: {
                        HStack {
                            Image(systemName: "doc.badge.plus")
                            Text("Adicionar dados da corrida")
                        }
                    }
                    .buttonStyle(AthlySecondaryButtonStyle())
                    .padding(.top, 8)
                }
                // Sem filtro por modalidade: qualquer treino pode ter sido concluído por engano.
                if (currentWorkout.status == .done || currentWorkout.status == .partial), onUnlink != nil {
                    Button(role: .destructive) {
                        showUnlinkConfirmation = true
                    } label: {
                        HStack {
                            Image(systemName: "xmark.circle")
                            Text("Desvincular corrida")
                        }
                    }
                    .buttonStyle(AthlySecondaryButtonStyle())
                    .padding(.top, 8)
                }
            }
            .padding(AthlyTheme.Space.s4)
        }
        .athlyTabBarContentClearance()
        .background(AthlyTheme.Color.bg)
        .navigationTitle(currentWorkout.title)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Desvincular corrida?", isPresented: $showUnlinkConfirmation) {
            Button("Cancelar", role: .cancel) {}
            Button("Desvincular", role: .destructive) {
                Task {
                    if await onUnlink?() == true { dismiss() }
                }
            }
        } message: {
            Text("O treino volta para agendado e você poderá assinalar outra corrida. As métricas e o feedback enviados serão apagados.")
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if currentWorkout.isGoalAttempt == true {
                HStack(spacing: 6) {
                    Image(systemName: "target")
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityHidden(true)
                    Text("Treino-alvo")
                        .font(AthlyTheme.Typography.mono(12))
                        .textCase(.uppercase)
                }
                .foregroundStyle(AthlyTheme.Color.primary)
                .padding(.horizontal, AthlyTheme.Space.s3)
                .frame(height: 28)
                .background(AthlyTheme.Color.primarySoft)
                .overlay(Capsule().stroke(AthlyTheme.Color.primaryB, lineWidth: 1))
                .clipShape(Capsule())
            }
            HStack {
                SportBadgeView(sport: currentWorkout.sportType)
                Spacer()
                StatusBadgeView(status: currentWorkout.status)
            }
            Text(currentWorkout.parsedDate.formatted(date: .long, time: .omitted))
                .font(AthlyTheme.Typography.body(15))
                .foregroundStyle(AthlyTheme.Color.text2)
            if let intensity = currentWorkout.intensity {
                HStack(spacing: 8) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(AthlyTheme.Color.warn)
                        .accessibilityHidden(true)
                    Text("Intensidade")
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text2)
                    HStack(spacing: 3) {
                        ForEach(1...10, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(i <= Int(intensity) ? AthlyTheme.Color.warn : AthlyTheme.Color.card2)
                                .frame(width: 16, height: 5)
                        }
                    }
                    .accessibilityHidden(true)
                    Text("\(Int(intensity))/10")
                        .font(AthlyTheme.Typography.mono(13))
                        .foregroundStyle(AthlyTheme.Color.warn)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(AthlyTheme.Space.s4)
        .athlyCard()
    }

    private func descriptionSection(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Descrição")
                .font(AthlyTheme.Typography.label())
                .textCase(.uppercase)
                .foregroundStyle(AthlyTheme.Color.text3)
            Text(text)
                .font(AthlyTheme.Typography.body(14))
                .foregroundStyle(AthlyTheme.Color.text2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AthlyTheme.Space.s4)
        .athlyCard()
    }

    private func runSummarySection(distanceM: Double, durationSec: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sessão concluída")
                .font(AthlyTheme.Typography.label())
                .textCase(.uppercase)
                .foregroundStyle(AthlyTheme.Color.success)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                runStatCell(value: String(format: "%.1f km", distanceM / 1000), key: "Distância")
                runStatCell(value: formatRunDuration(durationSec), key: "Duração")
                if distanceM > 0 {
                    runStatCell(value: formatPaceStat(durationSec: durationSec, distanceM: distanceM), key: "Pace /km")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AthlyTheme.Space.s4)
        .background(AthlyTheme.Color.success.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                .stroke(AthlyTheme.Color.success.opacity(0.22), lineWidth: 1)
        )
    }

    private func runStatCell(value: String, key: LocalizedStringKey, valueColor: Color = AthlyTheme.Color.text1) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(AthlyTheme.Typography.mono(17))
                .foregroundStyle(valueColor)
            Text(key)
                .font(AthlyTheme.Typography.label())
                .textCase(.uppercase)
                .foregroundStyle(AthlyTheme.Color.text3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AthlyTheme.Space.s3)
        .padding(.vertical, AthlyTheme.Space.s2)
        .background(AthlyTheme.Color.card)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous)
                .stroke(AthlyTheme.Color.border, lineWidth: 1)
        )
    }

    private func formatRunDuration(_ sec: Double) -> String {
        let s = Int(sec)
        if s >= 3600 {
            return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        }
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func formatPaceStat(durationSec: Double, distanceM: Double) -> String {
        let secPerKm = durationSec / (distanceM / 1000)
        let min = Int(secPerKm) / 60
        let sec = Int(secPerKm) % 60
        return String(format: "%d:%02d", min, sec)
    }

    private func segmentsSection(_ ws: WorkoutSegments) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Estrutura do treino")
                .font(AthlyTheme.Typography.semibold(15))
                .foregroundStyle(AthlyTheme.Color.text1)
                .padding(.horizontal, 4)

            ForEach(ws.segments) { seg in
                SegmentNodeView(segment: seg)
            }
        }
    }

    private var blocksSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Blocos do treino")
                .font(AthlyTheme.Typography.semibold(15))
                .foregroundStyle(AthlyTheme.Color.text1)
                .padding(.horizontal, 4)

            ForEach(Array(currentWorkout.blocks.enumerated()), id: \.offset) { index, block in
                BlockCardView(block: block, index: index + 1)
            }
        }
    }

    private var noBlocksCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "list.bullet.rectangle")
                .font(.system(size: 36))
                .foregroundStyle(AthlyTheme.Color.text3)
            Text("Nenhum bloco definido para este treino")
                .font(AthlyTheme.Typography.body(15))
                .foregroundStyle(AthlyTheme.Color.text2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .athlyCard()
    }
}

// MARK: - Segment Tree Renderer

private struct SegmentNodeView: View {
    let segment: Segment
    @State private var expanded = true

    var body: some View {
        if segment.kind == .set {
            setView
        } else {
            leafView
        }
    }

    // MARK: Set node

    private var setView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { expanded.toggle() } label: {
                HStack(spacing: 8) {
                    Text("\(segment.repetitions ?? 1)×")
                        .font(AthlyTheme.Typography.mono(18))
                        .foregroundStyle(AthlyTheme.Color.primary)
                    Text(segment.label ?? String(localized: "Série"))
                        .font(AthlyTheme.Typography.semibold(15))
                        .foregroundStyle(AthlyTheme.Color.text1)
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AthlyTheme.Color.text3)
                        .accessibilityHidden(true)
                }
                .padding(AthlyTheme.Space.s4)
                .background(AthlyTheme.Color.card)
                .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                        .stroke(AthlyTheme.Color.primaryB, lineWidth: 1)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded, let children = segment.children, !children.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(children) { child in
                        SegmentNodeView(segment: child)
                    }
                }
                .padding(.leading, 16)
            }
        }
    }

    // MARK: Leaf node

    private var leafView: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: AthlyTheme.Space.s2) {
                    Circle()
                        .fill(kindColor)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text(segment.label ?? kindLabel)
                        .font(AthlyTheme.Typography.semibold(15))
                        .foregroundStyle(AthlyTheme.Color.text1)
                    Spacer()
                    if let end = segment.end {
                        Text(formatEnd(end))
                            .font(AthlyTheme.Typography.mono(15))
                            .foregroundStyle(AthlyTheme.Color.text1)
                    }
                }

                if let text = segment.cue ?? segment.notes, !text.isEmpty {
                    Text(text)
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text2)
                }

                targetRow
            }
            .padding(AthlyTheme.Space.s4)
        }
        .background(AthlyTheme.Color.card)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                .stroke(AthlyTheme.Color.border, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var targetRow: some View {
        if let t = segment.target {
            if let min = t.paceSecPerKmMin, let max = t.paceSecPerKmMax {
                Label("Ritmo \(formatPace(min))–\(formatPace(max))/km", systemImage: "speedometer")
                    .font(AthlyTheme.Typography.body(12))
                    .foregroundStyle(AthlyTheme.Color.text3)
            } else if let min = t.paceSecPerKmMin {
                Label("Ritmo ≥ \(formatPace(min))/km", systemImage: "speedometer")
                    .font(AthlyTheme.Typography.body(12))
                    .foregroundStyle(AthlyTheme.Color.text3)
            }
            if let effort = t.effortTargetText {
                Label(effort, systemImage: t.hrZone == nil ? "gauge.with.dots.needle.50percent" : "heart.fill")
                    .font(AthlyTheme.Typography.body(12))
                    .foregroundStyle(AthlyTheme.Color.text3)
            }
            if let exercise = t.exercise {
                Label(exercise, systemImage: "dumbbell")
                    .font(AthlyTheme.Typography.body(12))
                    .foregroundStyle(AthlyTheme.Color.text3)
            }
        }
    }

    private var kindColor: Color {
        switch segment.kind {
        case .warmup:   return AthlyTheme.Color.success
        case .work:     return AthlyTheme.Color.danger
        case .recovery: return AthlyTheme.Color.primary
        case .cooldown: return AthlyTheme.Color.violet
        case .rest:     return AthlyTheme.Color.text3
        default:        return AthlyTheme.Color.violet
        }
    }

    private var kindLabel: String {
        switch segment.kind {
        case .warmup:   return String(localized: "Aquecimento")
        case .work:     return String(localized: "Tiro")
        case .recovery: return String(localized: "Recuperação")
        case .cooldown: return String(localized: "Desaquecimento")
        case .rest:     return String(localized: "Descanso")
        default:        return String(localized: "Bloco")
        }
    }

    private func formatEnd(_ end: SegmentEndCondition) -> String {
        switch end.by {
        case .distanceM:
            let m = Int(end.value)
            return m >= 1000 ? String(format: "%.1f km", Double(m) / 1000) : String(localized: "\(m) m")
        case .durationSec:
            let s = Int(end.value)
            if s >= 3600 { return String(format: "%dh%02d", s / 3600, (s % 3600) / 60) }
            return s >= 60 ? String(format: "%d:%02d", s / 60, s % 60) : String(localized: "\(s)s")
        case .reps:
            return String(localized: "\(Int(end.value)) reps")
        }
    }

    private func formatPace(_ sec: Int) -> String {
        String(format: "%d:%02d", sec / 60, sec % 60)
    }
}

// MARK: - Block Card

private struct BlockCardView: View {
    let block: WorkoutBlock
    let index: Int

    private var blockTitle: String {
        switch block.type.lowercased() {
        case "warmup", "aquecimento": return String(localized: "Aquecimento")
        case "cooldown", "desaquecimento": return String(localized: "Desaquecimento")
        case "rest", "descanso": return String(localized: "Descanso")
        case "run", "corrida": return String(localized: "Corrida")
        default: return block.type.capitalized
        }
    }

    private var blockIcon: String {
        switch block.type.lowercased() {
        case "warmup", "aquecimento": return "flame.fill"
        case "cooldown", "desaquecimento": return "snowflake"
        case "rest", "descanso": return "bed.double.fill"
        case "run", "corrida": return "figure.run"
        default: return "circle.fill"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: blockIcon)
                    .font(.system(size: 18))
                    .foregroundStyle(AthlyTheme.Color.primary)
                Text("\(index). \(blockTitle)")
                    .font(AthlyTheme.Typography.semibold(15))
                    .foregroundStyle(AthlyTheme.Color.text1)
            }

            HStack(spacing: 16) {
                if let d = block.duration {
                    Label(formatDuration(d), systemImage: "clock")
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text2)
                }
                if let dist = block.distance {
                    Label(formatDistance(dist), systemImage: "location")
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text2)
                }
                if let pace = block.targetPace, !pace.isEmpty {
                    Label("Ritmo \(pace)/km", systemImage: "speedometer")
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text2)
                }
            }

            if let instructions = block.instructions, !instructions.isEmpty {
                Text(instructions)
                    .font(AthlyTheme.Typography.body(14))
                    .foregroundStyle(AthlyTheme.Color.text2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AthlyTheme.Space.s4)
        .athlyCard()
    }

    private func formatDuration(_ value: Double) -> String {
        if value < 60 {
            return String(localized: "\(Int(value)) min")
        }
        let min = Int(value) / 60
        let sec = Int(value) % 60
        return sec > 0 ? String(localized: "\(min)min \(sec)s") : String(localized: "\(min) min")
    }

    private func formatDistance(_ km: Double) -> String {
        if km < 1 {
            return String(localized: "\(Int(km * 1000)) m")
        }
        return String(localized: "\(LocalizedFormatting.formattedDistanceKm(km)) km")
    }
}
