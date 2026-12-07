import SwiftUI
import PhotosUI
import HawkstopKit

public struct BucketCompletionSheet: View {
    @Environment(\.dismiss) private var dismiss
    let item: BucketItem
    var store: BucketListStore
    @State private var isCompleted = false
    @State private var completedDate = Date()
    @State private var reflection = ""
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var preview: UIImage?
    @State private var removePhoto = false
    @State private var loadingPhoto = false
    @State private var photoError = false

    public init(item: BucketItem, store: BucketListStore) { self.item = item; self.store = store }

    public var body: some View {
        let photoButtonTitle = preview == nil ? "Add a photo" : "Choose another photo"
        return NavigationStack {
            Form {
                Section {
                    Text(item.title).font(.brand(.headline, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    if item.isGrouped {
                        if isCompleted {
                            let tried = store.completedOptions(for: item).map(\.title)
                            LabeledContent("Tried", value: tried.isEmpty ? "Experienced" : tried.formatted(.list(type: .and)))
                        }
                    } else {
                        Toggle("Experienced", isOn: $isCompleted)
                    }
                    if isCompleted {
                        DatePicker("Date", selection: $completedDate, in: ...Date(), displayedComponents: .date)
                    }
                } footer: {
                    if item.isGrouped { Text("Change what you tried in the experience’s checklist.") }
                }
                Section {
                    if let preview {
                        Image(uiImage: preview).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .accessibilityLabel("Your experience photo")
                    }
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label(photoButtonTitle, systemImage: "photo.badge.plus")
                            .frame(minHeight: 44)
                    }
                    if loadingPhoto { ProgressView("Loading photo…") }
                    if preview != nil {
                        Button("Remove photo", role: .destructive) {
                            preview = nil; photoData = nil; selectedPhoto = nil; removePhoto = true
                        }.frame(minHeight: 44)
                    }
                } header: { Text("Photo") } footer: { Text("A memory for you. Photos are optional and stay on this device.") }
                Section("Your memory") {
                    TextField("Who was there? What will you remember?", text: $reflection, axis: .vertical)
                        .lineLimit(4...10)
                        .accessibilityLabel("Your memory")
                }
            }
            .font(.brand(.body))
            .navigationTitle("Your memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if removePhoto { store.removeProofImage(for: item) }
                        store.setItemProgress(item: item, isCompleted: isCompleted, completedDate: isCompleted ? completedDate : nil, proofData: photoData, reflection: reflection)
                        dismiss()
                    }.fontWeight(.semibold).disabled(loadingPhoto)
                }
            }
            .onAppear {
                let progress = store.progress(for: item)
                isCompleted = progress.isCompleted
                completedDate = min(progress.completedDate ?? Date(), Date())
                reflection = progress.reflection ?? ""
                preview = store.proofImage(for: item)
            }
            .task(id: selectedPhoto) {
                guard let selectedPhoto else { return }
                loadingPhoto = true
                defer { loadingPhoto = false }
                do {
                    guard let data = try await selectedPhoto.loadTransferable(type: Data.self),
                          !Task.isCancelled, let image = UIImage(data: data),
                          let jpeg = image.jpegData(compressionQuality: 0.85) else {
                        if !Task.isCancelled { photoError = true }
                        return
                    }
                    photoData = jpeg; preview = image; removePhoto = false
                } catch { if !Task.isCancelled { photoError = true } }
            }
            .alert("Couldn’t load photo", isPresented: $photoError) {
                Button("OK", role: .cancel) { }
            } message: { Text("Try choosing another photo from your library.") }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
