import SwiftUI
import HawkstopKit

public struct BucketFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BucketListStore
    public init(store: BucketListStore) { self.store = store }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Your list") {
                    BrandMenuPicker(selection: $store.completionFilter, options: CompletionFilter.allCases.map { ($0, $0.rawValue) }) { Text("Status") }
                }
                Section {
                    BrandMenuPicker(selection: $store.selectedYear,
                                    options: [(nil, "Any year")] + BucketYear.allCases.map { (Optional($0), $0.shortTitle) }) { Text("Suggested year") }
                    BrandMenuPicker(selection: $store.selectedCategory,
                                    options: [(nil, "All categories")] + BucketCategory.allCases.map { (Optional($0), $0.rawValue) },
                                    symbol: { $0?.icon ?? "square.grid.2x2" }) { Text("Category") }
                } footer: { Text("Years are suggestions. Make these experiences your own, at your own pace.") }
                Section {
                    Button("Reset filters") { store.resetFilters() }
                        .frame(minHeight: 44)
                }
            }
            .font(.brand(.body))
            .navigationTitle("Filter experiences")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
