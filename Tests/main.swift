// Plain test runner (SwiftPM manifest compilation is broken in this CLT install,
// so tests run via swiftc directly — see test.sh).
import Foundation

var failures = 0

func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ name: String) {
    if actual == expected {
        print("PASS \(name)")
    } else {
        failures += 1
        print("FAIL \(name): expected \(expected), got \(actual)")
    }
}

// MARK: - VisualGrouper

var grouper = VisualGrouper(threshold: 0.6)
grouper.add("a") { _ in nil }
grouper.add("b") { id in id == "a" ? 0.2 : nil }
grouper.add("c") { id in id == "a" ? 0.5 : 0.9 }
expectEqual(grouper.groups, [["a", "b", "c"]], "nearest group wins within threshold")

var outlier = VisualGrouper(threshold: 0.6)
outlier.add("a") { _ in nil }
outlier.add("b") { _ in 0.2 }
outlier.add("c") { _ in nil }
expectEqual(outlier.groups.map(\.count), [2, 1], "unmatched photo starts a new group")

var order = VisualGrouper(threshold: 0.6)
order.add("a") { _ in nil }
order.add("b") { _ in 0.5 }
order.add("c") { _ in 0.1 }
expectEqual(order.groups, [["a", "b", "c"]], "later photo can join via group representative")

var far = VisualGrouper(threshold: 0.6)
far.add("a") { _ in nil }
far.add("b") { _ in 0.7 }
expectEqual(far.groups.map(\.count), [1, 1], "distance beyond threshold does not join")

// MARK: - Question plan and budget

do {
    let plan = DecisionRubric.plan(photoCount: 3)
    expectEqual(plan.criteria.count, 5, "small group asks all five score criteria")
    expectEqual(plan.defects.count, NamedDefect.allCases.count, "small group asks every named defect")
    expectEqual(NamedDefect.allCases.count, 7, "named defect set has seven questions")
    expectEqual(plan.redundancyPairs.count, 3, "small group asks every pair for redundancy")
    expectEqual(plan.preferencePairs.count, 3, "small group asks pairwise preference for every pair")
    expectEqual(plan.distinctnessPairs.count, 3, "small group asks distinctness for every pair")
    expectEqual(plan.asksBestInGroup, true, "small group asks best-in-group")
    expectEqual(plan.questionCount, 46, "small group question count")
} catch {
    failures += 1
}

do {
    var budgetOK = true
    var coreOK = true
    var fullSmallOK = true
    for n in 2...DecisionRubric.maxPhotos {
        let plan = DecisionRubric.plan(photoCount: n)
        let pairs = n * (n - 1) / 2
        if plan.questionCount > DecisionRubric.maxQuestions { budgetOK = false }
        if plan.redundancyPairs.count != pairs { coreOK = false }
        if plan.photoCount != n || !plan.asksBestInGroup { coreOK = false }
        if n <= 22 {
            if plan.criteria.count != 5 || plan.defects.count != NamedDefect.allCases.count
                || plan.preferencePairs.count != pairs || plan.distinctnessPairs.count != pairs {
                fullSmallOK = false
            }
        }
    }
    expectEqual(budgetOK, true, "question plan stays within 1000 questions for every group size")
    expectEqual(coreOK, true, "every group gets all-pair redundancy and best-in-group")
    expectEqual(fullSmallOK, true, "groups up to 22 photos get every lever")
} catch {
    failures += 1
}

do {
    let plan = DecisionRubric.plan(photoCount: 40)
    expectEqual(plan.questionCount <= 1000, true, "40-photo plan fits the question budget")
    expectEqual(plan.redundancyPairs.count, 780, "40-photo plan keeps redundancy for every pair")
    let plan31 = DecisionRubric.plan(photoCount: 31)
    expectEqual(plan31.preferencePairs.count > 0 && plan31.preferencePairs.count < 465, true,
                "large group budgets preference to a subset of pairs")
    expectEqual(plan31.distinctnessPairs.count <= 465, true, "large group budgets distinctness to a subset")
} catch {
    failures += 1
}

