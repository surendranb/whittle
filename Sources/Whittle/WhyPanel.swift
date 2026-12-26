import SwiftUI
import WhittleCore

/// Explains the current suggestion with every piece of evidence the Decisions
/// API returned: rubric scores, the subjective composition score, named
/// defects, pairwise redundancy/distinctness/preference and best-in-group.
struct WhyPanel: View {
    @EnvironmentObject var model: AppModel
    let cluster: PhotoCluster

    private var verdict: DecisionVerdict? { model.verdicts[cluster.id] }

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.s + 4) {
            header
            Divider()
            if let verdict {
                ScrollView {
                    VStack(alignment: .leading, spacing: Layout.m) {
                        overview(verdict)
                        Divider()
                        photosSection(verdict)
                        Divider()
                        pairsSection(verdict)
                    }
                    .padding(.trailing, Layout.s)
                }
                .frame(maxHeight: 500)
            } else {
                Text("Ask for a suggestion first to see the evidence here.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Done") { model.showWhy = false }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Layout.m)
        .frame(width: 620)
    }

    // MARK: - Header and overview

    private var header: some View {
        VStack(alignment: .leading, spacing: Layout.xs) {
            Text("Why this keeper set?")
                .font(.title3.weight(.semibold))
            if let verdict {
                Text(headline(verdict))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func headline(_ verdict: DecisionVerdict) -> String {
        if verdict.reviewReason != nil {
            return "Keep all for now. \(verdict.reviewReason ?? "")"
        }
        let list = verdict.keepIndices.map { "Photo \($0 + 1)" }.joined(separator: ", ")
        return "Keep \(verdict.keepIndices.count) of \(verdict.photos.count): \(list)"
    }

    private func overview(_ verdict: DecisionVerdict) -> some View {
        VStack(alignment: .leading, spacing: Layout.s) {
            Text("How the suggestion is chosen: the four technical criteria (focus, exposure, visibility, moment) rank the photos. A photo is dropped only when it is at least \(percent(DecisionRubric.minimumRedundancy)) interchangeable with an already-kept, higher-ranked photo. Composition is subjective and never used for the suggestion. Named defects, pairwise preference and best-of-group are evidence for you, not automatic rules.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(planSummary(verdict.plan))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let best = verdict.bestInGroup {
                VStack(alignment: .leading, spacing: Layout.xs) {
                    HStack(spacing: Layout.xs) {
                        Image(systemName: "crown.fill")
                            .foregroundStyle(Layout.accent)
                            .accessibilityHidden(true)
                        Text("Best of group (second opinion)")
                            .font(.callout.weight(.semibold))
                        Spacer()
                        Text("Photo \(best.topIndex + 1) · \(percent(best.probability(best.topIndex)))")
                            .font(.callout.weight(.semibold))
                            .monospacedDigit()
                    }
                    Text(bestOfGroupNote(best, verdict))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(probabilityList(best))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Layout.s + 2)
                .background(Layout.secondaryFill, in: RoundedRectangle(cornerRadius: Layout.s))
            }
        }
    }

    private func planSummary(_ plan: QuestionPlan) -> String {
        let totalPairs = plan.photoCount * (plan.photoCount - 1) / 2
        let names = plan.criteria.map { $0.isSubjective ? "\($0.title.lowercased()) (subjective)" : $0.title.lowercased() }
        var parts: [String] = []
        parts.append("Scores: \(names.joined(separator: ", "))")
        if !plan.defects.isEmpty {
            parts.append("named defects: \(plan.defects.map { $0.title.lowercased() }.joined(separator: ", "))")
        }
        parts.append("redundancy for all \(totalPairs) pairs")
        parts.append(plan.preferencePairs.count == totalPairs
            ? "pairwise preference for all \(totalPairs) pairs"
            : "pairwise preference for \(plan.preferencePairs.count) of \(totalPairs) pairs")
        parts.append(plan.distinctnessPairs.count == totalPairs
            ? "distinctness for all \(totalPairs) pairs"
            : "distinctness for \(plan.distinctnessPairs.count) of \(totalPairs) pairs")
        if plan.asksBestInGroup { parts.append("best of group") }
        return "This group asked \(plan.questionCount) question\(plan.questionCount == 1 ? "" : "s") in one pass — \(parts.joined(separator: "; "))."
    }

    private func bestOfGroupNote(_ best: BestInGroup, _ verdict: DecisionVerdict) -> String {
        guard !verdict.keepIndices.contains(best.topIndex) else {
            return "This photo is also in the suggested keeper set. Best-of-group is a second opinion, not part of the selection rule."
        }
        let droppers = verdict.keepIndices
            .map { (index: $0, p: verdict.redundancy(best.topIndex, $0)) }
            .filter { $0.p >= DecisionRubric.minimumRedundancy }
            .sorted { $0.p > $1.p }
        if let dropper = droppers.first {
            var note = "The suggestion leaves this photo out because it is \(percent(dropper.p)) interchangeable with kept Photo \(dropper.index + 1)."
            if let pref = verdict.preferred(best.topIndex, dropper.index), let p = verdict.preference(dropper.index, best.topIndex) {
                note += " On the pair, the model prefers Photo \(pref.index + 1) (\(percent(pref.probability)))."
                _ = p
            }
            return note
        }
        return "The suggestion keeps this photo too."
    }

    private func probabilityList(_ best: BestInGroup) -> String {
        let order = (0..<best.probabilities.count).sorted {
            if best.probabilities[$0] == best.probabilities[$1] { return $0 < $1 }
            return best.probabilities[$0] > best.probabilities[$1]
        }
        return "Probabilities: " + order.map { "Photo \($0 + 1) \(percent(best.probabilities[$0]))" }.joined(separator: " · ")
    }

    // MARK: - Per photo

    private func photosSection(_ verdict: DecisionVerdict) -> some View {
        VStack(alignment: .leading, spacing: Layout.m) {
            Text("Photos")
                .font(.headline)
            ForEach(verdict.photos.indices, id: \.self) { index in
                photoBlock(index, verdict)
            }
        }
    }

    private func photoBlock(_ index: Int, _ verdict: DecisionVerdict) -> some View {
        let photo = verdict.photos[index]
        let isKeeper = verdict.keepIndices.contains(index)
        let isBest = verdict.bestInGroup?.topIndex == index
        let rank = (verdict.ranked.firstIndex(of: index) ?? 0) + 1
        return VStack(alignment: .leading, spacing: Layout.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Layout.s) {
                Text("Photo \(index + 1)")
                    .font(.callout.weight(.bold))
                if isKeeper {
                    Label("Suggested keeper", systemImage: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Layout.accentInk)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Layout.accent, in: Capsule())
                } else {
                    Label("Not suggested", systemImage: "minus.circle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                if isBest {
                    Label("Best of group", systemImage: "crown.fill")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Layout.secondaryFill, in: Capsule())
                }
                Spacer(minLength: Layout.xs)
                Text("Technical rank #\(rank) of \(verdict.photos.count) · quality \(String(format: "%.2f", photo.quality))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Text(scoreLine(photo, verdict))
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            if let composition = photo.compositionSummary {
                Text("\(composition) — a subjective impression, not used for the suggestion.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !verdict.plan.defects.isEmpty {
                Text(defectLine(photo, verdict.plan))
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(verdictLine(index, verdict))
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            if let record = preferenceLine(index, verdict) {
                Text(record)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Layout.s + 2)
        .background(Layout.tertiaryFill, in: RoundedRectangle(cornerRadius: Layout.s))
    }

    private func scoreLine(_ photo: PhotoAssessment, _ verdict: DecisionVerdict) -> String {
        let parts = verdict.plan.criteria.compactMap { criterion -> String? in
            guard !criterion.isSubjective,
                  let score = photo.scores[criterion.rawValue]?.score else { return nil }
            return "\(criterion.title) \(String(format: "%.1f", score))/2 (\(scoreMeaning(score)))"
        }
        return "Scores: " + parts.joined(separator: " · ")
    }

    private func defectLine(_ photo: PhotoAssessment, _ plan: QuestionPlan) -> String {
        let parts = plan.defects.map { defect -> String in
            guard let p = photo.defectProbability(defect) else { return "\(defect.title) —" }
            return "\(defect.title) \(percent(p))"
        }
        return "Named defects (probability visible): " + parts.joined(separator: " · ")
    }

    private func verdictLine(_ index: Int, _ verdict: DecisionVerdict) -> String {
        if verdict.keepIndices.contains(index) {
            let others = verdict.keepIndices.filter { $0 != index }
            guard let closest = others.max(by: {
                verdict.redundancy(index, $0) < verdict.redundancy(index, $1)
            }) else {
                return "Kept: no other photo survived as a distinct moment."
            }
            let p = verdict.redundancy(index, closest)
            return "Kept: the most similar other keeper is Photo \(closest + 1) at \(percent(p)) interchangeable, under the \(percent(DecisionRubric.minimumRedundancy)) cutoff."
        }
        let droppers = verdict.keepIndices
            .map { (index: $0, p: verdict.redundancy(index, $0)) }
            .filter { $0.p >= DecisionRubric.minimumRedundancy }
            .sorted { $0.p > $1.p }
        guard let dropper = droppers.first else {
            return "Not suggested: no kept photo was confidently interchangeable with it."
        }
        var line = "Not suggested: \(percent(dropper.p)) interchangeable with kept Photo \(dropper.index + 1)"
        line += " (technical quality \(String(format: "%.2f", verdict.photos[index].quality)) vs \(String(format: "%.2f", verdict.photos[dropper.index].quality)))."
        if let distinct = verdict.distinctness(index, dropper.index) {
            line += " Distinctness answer: \(percent(distinct))."
        }
        if let pref = verdict.preferred(index, dropper.index) {
            line += " Pairwise preference: Photo \(pref.index + 1) (\(percent(pref.probability)))."
        }
        return line
    }

    private func preferenceLine(_ index: Int, _ verdict: DecisionVerdict) -> String? {
        let pairs = verdict.plan.preferencePairs
            .filter { $0.first == index || $0.second == index }
            .sorted { ($0.first, $0.second) < ($1.first, $1.second) }
        guard !pairs.isEmpty else { return nil }
        let shown = pairs.prefix(6).map { pair -> String in
            let other = pair.other(than: index)
            let p = verdict.preference(index, other) ?? 0.5
            return p >= 0.5
                ? "ahead of Photo \(other + 1) (\(percent(p)))"
                : "behind Photo \(other + 1) (\(percent(1 - p)))"
        }
        let extra = pairs.count > shown.count ? " · +\(pairs.count - shown.count) more pairs below" : ""
        let rank = verdict.preferenceRank(of: index).map { " · preference rank #\($0.rank) of \($0.total)" } ?? ""
        return "Preference record: \(shown.joined(separator: " · "))\(extra)\(rank)"
    }

    // MARK: - Pairwise answers

    private func pairsSection(_ verdict: DecisionVerdict) -> some View {
        VStack(alignment: .leading, spacing: Layout.s) {
            Text("Pairwise answers")
                .font(.headline)
            Text("Redundant = interchangeable records of the same moment (drives the suggestion). Distinct = different worthwhile moments (yes/no). Preference = which photo is the stronger record of the moment (a second opinion).")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            LazyVStack(alignment: .leading, spacing: Layout.xs) {
                ForEach(verdict.plan.redundancyPairs, id: \.self) { pair in
                    pairRow(pair, verdict)
                }
            }
        }
    }

    private func pairRow(_ pair: PhotoPair, _ verdict: DecisionVerdict) -> some View {
        var parts: [String] = []
        let redundancy = verdict.redundancy(pair.first, pair.second)
        parts.append("\(percent(redundancy)) redundant")
        if let distinct = verdict.distinctness(pair.first, pair.second) {
            parts.append("\(percent(distinct)) distinct")
        }
        if let pref = verdict.preferred(pair.first, pair.second) {
            parts.append("prefers Photo \(pref.index + 1) (\(percent(pref.probability)))")
        }
        return HStack(alignment: .firstTextBaseline, spacing: Layout.s) {
            Text("Photo \(pair.first + 1) vs Photo \(pair.second + 1)")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .frame(width: 132, alignment: .leading)
            Text(parts.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Formatting helpers

    private func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    private func scoreMeaning(_ value: Double) -> String {
        if value >= 1.5 { return "no meaningful defect" }
        if value >= 0.75 { return "moderate defect" }
        return "clear defect"
    }
}
