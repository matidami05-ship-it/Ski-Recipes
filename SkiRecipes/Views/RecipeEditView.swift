import SwiftUI
import SwiftData
import PhotosUI

struct RecipeEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var draft: RecipeDraft
    private let recipe: Recipe?
    private let onSaved: ((Recipe) -> Void)?

    @State private var ingredientsText: String
    @State private var stepsText: String
    @State private var tagsText: String
    @State private var photoItem: PhotosPickerItem?
    @State private var loadingPhoto = false

    init(draft: RecipeDraft, recipe: Recipe?, onSaved: ((Recipe) -> Void)? = nil) {
        _draft = State(initialValue: draft)
        self.recipe = recipe
        self.onSaved = onSaved
        _ingredientsText = State(initialValue: draft.ingredients.joined(separator: "\n"))
        _stepsText = State(initialValue: draft.steps.joined(separator: "\n"))
        _tagsText = State(initialValue: draft.tags.joined(separator: ", "))
    }

    private var canSave: Bool { !draft.title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        Form {
            Section {
                photoPicker
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)

            Section("Recipe") {
                TextField("Title", text: $draft.title)
                    .font(.headline)
                TextField("Short description", text: $draft.summary, axis: .vertical)
                    .lineLimit(1...4)
                HStack {
                    TextField("Category", text: $draft.category)
                    Menu {
                        ForEach(RecipeCategories.presets, id: \.self) { c in
                            Button(c) { draft.category = c }
                        }
                    } label: {
                        Image(systemName: "chevron.up.chevron.down")
                    }
                }
                TextField("Tags (comma separated)", text: $tagsText)
                    .textInputAutocapitalization(.never)
            }

            Section("Time & Servings") {
                Stepper(value: $draft.servings, in: 1...100) {
                    LabeledContent("Servings", value: "\(draft.servings)")
                }
                Stepper(value: $draft.prepMinutes, in: 0...1440, step: 5) {
                    LabeledContent("Prep time", value: draft.prepMinutes == 0 ? "—" : Recipe.durationText(draft.prepMinutes))
                }
                Stepper(value: $draft.cookMinutes, in: 0...1440, step: 5) {
                    LabeledContent("Cook time", value: draft.cookMinutes == 0 ? "—" : Recipe.durationText(draft.cookMinutes))
                }
            }

            Section {
                TextEditor(text: $ingredientsText)
                    .frame(minHeight: 160)
            } header: {
                Text("Ingredients")
            } footer: {
                Text("One ingredient per line. End a line with “:” to make a heading, like “For the sauce:”.")
            }

            Section {
                TextEditor(text: $stepsText)
                    .frame(minHeight: 220)
            } header: {
                Text("Steps")
            } footer: {
                Text("One step per line. Times like “bake 25 minutes” get a timer button in Cook Mode.")
            }

            Section("Notes") {
                TextEditor(text: $draft.notes)
                    .frame(minHeight: 80)
            }

            Section("Source") {
                TextField("Website link", text: $draft.sourceURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        }
        .navigationTitle(recipe == nil ? "New Recipe" : "Edit Recipe")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            loadingPhoto = true
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    let compressed = ImageTools.compressed(data)
                    await MainActor.run { draft.imageData = compressed ?? draft.imageData }
                }
                await MainActor.run { loadingPhoto = false; photoItem = nil }
            }
        }
    }

    private var photoPicker: some View {
        ZStack(alignment: .bottomTrailing) {
            RecipeImage(data: draft.imageData, iconSize: 44)
                .frame(height: 210)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    if loadingPhoto { ProgressView().tint(.white).controlSize(.large) }
                }
            HStack(spacing: 8) {
                if draft.imageData != nil {
                    Button(role: .destructive) {
                        draft.imageData = nil
                    } label: {
                        Image(systemName: "trash")
                            .padding(10)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label(draft.imageData == nil ? "Add Photo" : "Change Photo", systemImage: "camera.fill")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.ultraThinMaterial, in: Capsule())
                }
            }
            .buttonStyle(.plain)
            .padding(12)
        }
    }

    private func lines(_ text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private func save() {
        var d = draft
        d.title = d.title.trimmingCharacters(in: .whitespacesAndNewlines)
        d.summary = d.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        d.category = d.category.trimmingCharacters(in: .whitespacesAndNewlines)
        d.notes = d.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        d.sourceURL = d.sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        d.ingredients = lines(ingredientsText)
        d.steps = lines(stepsText)
        d.tags = tagsText.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        let saved: Recipe
        if let recipe {
            d.apply(to: recipe)
            saved = recipe
        } else {
            saved = d.makeRecipe()
            context.insert(saved)
        }
        try? context.save()
        if let onSaved { onSaved(saved) } else { dismiss() }
    }
}