// MARK: - DecisionRubric.request

do {
    let data = try DecisionRubric.request(jpegs: [Data([1]), Data([2]), Data([3])])
    let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    expectEqual(json["model"] as? String, "gemini-decision-2", "request uses fixed model")
    let questions = json["questions"] as! [String: Any]
    let plan = DecisionRubric.plan(photoCount: 3)
    expectEqual(questions.count, plan.questionCount, "request asks exactly the planned questions")
    expectEqual(
        [questions.keys.contains("pair_1_2"), questions.keys.contains("pair_1_3"), questions.keys.contains("pair_2_3")],
        [true, true, true],
        "every pair is asked exactly once"
    )
    let score = questions["photo_1_focus"] as? [String: Any]
    expectEqual(score?["type"] as? String, "score", "rubric score question")
    expectEqual((score?["criteria"] as? [String])?.count, 3, "three named score levels")
    let composition = questions["photo_1_composition"] as? [String: Any]
    expectEqual(composition?["type"] as? String, "score", "subjective composition score question")
    expectEqual((composition?["criteria"] as? [String])?.count, 3, "composition has three levels")
    for defect in NamedDefect.allCases {
        let question = questions["defect_1_\(defect.rawValue)"] as? [String: Any]
        expectEqual(question?["type"] as? String, "noul", "named defect \(defect.rawValue) is a yes/no question")
    }
    let distinct = questions["distinct_1_2"] as? [String: Any]
    expectEqual(distinct?["type"] as? String, "noul", "distinctness question is yes/no")
    let prefer = questions["prefer_1_2"] as? [String: Any]
    expectEqual(prefer?["type"] as? String, "choice", "pairwise preference is a choice question")
    let preferCriteria = prefer?["criteria"] as? [String: String]
    expectEqual(Set((preferCriteria ?? [:]).keys), Set(["photo_1", "photo_2"]), "preference criteria are the two photo keys")
    let best = questions["best_in_group"] as? [String: Any]
    expectEqual(best?["type"] as? String, "choice", "best-in-group is a choice question")
    let bestCriteria = best?["criteria"] as? [String: String]
    expectEqual(Set((bestCriteria ?? [:]).keys), Set(["photo_1", "photo_2", "photo_3"]), "best-in-group criteria are photo keys")
    let input = json["input"] as! [[String: Any]]
    let images = input.filter { ($0["type"] as? String) == "image" }
    expectEqual(images.count, 3, "one image block per photo")
} catch {
    failures += 1
    print("FAIL request builds: \(error)")
}

expectEqual(
    (try? DecisionRubric.request(jpegs: [Data([1])])) == nil,
    true,
    "single-photo groups are rejected"
)

// MARK: - DecisionRubric.verdict

