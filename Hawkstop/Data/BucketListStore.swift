import Foundation
import SwiftUI
import Observation
import UIKit

public enum CompletionFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All Items"
    case completed = "Completed"
    case uncompleted = "To Do"

    public var id: String { rawValue }

    public var shortName: String {
        switch self {
        case .all: "All"
        case .completed: "Done"
        case .uncompleted: "To Do"
        }
    }
}

public enum BucketSortOption: String, CaseIterable, Identifiable, Sendable {
    case idAsc = "Recommended"
    case idDesc = "Reverse order"
    case pointsDesc = "Points (High → Low)"
    case recentlyCompleted = "Recently Completed"
    case alphabetical = "Name (A → Z)"

    public var id: String { rawValue }

    public var shortTitle: String {
        switch self {
        case .idAsc: "Recommended"
        case .idDesc: "Reverse order"
        case .pointsDesc: "Highest Points"
        case .recentlyCompleted: "Recent"
        case .alphabetical: "A to Z"
        }
    }
}

@MainActor @Observable
public final class BucketListStore {
    public static let shared = BucketListStore()

    public private(set) var allItems: [BucketItem] = BucketListCatalog.allItems
    public private(set) var progressMap: [Int: BucketItemProgress] = [:]

    // Search & Filter State
    public var searchQuery: String = ""
    public var selectedYear: BucketYear? = nil
    public var selectedCampus: BucketCampus? = BucketCampus(rawValue: UserDefaults.standard.string(forKey: "bucketCampus") ?? UserDefaults.standard.string(forKey: "homeCampus") ?? "Waterloo").flatMap { $0 == .all ? nil : $0 } ?? .waterloo {
        didSet {
            if let selectedCampus, selectedCampus != .all {
                UserDefaults.standard.set(selectedCampus.rawValue, forKey: "bucketCampus")
            }
        }
    }
    public var selectedCategory: BucketCategory? = nil
    public var completionFilter: CompletionFilter = .all
    public var sortOption: BucketSortOption = .idAsc

