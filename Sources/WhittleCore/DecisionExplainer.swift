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
            title: "Scores and named defects per photo",
            body: """
                The model rates each photo from 0 to 2 on four technical criteria: \(RubricCriterion.technical.map(\.title).joined(separator: ", ")). 0 means a clear defect makes the photo difficult to use; 1 means a visible but moderate defect; 2 means no meaningful defect is visible. A photo's technical quality is the average of those four scores. It also rates \(RubricCriterion.composition.title.lowercased()) subjectively and answers named-defect yes/no questions per photo (motion blur, missed focus, blown highlights, crushed shadows, subject cropped, subject obstructed, closed eyes) where the question budget allows. Composition is display-only and never affects the suggestion.
                """
        ),
        Section(
            id: "redundancy",
            title: "Pairwise answers and best of group",
            body: """
                For every pair the model answers whether the two photos are interchangeable records of the same worthwhile moment (a probability from 0 to 1; higher means more interchangeable). When the question budget allows, it also answers whether each pair shows different worthwhile moments (distinctness), which photo is the stronger record of the moment (pairwise preference), and which single photo is the best record of the group. The Decisions API accepts up to \(DecisionRubric.maxQuestions) questions per request, so small groups get every question for every pair; larger groups keep all-pair redundancy, the scores and best-of-group, then fill the remaining budget by priority.
                """
        ),
        Section(
            id: "selection",
            title: "How keepers are chosen",
            body: """
                Whittle sorts the group from highest to lowest technical quality; pairwise preference only breaks an exact tie, and the original order breaks further ties. It walks that list and keeps a photo unless an already-kept photo is both at least as good and at least \(redundancyPercent)% likely to be interchangeable with it. There is no required keeper count: near-duplicates are dropped and distinct moments survive, even lower-quality ones. If every photo survives, the group is flagged “No confident reductions” and left for manual review. Named defects, distinctness, preference and best-of-group are shown in the Why? panel as evidence, not automatic rules.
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
