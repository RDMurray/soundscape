// Copyright (c) Soundscape Community Contributers.

extension Array where Element: Hashable {
    func dropDuplicates() -> [Element] {
        var deduplicated: [Element] = []
        var seen = Set<Element>()

        for element in self where seen.insert(element).inserted {
            deduplicated.append(element)
        }

        return deduplicated
    }
}