/// Builds a synthetic Decisions API response that matches the tiered plan for
/// the given group size.
func verdictJSON(
    scores: [[Double]], pairProbabilities: [Double],
    defects: [[Double]]? = nil,
    composition: [Double]? = nil,
    distinctness: [Double]? = nil,
    preference: [Double]? = nil,
    bestInGroup: [Double]? = nil,
    photoConfidences: [Double]? = nil, pairConfidences: [Double]? = nil
) -> Data {
    let n = scores.count
    let plan = DecisionRubric.plan(photoCount: n)
    var answers: [String: Any] = [:]
    for (index, perPhoto) in scores.enumerated() {
        for criterion in plan.criteria {
            let level: Double
            if criterion.isSubjective {
                level = composition?[index] ?? 1.5
            } else {
                let criterionIndex = RubricCriterion.technical.firstIndex(of: criterion)!
                level = perPhoto[criterionIndex]
            }
            let confidence = photoConfidences?[index] ?? 0.95
            let p0 = max(0, 1 - level)
            let p2 = max(0, level - 1)
            let probabilities = ["0": p0, "1": max(0, 1 - p0 - p2), "2": p2]
            answers[DecisionRubric.key(index, criterion)] = [
                "type": "score", "score": level, "confidence": confidence,
                "probabilities": probabilities
            ]
        }
        for (defectIndex, defect) in plan.defects.enumerated() {
            let provided = defects.flatMap { $0.indices.contains(index) ? $0[index] : nil }
            let probability = provided.flatMap { $0.indices.contains(defectIndex) ? $0[defectIndex] : nil } ?? 0.05
            answers[DecisionRubric.defectKey(index, defect)] = [
                "type": "noul", "noul": probability,
                "confidence": max(probability, 1 - probability)
            ]
        }
    }
    var pairIndex = 0
    for pair in plan.redundancyPairs {
        let probability = pairProbabilities[pairIndex]
        answers[pair.redundancyKey] = [
            "type": "noul", "noul": probability,
            "confidence": pairConfidences?[pairIndex] ?? max(probability, 1 - probability)
        ]
        pairIndex += 1
    }
    for (index, pair) in plan.distinctnessPairs.enumerated() {
        let redundancy = pairProbabilities[plan.redundancyPairs.firstIndex(of: pair)!]
        let probability = distinctness?[index] ?? (1 - redundancy)
        answers[pair.distinctnessKey] = [
            "type": "noul", "noul": probability,
            "confidence": max(probability, 1 - probability)
        ]
    }
    for (index, pair) in plan.preferencePairs.enumerated() {
        let p = preference?[index] ?? 0.5
        let keys = ["photo_\(pair.first + 1)", "photo_\(pair.second + 1)"]
        let distribution = [keys[0]: p, keys[1]: 1 - p]
        answers[pair.preferenceKey] = [
            "type": "choice", "choice": p >= 0.5 ? keys[0] : keys[1],
            "confidence": max(p, 1 - p), "probabilities": distribution
        ]
    }
    if plan.asksBestInGroup {
        let probabilities: [Double]
        if let bestInGroup {
            probabilities = bestInGroup
        } else {
            probabilities = Array(repeating: 1.0 / Double(n), count: n)
        }
        var distribution: [String: Double] = [:]
        for (index, p) in probabilities.enumerated() {
            distribution["photo_\(index + 1)"] = p
        }
        let top = probabilities.indices.max { probabilities[$0] < probabilities[$1] } ?? 0
        answers[DecisionRubric.bestInGroupKey] = [
            "type": "choice", "choice": "photo_\(top + 1)",
            "confidence": probabilities.max() ?? 0, "probabilities": distribution
        ]
    }
    return try! JSONSerialization.data(withJSONObject: ["answers": answers])
}

do {
    // Photo 2 is a blurry near-duplicate of photo 1; photo 3 is a distinct moment.
    let data = verdictJSON(
        scores: [[0, 1, 2, 2], [0, 0, 2, 2], [2, 2, 2, 2]],
        pairProbabilities: [0.95, 0.05, 0.03]
    )
    let verdict = try DecisionRubric.verdict(from: data, photoCount: 3)
    expectEqual(verdict.keepIndices, [0, 2], "redundant weak photo dropped, distinct moment kept")
    expectEqual(verdict.reviewReason, nil, "clear reduction needs no review reason")
} catch {
    failures += 1
    print("FAIL keeper selection: \(error)")
}

do {
    // All pairs clearly distinct: everything is kept.
    let data = verdictJSON(
        scores: [[2, 2, 2, 2], [2, 2, 2, 2], [2, 2, 2, 2]],
        pairProbabilities: [0.05, 0.05, 0.05]
    )
    let verdict = try DecisionRubric.verdict(from: data, photoCount: 3)
    expectEqual(verdict.keepIndices, [0, 1, 2], "distinct photos are all kept")
    expectEqual(verdict.reviewReason != nil, true, "keep-everything outcome asks for manual review")
} catch {
    failures += 1
    print("FAIL keep-all: \(error)")
}

