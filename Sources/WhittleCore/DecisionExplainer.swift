import Foundation

/// User-facing explanation of the decision pipeline. Every number is read from
/// the live rubric constants so the "How decisions are made" screen cannot
/// drift away from what the app actually does.
public enum DecisionExplainer {
    public struct Section: Identifiable {
        public let id: String
        public let title: String
        public let body: String
    }

    public static let redundancyPercent = Int((DecisionRubric.minimumRedundancy * 100).rounded())

    public static let summary = """
        When you click Suggest, Whittle sends the group to Gemini Decision 2. The model answers fixed questions; plain code then proposes a keeper set. You make the final call.
        """

    public static let sections: [Section] = [
        Section(
            id: "request",
            title: "What is sent",
            body: """
                One typed decision request per group, for groups of 2–\(DecisionRubric.maxPhotos) photos. Whittle re-encodes each photo as a JPEG copy at most \(DecisionRubric.imageDimension) pixels on its long edge. Photos identifiers, filenames, locations, and your keep or discard decisions are not sent. Nothing is sent while scanning or reviewing.
                """
        ),
        Section(
            id: "scores",
            title: "Four scores per photo",
            body: """
                The model rates each photo from 0 to 2 on \(RubricCriterion.allCases.map(\.title).joined(separator: ", ")). 0 means a clear defect makes the photo difficult to use; 1 means a visible but moderate defect; 2 means no meaningful defect is visible. A photo's quality is the average of its four scores. Blink scoring (Moment) uses the top level for scenes without people or where closed eyes are intentional.
                """
        ),
        Section(
            id: "redundancy",
            title: "Redundancy for every pair",
            body: """
                For each pair, the model answers a separate question: are the two photos interchangeable records of the same worthwhile moment? Its answer is a probability from 0 to 1; higher means more interchangeable. Technical defects are ignored in this question — quality is scored separately.
                """
        ),
        Section(
            id: "selection",
            title: "How keepers are chosen",
            body: """
                Whittle sorts the group from highest to lowest quality, keeping the original order on ties. It walks that list and keeps a photo unless an already-kept photo is both at least as good and at least \(redundancyPercent)% likely to be interchangeable with it. There is no required keeper count: near-duplicates are dropped and distinct moments survive, even lower-quality ones. If every photo survives, the group is flagged “No confident reductions” and left for manual review.
                """
        ),
        Section(
            id: "limits",
            title: "What the model does not do",
            body: """
                The rubric rewards only visible technical usability and distinct content. It does not prefer smiles, camera-facing poses, brightness, or any particular taste, and it cannot weigh personal or sentimental value. The model never marks, keeps, or deletes photos by itself: every suggestion waits for your accept, and macOS confirms deletions.
                """
        ),
        Section(
            id: "caveats",
            title: "Limits",
            body: """
                The \(redundancyPercent)% redundancy threshold and the 0–2 score scale (rubric \(DecisionRubric.version)) are conservative product defaults, not calibrated accuracy guarantees. Suggestions can be wrong, so review each group before you delete.
                """
        ),
    ]
}
