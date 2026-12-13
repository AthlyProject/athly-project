import SwiftUI
import CoreTransferable
import UniformTypeIdentifiers

// Permite arrastar um treino (drag-and-drop de reagendamento no Plano). Reaproveita o
// Codable já existente do modelo para transportar o item entre os dias.
extension WorkoutModel: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}

// Helpers de exibição derivados do WorkoutModel — compartilhados entre Dashboard e Plano.
extension WorkoutModel {
    /// Soma das durações (minutos) dos blocos planejados, quando disponível.
    var totalDurationMinutes: Int? {
        let sum = blocks.compactMap { $0.duration }.reduce(0, +)
        return sum > 0 ? Int(sum.rounded()) : nil
    }

    /// Soma das distâncias (km) dos blocos planejados, quando disponível.
    var totalDistanceKm: Double? {
        let sum = blocks.compactMap { $0.distance }.reduce(0, +)
        return sum > 0 ? sum : nil
    }

    /// Cor de destaque derivada da intensidade — usada em thumbs e labels de tipo.
    var accentColor: Color {
        guard let intensity else { return AthlyTheme.Color.primary }
        switch Int(intensity) {
        case ...3:  return AthlyTheme.Color.success
        case 4...6: return AthlyTheme.Color.primary
        default:    return AthlyTheme.Color.dangerInk
        }
    }
}

// Render the saved prescription; never recompute historical workouts from today's profile.
extension SegmentTarget {
    var heartRateTargetText: String? {
        guard let zone = hrZone else { return nil }
        var value = "Z\(zone)"
        if let min = hrMinBpm, let max = hrMaxBpm {
            value += " (\(min)–\(max) bpm)"
        }
        if hrIsEstimated == true { value += " · " + String(localized: "Estimada") }
        return value
    }

    var effortTargetText: String? {
        var parts: [String] = []
        if let heartRateTargetText { parts.append(heartRateTargetText) }
        if let rpe { parts.append("RPE \(rpe)/10") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Prescribed targets (History: plano vs feito)

/// What the plan asked for, read only from the saved prescription. A value is nil when the
/// workout did not prescribe it; the History never invents a target the runner was not given.
struct PlannedTargets: Equatable, Sendable {
    var distanceKm: Double?
    var durationSeconds: Double?
    /// Target pace range (s/km). Equal bounds for a single value.
    var paceMin: Double?
    var paceMax: Double?

    var isEmpty: Bool { distanceKm == nil && durationSeconds == nil && paceMin == nil }
}

extension WorkoutModel {
    var plannedTargets: PlannedTargets {
        var targets = PlannedTargets(distanceKm: totalDistanceKm)
        // A planned time is only honest when every block has one: a 6 km main set between a
        // 10 min warm-up and cool-down is not a 20 min workout.
        let timedBlocks = blocks.filter { $0.type.lowercased() != "rest" }
        if !timedBlocks.isEmpty, timedBlocks.allSatisfy({ ($0.duration ?? 0) > 0 }),
           let minutes = totalDurationMinutes {
            targets.durationSeconds = Double(minutes) * 60
        }

        // A whole-run pace target only exists when every block carries one; a 4:30 interval
        // target is not a target for an average that includes warm-up and recoveries.
        let paceRanges = timedBlocks.map { Self.parsePaceRange($0.targetPace ?? "") }
        if !paceRanges.isEmpty, paceRanges.allSatisfy({ $0 != nil }) {
            let ranges = paceRanges.compactMap { $0 }
            targets.paceMin = ranges.map(\.min).min()
            targets.paceMax = ranges.map(\.max).max()
        }

        guard let tree = segments?.executionPlaylist(), !tree.isEmpty else { return targets }
        if targets.distanceKm == nil, targets.durationSeconds == nil {
            let distance = tree.filter { $0.end.by == .distanceM }.reduce(0) { $0 + $1.end.value }
            let duration = tree.filter { $0.end.by == .durationSec }.reduce(0) { $0 + $1.end.value }
            // Only a total the whole prescription is measured in; a mix of both cannot be summed honestly.
            if distance > 0, duration == 0 { targets.distanceKm = distance / 1000 }
            if duration > 0, distance == 0 { targets.durationSeconds = duration }
        }
        if targets.paceMin == nil, blocks.isEmpty {
            let ranges: [(Int, Int)] = tree.compactMap { step in
                guard let t = step.target, let lo = t.paceSecPerKmMin ?? t.paceSecPerKmMax,
                      let hi = t.paceSecPerKmMax ?? t.paceSecPerKmMin else { return nil }
                return (min(lo, hi), max(lo, hi))
            }
            if ranges.count == tree.count, let lo = ranges.map(\.0).min(), let hi = ranges.map(\.1).max() {
                targets.paceMin = Double(lo)
                targets.paceMax = Double(hi)
            }
        }
        return targets
    }

    /// "5:12", "5:12/km" or "5:00-5:20" → seconds per km.
    static func parsePaceRange(_ raw: String) -> (min: Double, max: Double)? {
        let cleaned = (raw.split(separator: "/").first.map(String.init) ?? raw)
            .replacingOccurrences(of: "–", with: "-")
        let values = cleaned.split(separator: "-").compactMap { part -> Double? in
            let pieces = part.trimmingCharacters(in: .whitespaces).split(separator: ":")
            guard pieces.count == 2, let m = Int(pieces[0]), let s = Int(pieces[1]) else { return nil }
            return Double(m * 60 + s)
        }
        guard let lo = values.min(), let hi = values.max(), lo > 0 else { return nil }
        return (lo, hi)
    }
}
