import SwiftUI
import UIKit
import SwiftData

struct RecipeDetailView: View {
    @Bindable var recipe: Recipe
    /// Called before the recipe is deleted, so a side-by-side layout can close it.
    var onDeleted: (() -> Void)? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var servings = 0
    @State private var checked: Set<Int> = []
    @State private var editing: DraftItem?
    @State private var cooking = false
    @State private var confirmDelete = false
    @State private var toast: String?

    private var factor: Double {
        guard recipe.servings > 0, servings > 0 else { return 1 }
        return Double(servings) / Double(recipe.servings)
    }

    private var scaledIngredients: [String] {
        recipe.ingredients.map { RecipeText.isHeader($0) ? $0 : IngredientScaler.scale($0, by: factor) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                RecipeImage(recipe: recipe, iconSize: 54)
                    .frame(height: 260)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                header
                if !recipe.ingredients.isEmpty { ingredientsSection }
                if !recipe.steps.isEmpty { stepsSection }
                if !recipe.notes.isEmpty { notesSection }
                if recipe.ingredients.isEmpty && recipe.steps.isEmpty {
                    Button { startEditing() } label: {
                        Label("Add ingredients and steps", systemImage: "square.and.pencil")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                footer
            }
            .padding(.horizontal)
            .padding(.bottom, recipe.steps.isEmpty ? 24 : 96)
        }
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if !recipe.steps.isEmpty {
                Button { cooking = true } label: {
                    Label("Start Cooking", systemImage: "flame.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
        }
        .overlay(alignment: .top) {
            if let toast { BannerView(text: toast).transition(.move(edge: .top).combined(with: .opacity)) }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    withAnimation { recipe.isFavorite.toggle() }
                } label: {
                    Image(systemName: recipe.isFavorite ? "heart.fill" : "heart")
                        .foregroundStyle(recipe.isFavorite ? Color.red : Color.accentColor)
                }
                Menu {
                    Button { startEditing() } label: { Label("Edit", systemImage: "pencil") }
                    ShareLink(item: recipe.shareText) { Label("Share Recipe", systemImage: "square.and.arrow.up") }
                    Button { copyIngredients() } label: { Label("Copy Ingredients", systemImage: "doc.on.doc") }
                    Button { markCooked() } label: { Label("I Made This", systemImage: "checkmark.seal") }
                    if let url = URL(string: recipe.sourceURL), !recipe.sourceURL.isEmpty {
                        Button { openURL(url) } label: { Label("Open Original Page", systemImage: "safari") }
                    }
                    Divider()
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(item: $editing) { item in
            NavigationStack { RecipeEditView(draft: item.draft, recipe: recipe) }
        }
        .fullScreenCover(isPresented: $cooking) {
            CookModeView(title: recipe.displayTitle,
                         steps: recipe.steps,
                         ingredients: scaledIngredients,
                         servings: servings) {
                markCooked()
            }
        }
        .confirmationDialog("Delete \(recipe.displayTitle)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Recipe", role: .destructive) { deleteRecipe() }
        }
        .onAppear { if servings == 0 { servings = max(1, recipe.servings) } }
        .onChange(of: recipe.servings) { _, new in servings = max(1, new) }
    }

    // MARK: Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !recipe.category.isEmpty {
                Text(recipe.category.uppercased())
                    .font(.caption.weight(.bold))
                    .tracking(1)
                    .foregroundStyle(Color.accentColor)
            }
            Text(recipe.displayTitle)
                .font(.system(.largeTitle, design: .serif, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
            if !recipe.summary.isEmpty {
                Text(recipe.summary)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                if recipe.prepMinutes > 0 { infoTile("Prep", Recipe.durationText(recipe.prepMinutes), "timer") }
                if recipe.cookMinutes > 0 { infoTile("Cook", Recipe.durationText(recipe.cookMinutes), "flame") }
                if recipe.prepMinutes > 0 && recipe.cookMinutes > 0 { infoTile("Total", recipe.timeText, "clock") }
                infoTile("Serves", "\(recipe.servings)", "person.2")
            }

            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { i in
                    Button {
                        withAnimation(.snappy) { recipe.rating = recipe.rating == i ? 0 : i }
                    } label: {
                        Image(systemName: i <= recipe.rating ? "star.fill" : "star")
                            .foregroundStyle(i <= recipe.rating ? Color.yellow : Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                if recipe.timesCooked > 0 {
                    Text(recipe.timesCooked == 1 ? "Made once" : "Made \(recipe.timesCooked) times")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .font(.title3)

            if !recipe.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(recipe.tags, id: \.self) { tag in
                            Text(tag)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }
        }
    }

    private func infoTile(_ label: String, _ value: String, _ icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.subheadline).foregroundStyle(Color.accentColor)
            Text(value).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var ingredientsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionTitle("Ingredients")
                Spacer()
                HStack(spacing: 0) {
                    Button { if servings > 1 { servings -= 1 } } label: {
                        Image(systemName: "minus").frame(width: 34, height: 30)
                    }
                    Text("\(servings) \(servings == 1 ? "serving" : "servings")")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .frame(minWidth: 92)
                    Button { if servings < 200 { servings += 1 } } label: {
                        Image(systemName: "plus").frame(width: 34, height: 30)
                    }
                }
                .background(Color(.secondarySystemBackground), in: Capsule())
            }
            if servings != recipe.servings {
                Button("Back to \(recipe.servings) servings") { servings = recipe.servings }
                    .font(.caption)
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(scaledIngredients.enumerated()), id: \.offset) { index, line in
                    if RecipeText.isHeader(line) {
                        Text(line)
                            .font(.subheadline.weight(.bold))
                            .padding(.top, index == 0 ? 0 : 14)
                            .padding(.bottom, 4)
                    } else {
                        Button {
                            withAnimation(.snappy) {
                                if checked.contains(index) { checked.remove(index) } else { checked.insert(index) }
                            }
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Image(systemName: checked.contains(index) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(checked.contains(index) ? Color.accentColor : Color.secondary)
                                Text(line)
                                    .strikethrough(checked.contains(index))
                                    .foregroundStyle(checked.contains(index) ? Color.secondary : Color.primary)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var stepsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Steps")
            ForEach(Array(numberedSteps.enumerated()), id: \.offset) { _, item in
                if let number = item.number {
                    HStack(alignment: .top, spacing: 14) {
                        Text("\(number)")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(Color.accentColor, in: Circle())
                        Text(item.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    Text(item.text)
                        .font(.subheadline.weight(.bold))
                        .padding(.top, 6)
                }
            }
        }
    }

    private var numberedSteps: [(number: Int?, text: String)] {
        var n = 0
        return recipe.steps.map { line -> (number: Int?, text: String) in
            if RecipeText.isHeader(line) { return (nil, line) }
            n += 1
            return (n, line)
        }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Notes")
            Text(recipe.notes)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Color.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let host = recipe.sourceHost, let url = URL(string: recipe.sourceURL) {
                Button { openURL(url) } label: {
                    Label("From \(host)", systemImage: "link")
                }
                .font(.subheadline)
            }
            Text("Added \(recipe.createdAt.formatted(date: .abbreviated, time: .omitted))"
                 + (recipe.lastCookedAt.map { " · Last made \($0.formatted(date: .abbreviated, time: .omitted))" } ?? ""))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.system(.title2, design: .serif, weight: .bold))
    }

    // MARK: Actions

    private func startEditing() {
        editing = DraftItem(draft: RecipeDraft(recipe: recipe))
    }

    private func copyIngredients() {
        UIPasteboard.general.string = scaledIngredients.joined(separator: "\n")
        showToast("Ingredients copied")
    }

    private func markCooked() {
        recipe.timesCooked += 1
        recipe.lastCookedAt = Date()
        try? context.save()
        showToast("Nice! Marked as made")
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation { toast = nil }
        }
    }

    private func deleteRecipe() {
        let target = recipe
        onDeleted?()
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            context.delete(target)
            try? context.save()
        }
    }
}
