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
                    Picker("Status", selection: $store.completionFilter) {
                        ForEach(CompletionFilter.allCases) { Text($0.rawValue).tag($0) }
                    }

                }
                Section {
                    Picker("Suggested year", selection: $store.selectedYear) {
                        Text("Any year").tag(BucketYear?.none)
                        ForEach(BucketYear.allCases) { Text($0.shortTitle).tag(Optional($0)) }
                    }
                    Picker("Category", selection: $store.selectedCategory) {
                        Text("All categories").tag(BucketCategory?.none)
                        ForEach(BucketCategory.allCases) { Label($0.rawValue, systemImage: $0.icon).tag(Optional($0)) }
                    }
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
