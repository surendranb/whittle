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

// MARK: - DecisionRubric.request

do {
    let data = try DecisionRubric.request(jpegs: [Data([1]), Data([2]), Data([3])])
    let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    expectEqual(json["model"] as? String, "gemini-decision-2", "request uses fixed model")
    let questions = json["questions"] as! [String: Any]
    expectEqual(questions.count, 3 * RubricCriterion.allCases.count + 3, "quality plus pairwise questions")
    expectEqual(
        [questions.keys.contains("pair_1_2"), questions.keys.contains("pair_1_3"), questions.keys.contains("pair_2_3")],
        [true, true, true],
        "every pair is asked exactly once"
    )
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

func verdictJSON(
    scores: [[Double]], pairProbabilities: [Double],
    photoConfidences: [Double]? = nil, pairConfidences: [Double]? = nil
) -> Data {
    var answers: [String: Any] = [:]
    for (index, perPhoto) in scores.enumerated() {
        for (criterionIndex, level) in perPhoto.enumerated() {
            let criterion = RubricCriterion.allCases[criterionIndex]
            let confidence = photoConfidences?[index] ?? 0.95
            let p0 = max(0, 1 - level)
            let p2 = max(0, level - 1)
            let probabilities = ["0": p0, "1": max(0, 1 - p0 - p2), "2": p2]
            answers[DecisionRubric.key(index, criterion)] = [
                "type": "score", "score": level, "confidence": confidence,
                "probabilities": probabilities
            ]
        }
    }
    var pairIndex = 0
    for first in 0..<scores.count {
        for second in (first + 1)..<scores.count {
            let probability = pairProbabilities[pairIndex]
            answers[DecisionRubric.pairKey(first, second)] = [
                "type": "noul", "noul": probability,
                "confidence": pairConfidences?[pairIndex] ?? max(probability, 1 - probability)
            ]
            pairIndex += 1
        }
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