    // Disk storage locations
    private var baseDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Hawkstop")
    }

    private var progressFileURL: URL {
        baseDirectory.appendingPathComponent("bucket-progress-reviewed.json")
    }

    private var proofsDirectory: URL {
        baseDirectory.appendingPathComponent("bucket-proofs")
    }

    public init() {
        loadProgress()
        syncPoints()
    }

    /// Bucket points live in the shared Hawk Points total, the same number Home shows.
    private func syncPoints() {
        StreakStore.shared.syncBucketCompletions(allItems.filter { isCompleted($0) })
    }

    // MARK: - Computed Properties

    public var campusItems: [BucketItem] {
        let campus = selectedCampus ?? .waterloo
        return allItems.filter { $0.campus == campus || $0.campus == .all }
    }

    public var completedItems: [BucketItem] {
        campusItems.filter { isCompleted($0) }
    }

    public var completedCount: Int {
        completedItems.count
    }

    public var totalCount: Int {
        campusItems.count
    }

    public var progressFraction: Double {
        guard totalCount > 0 else { return 0 }
        return Double(completedCount) / Double(totalCount)
    }

    public var progressPercentageInt: Int {
        Int((progressFraction * 100).rounded())
    }

    /// Bucket experiences only. The header shows `StreakStore.totalPoints` instead, so it matches Home.
    public var totalPointsEarned: Int {
        campusItems.filter { isCompleted($0) }.reduce(0) { $0 + $1.points }
    }

    public var totalPointsPossible: Int {
        campusItems.reduce(0) { $0 + $1.points }
    }

    public func completedCount(for year: BucketYear) -> Int {
        campusItems.filter { $0.year == year && isCompleted($0) }.count
    }

    public func totalCount(for year: BucketYear) -> Int {
        campusItems.filter { $0.year == year }.count
    }

    public func progressFraction(for year: BucketYear) -> Double {
        let total = totalCount(for: year)
        guard total > 0 else { return 0 }
        return Double(completedCount(for: year)) / Double(total)
    }

    // MARK: - Filtered & Sorted Items

    public var filteredItems: [BucketItem] {
        var items = campusItems

        // Search query filter
        let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !trimmedQuery.isEmpty {
            items = items.filter { item in
                item.title.localizedCaseInsensitiveContains(trimmedQuery) ||
                item.description.localizedCaseInsensitiveContains(trimmedQuery) ||
                item.tips.localizedCaseInsensitiveContains(trimmedQuery) ||
                item.category.rawValue.localizedCaseInsensitiveContains(trimmedQuery) ||
                item.campus.rawValue.localizedCaseInsensitiveContains(trimmedQuery) ||
                "#\(item.id)".localizedCaseInsensitiveContains(trimmedQuery)
            }
        }

        // Year filter
        if let year = selectedYear {
            items = items.filter { $0.year == year }
        }

        // Campus filter
        if let campus = selectedCampus, campus != .all {
            items = items.filter { $0.campus == campus || $0.campus == .all }
        }

        // Category filter
        if let category = selectedCategory {
            items = items.filter { $0.category == category }
        }

        // Completion status filter
        switch completionFilter {
        case .all:
            break
        case .completed:
            items = items.filter { isCompleted($0) }
        case .uncompleted:
            items = items.filter { !isCompleted($0) }
        }

        let order = Dictionary(uniqueKeysWithValues: allItems.enumerated().map { ($0.element.id, $0.offset) })

        // Sorting
        switch sortOption {
        case .idAsc:
            items.sort { (order[$0.id] ?? 0) < (order[$1.id] ?? 0) }
        case .idDesc:
            items.sort { (order[$0.id] ?? 0) > (order[$1.id] ?? 0) }
        case .pointsDesc:
            items.sort {
                if $0.points != $1.points {
                    return $0.points > $1.points
                }
                return $0.id < $1.id
            }
        case .recentlyCompleted:
            items.sort { a, b in
                let dateA = completedDate(for: a) ?? Date.distantPast
                let dateB = completedDate(for: b) ?? Date.distantPast
                if dateA != dateB {
                    return dateA > dateB
                }
                return a.id < b.id
            }
        case .alphabetical:
            items.sort { $0.title.localizedCompare($1.title) == .orderedAscending }
        }

        return items
    }

    // MARK: - Item Status Lookups

    public func progress(for item: BucketItem) -> BucketItemProgress {
        progressMap[item.id] ?? BucketItemProgress(id: item.id)
    }

    public func isCompleted(_ item: BucketItem) -> Bool {
        progressMap[item.id]?.isCompleted == true
    }

    public func completedDate(for item: BucketItem) -> Date? {
        progressMap[item.id]?.completedDate
    }

    public func completedOptionIDs(for item: BucketItem) -> Set<String> {
        Set(progressMap[item.id]?.completedOptionIDs ?? [])
    }

    /// Checked options that exist for the campus being viewed, in catalog order.
    public func completedOptions(for item: BucketItem) -> [BucketOption] {
        let checked = completedOptionIDs(for: item)
        return item.options(for: selectedCampus ?? .waterloo).filter { checked.contains($0.id) }
    }

    public func reflection(for item: BucketItem) -> String? {
        progressMap[item.id]?.reflection
    }

    public func proofImageURL(for item: BucketItem) -> URL? {
        guard let filename = progressMap[item.id]?.proofImagePath else { return nil }
        return proofsDirectory.appendingPathComponent(filename)
    }

    public func proofImage(for item: BucketItem) -> UIImage? {
        guard let url = proofImageURL(for: item), let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    // MARK: - Mutating Actions

    public func setItemProgress(
        item: BucketItem,
        isCompleted: Bool,
        completedDate: Date? = nil,
        proofData: Data? = nil,
        reflection: String? = nil
    ) {
        var progress = self.progress(for: item)
        let previousImagePath = progress.proofImagePath

        progress.isCompleted = isCompleted
        progress.completedDate = isCompleted ? (completedDate ?? progress.completedDate ?? Date()) : nil
        if !isCompleted { progress.completedOptionIDs = nil }

        if let trimmedReflection = reflection?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmedReflection.isEmpty {
            progress.reflection = trimmedReflection
        } else if reflection != nil {
            progress.reflection = nil
        }

        if let proofData {
            do {
                try FileManager.default.createDirectory(at: proofsDirectory, withIntermediateDirectories: true)
                let filename = "proof_\(item.id)_\(UUID().uuidString.prefix(8)).jpg"
                let targetURL = proofsDirectory.appendingPathComponent(filename)
                try proofData.write(to: targetURL, options: .atomic)
                progress.proofImagePath = filename

                // Clean up previous image if different
                if let previousImagePath, previousImagePath != filename {
                    try? FileManager.default.removeItem(at: proofsDirectory.appendingPathComponent(previousImagePath))
                }
            } catch {
                print("Failed to save proof image: \(error)")
            }
        }

        progressMap[item.id] = progress
        saveProgress()
    }

    public func toggleCompleted(item: BucketItem) {
        var progress = self.progress(for: item)
        let willComplete = !progress.isCompleted
        progress.isCompleted = willComplete
        if willComplete {
            if progress.completedDate == nil {
                progress.completedDate = Date()
            }
        } else {
            progress.completedDate = nil
            progress.completedOptionIDs = nil
        }
        progressMap[item.id] = progress
        saveProgress()
    }

    /// Checking any option completes a grouped experience; unchecking the last one reopens it.
    public func toggleOption(_ option: BucketOption, of item: BucketItem) {
        var progress = self.progress(for: item)
        var checked = progress.completedOptionIDs ?? []
        if let index = checked.firstIndex(of: option.id) {
            checked.remove(at: index)
        } else {
            checked.append(option.id)
        }
        progress.completedOptionIDs = checked.isEmpty ? nil : checked
        if checked.isEmpty {
            progress.isCompleted = false
            progress.completedDate = nil
        } else if !progress.isCompleted {
            progress.isCompleted = true
            progress.completedDate = Date()
        }
        progressMap[item.id] = progress
        saveProgress()
    }

    public func removeProofImage(for item: BucketItem) {
        guard var progress = progressMap[item.id], let filename = progress.proofImagePath else { return }
        try? FileManager.default.removeItem(at: proofsDirectory.appendingPathComponent(filename))
        progress.proofImagePath = nil
        progressMap[item.id] = progress
        saveProgress()
    }

    public func resetFilters() {
        searchQuery = ""
        selectedYear = nil
        selectedCategory = nil
        completionFilter = .all
        sortOption = .idAsc
    }

    // MARK: - Persistence

    private func saveProgress() {
        do {
            try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
            let values = Array(progressMap.values)
            let data = try JSONEncoder().encode(values)
            try data.write(to: progressFileURL, options: .atomic)
        } catch {
            print("Failed to save bucket progress: \(error)")
        }
        syncPoints()
    }

    private func loadProgress() {
        // Keep the legacy file intact. Retired experience IDs and their photos are never reassigned.
        let legacyURL = baseDirectory.appendingPathComponent("bucket-progress.json")
        let isLegacy = !FileManager.default.fileExists(atPath: progressFileURL.path)
        let url = isLegacy ? legacyURL : progressFileURL
        guard let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([BucketItemProgress].self, from: data) else { return }
        let syntheticMemories: Set<String> = [
            "Learned all the cheers! Purple and gold forever.",
            "Rubbed the beak right before my first EC120 midterm!",
            "The pita was piping hot and delicious.",
            "First day picking up my OneCard at 202 Regina."
        ]
        progressMap = Dictionary(list.filter { progress in
            return !(isLegacy && progress.proofImagePath == nil && syntheticMemories.contains(progress.reflection ?? ""))
        }.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        let migrated = migrateRetiredItemsIntoOptions()
        if isLegacy || migrated { saveProgress() }
    }

    /// Standalone experiences that became options of a grouped one: retired ID → (group ID, option ID).
    private static let retiredOptionItems: [Int: (group: Int, option: String)] = [
        260: (372, "dance"),
        261: (372, "flag_football"),
        262: (371, "indoor_soccer"),
    ]

    /// Moves completed retired items into their group's options, along with a memory or photo when the group has
    /// none. The retired entry is then marked not completed so a later uncheck isn't undone on the next launch.
    private func migrateRetiredItemsIntoOptions() -> Bool {
        var changed = false
        for (retiredID, target) in Self.retiredOptionItems.sorted(by: { $0.key < $1.key }) {
            guard var retired = progressMap[retiredID], retired.isCompleted else { continue }
            var group = progressMap[target.group] ?? BucketItemProgress(id: target.group)
            var checked = group.completedOptionIDs ?? []
            if !checked.contains(target.option) { checked.append(target.option) }
            group.completedOptionIDs = checked
            if !group.isCompleted {
                group.isCompleted = true
                group.completedDate = retired.completedDate ?? Date()
            }
            if group.reflection == nil { group.reflection = retired.reflection }
            if group.proofImagePath == nil {
                group.proofImagePath = retired.proofImagePath
                retired.proofImagePath = nil
            }
            retired.isCompleted = false
            progressMap[target.group] = group
            progressMap[retiredID] = retired
            changed = true
        }
        return changed
    }
}