do {
    // Burst of near-identical shots, one visibly blurred. Scores and confidences are taken
    // from a real Decisions API reply: score confidences sit around 0.42–0.62 and must not
    // stop the confident redundancy answer from reducing the group.
    let data = verdictJSON(
        scores: [
            [0.09, 0.46, 0.50, 1.96],
            [1.86, 1.72, 1.27, 1.99],
            [1.86, 1.75, 1.31, 1.98],
            [1.78, 1.54, 1.12, 1.99],
            [1.89, 1.74, 1.26, 1.99]
        ],
        pairProbabilities: [0.917, 0.912, 0.866, 0.024, 0.908, 0.469, 0.007, 0.378, 0.007, 0.009],
        photoConfidences: [0.42, 0.47, 0.46, 0.45, 0.46]
    )
    let verdict = try DecisionRubric.verdict(from: data, photoCount: 5)
    expectEqual(verdict.keepIndices, [2, 3, 4], "burst shots reduce despite low score confidence")
    expectEqual(verdict.reviewReason, nil, "burst reduction needs no review reason")
} catch {
    failures += 1
    print("FAIL burst reduction: \(error)")
}

do {
    // Same scores, but redundancy answers are only borderline: no reduction.
    let data = verdictJSON(
        scores: [[2, 2, 2, 2], [2, 2, 2, 2], [2, 2, 2, 2]],
        pairProbabilities: [0.6, 0.05, 0.05]
    )
    let verdict = try DecisionRubric.verdict(from: data, photoCount: 3)
    expectEqual(verdict.keepIndices, [0, 1, 2], "borderline redundancy keeps every photo")
    expectEqual(verdict.reviewReason != nil, true, "borderline group asks for manual review")
} catch {
    failures += 1
    print("FAIL borderline redundancy: \(error)")
}

do {
    // Four interchangeable frames: only the best-scored one survives.
    let data = verdictJSON(
        scores: [[1, 1, 1, 1], [2, 2, 2, 2], [1, 1, 1, 1], [1, 1, 1, 1]],
        pairProbabilities: [0.9, 0.9, 0.9, 0.9, 0.9, 0.9]
    )
    let verdict = try DecisionRubric.verdict(from: data, photoCount: 4)
    expectEqual(verdict.keepIndices, [1], "identical burst keeps only the best shot")
} catch {
    failures += 1
    print("FAIL identical burst: \(error)")
}

do {
    // Two interchangeable frames with equal technical quality: explicit pairwise
    // preference breaks the tie toward photo 2 without touching the redundancy gate.
    let data = verdictJSON(
        scores: [[1.5, 1.5, 1.5, 1.5], [1.5, 1.5, 1.5, 1.5]],
        pairProbabilities: [0.9],
        preference: [0.2]
    )
    let verdict = try DecisionRubric.verdict(from: data, photoCount: 2)
    expectEqual(verdict.ranked, [1, 0], "pairwise preference orders equal-quality duplicates")
    expectEqual(verdict.keepIndices, [1], "tie-break keeps the preferred duplicate")
    expectEqual(verdict.preferred(0, 1)?.index, 1, "preference points at photo 2")
    expectEqual(verdict.preferenceRank(of: 1)?.rank, 1, "preferred photo ranks first")
} catch {
    failures += 1
    print("FAIL preference tie-break: \(error)")
}

