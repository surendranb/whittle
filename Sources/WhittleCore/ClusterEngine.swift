import Foundation

public struct VisualGrouper {
    public private(set) var groups: [[String]] = []
    public let threshold: Double

    public init(threshold: Double) {
        self.threshold = threshold
    }

    public mutating func add(_ id: String, distanceTo: (String) -> Double?) {
        var closest: (index: Int, distance: Double)?
        for (index, group) in groups.enumerated() {
            guard let distance = distanceTo(group[0]), distance.isFinite,
                  distance >= 0, distance <= threshold else { continue }
            if closest == nil || distance < closest!.distance { closest = (index, distance) }
        }
        if let closest {
            groups[closest.index].append(id)
        } else {
            groups.append([id])
        }
    }
}
