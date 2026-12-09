import SwiftUI

struct ImportView: View {
    /// Called after the imported recipe is saved, to open it.
    var onSaved: (Recipe) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var urlText = ""
    @State private var loading = false
    @State private var errorText: String?
    @State private var review: DraftItem?
    @FocusState private var focused: Bool

    private var url: URL? {
        let text = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let found = SharedQueue.firstURL(in: text) { return found }
        if !text.contains(" "), text.contains("."), let u = URL(string: "https://" + text), u.host() != nil { return u }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Paste a recipe link", text: $urlText, axis: .vertical)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focused)
                        .submitLabel(.go)
                        .onSubmit { Task { await runImport() } }
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first {
                            urlText = first
                            Task { await runImport() }
                        }
                    }
                    .labelStyle(.titleAndIcon)
                } header: {
                    Text("Recipe link")
                } footer: {
                    Text("Works with most recipe sites and food blogs. Tip: in Safari, tap Share › Ski Recipes to save a recipe without copying the link.")
                }

                Section {
                    Button {
                        Task { await runImport() }
                    } label: {
                        HStack {
                            Label("Import Recipe", systemImage: "arrow.down.circle.fill")
                            Spacer()
                            if loading { ProgressView() }
                        }
                    }
                    .disabled(loading || url == nil)
                }

                if let errorText {
                    Section {
                        Label(errorText, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                        Button("Write it in myself instead") {
                            var d = RecipeDraft()
                            d.sourceURL = url?.absoluteString ?? ""
                            review = DraftItem(draft: d)
                        }
                    }
                }
            }
            .navigationTitle("Import Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .navigationDestination(item: $review) { item in
                RecipeEditView(draft: item.draft, recipe: nil) { recipe in
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onSaved(recipe) }
                }
            }
            .onAppear { focused = true }
        }
    }

    @MainActor
    private func runImport() async {
        guard let url, !loading else { return }
        focused = false
        loading = true
        errorText = nil
        do {
            let draft = try await RecipeImporter.importRecipe(from: url)
            review = DraftItem(draft: draft)
        } catch {
            errorText = error.localizedDescription
        }
        loading = false
    }
}