do {
    // Subjective composition is display-only: a poorly composed frame with better
    // technical scores still wins the duplicate pair, and the score is preserved.
    let data = verdictJSON(
        scores: [[2, 2, 2, 2], [1, 1, 1, 1]],
        pairProbabilities: [0.92],
        defects: [[0.85, 0.1, 0.05, 0.2], [0.1, 0.7, 0.1, 0.1]],
        composition: [0.1, 2.0],
        bestInGroup: [0.3, 0.7]
    )
    let verdict = try DecisionRubric.verdict(from: data, photoCount: 2)
    expectEqual(verdict.keepIndices, [0], "composition does not change technical selection")
    expectEqual(verdict.photos[0].compositionScore, 0.1, "composition score is kept for display")
    expectEqual(verdict.photos[0].likelyDefects.first?.defect.rawValue, "motionBlur", "named defect parsed for photo 1")
    expectEqual(verdict.photos[1].likelyDefects.first?.defect.rawValue, "missedFocus", "named defect parsed for photo 2")
    expectEqual(verdict.bestInGroup?.topIndex, 1, "best-in-group second opinion parsed")
    expectEqual(abs((verdict.distinctness(0, 1) ?? 0) - 0.08) < 0.0001, true, "distinctness answer parsed")
    let keepChips = verdict.reasonChips(for: 0).map(\.text)
    expectEqual(keepChips.contains("Motion blur"), true, "keeper card chip names the likely defect")
    expectEqual(keepChips.contains("Sharpest"), true, "keeper card chip names a quality distinction")
    let dropChips = verdict.reasonChips(for: 1).map(\.text)
    expectEqual(dropChips.contains("Same moment as Photo 1"), true, "dropped card chip names the duplicate")
    expectEqual(dropChips.contains("Missed focus"), true, "dropped card chip names its defect")
} catch {
    failures += 1
    print("FAIL composition/defects/best-in-group: \(error)")
}

do {
    // A malformed choice distribution invalidates the response.
    var object = try JSONSerialization.jsonObject(with: verdictJSON(
        scores: [[2, 2, 2, 2], [2, 2, 2, 2]], pairProbabilities: [0.2])) as! [String: Any]
    let answers = object["answers"] as! [String: Any]
    object["answers"] = answers
    var brokenAnswers = answers
    brokenAnswers["best_in_group"] = [
        "type": "choice", "choice": "photo_1", "confidence": 0.5,
        "probabilities": ["photo_1": 0.5, "photo_2": 0.2]
    ]
    let broken = try JSONSerialization.data(withJSONObject: ["answers": brokenAnswers])
    do {
        _ = try DecisionRubric.verdict(from: broken, photoCount: 2)
        failures += 1
        print("FAIL malformed choice: expected error")
    } catch DecisionError.invalidResponse {
        print("PASS malformed choice rejected")
    } catch {
        failures += 1
        print("FAIL malformed choice: unexpected \(error)")
    }
} catch {
    failures += 1
    print("FAIL malformed choice setup: \(error)")
}

do {
    let broken = try JSONSerialization.data(withJSONObject: ["answers": [:]])
    _ = try DecisionRubric.verdict(from: broken, photoCount: 2)
    failures += 1
    print("FAIL invalid response: expected error")
} catch DecisionError.invalidResponse {
    print("PASS invalid response rejected")
} catch {
    failures += 1
    print("FAIL invalid response: unexpected \(error)")
}

expectEqual(
    (try? DecisionRubric.verdict(from: Data(), photoCount: 1)) == nil,
    true,
    "single-photo verdict is rejected"
)

// MARK: - DecisionExplainer

do {
    let copy = DecisionExplainer.sections.map { "\($0.title)\n\($0.body)" }.joined(separator: "\n")
    expectEqual(DecisionExplainer.redundancyPercent, 75, "explainer redundancy percent matches rubric")
    expectEqual(copy.contains("75%"), true, "explainer states the live redundancy threshold")
    expectEqual(copy.contains("2–\(DecisionRubric.maxPhotos)"), true, "explainer states the group size range")
    expectEqual(copy.contains("\(DecisionRubric.imageDimension)"), true, "explainer states the image size cap")
    for criterion in RubricCriterion.allCases {
        expectEqual(copy.contains(criterion.title), true, "explainer names \(criterion.title) criterion")
    }
}

print(failures == 0 ? "ALL TESTS PASSED" : "\(failures) TEST(S) FAILED")
exit(failures == 0 ? 0 : 1)
