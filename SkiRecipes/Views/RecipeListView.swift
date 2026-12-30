import SwiftUI
import SwiftData

enum LibraryFilter: Hashable {
    case all, favorites, category(String)
}

enum LibrarySort: String, CaseIterable, Identifiable {
    case newest = "Newest"
    case name = "Name"
    case quickest = "Quickest"
    case topRated = "Top Rated"
    case mostCooked = "Most Cooked"
    var id: String { rawValue }
}

struct RecipeListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Recipe.createdAt, order: .reverse) private var recipes: [Recipe]

    @State private var path: [Recipe] = []
    @State private var search = ""
    @State private var filter: LibraryFilter = .all
    @AppStorage("librarySort") private var sort: LibrarySort = .newest
    @State private var showImport = false
    @State private var newDraft: DraftItem?
    @State private var toDelete: Recipe?

    private var categories: [String] {
        Array(Set(recipes.map(\.category).filter { !$0.isEmpty })).sorted()
    }

    private var filtered: [Recipe] {
        var list = recipes
        switch filter {
        case .all: break
        case .favorites: list = list.filter(\.isFavorite)
        case .category(let c): list = list.filter { $0.category == c }
        }
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty { list = list.filter { $0.matches(q) } }
        switch sort {
        case .newest: break
        case .name: list.sort { $0.displayTitle.localizedCaseInsensitiveCompare($1.displayTitle) == .orderedAscending }
        case .quickest: list.sort { ($0.totalMinutes == 0 ? Int.max : $0.totalMinutes) < ($1.totalMinutes == 0 ? Int.max : $1.totalMinutes) }
        case .topRated: list.sort { $0.rating > $1.rating }
        case .mostCooked: list.sort { $0.timesCooked > $1.timesCooked }
        }
        return list
    }

    @Environment(\.horizontalSizeClass) private var widthClass
    @State private var selected: Recipe?

    private var isWide: Bool { widthClass == .regular }

    var body: some View {
        Group {
            if isWide {
                // iPhone Duo inner display: recipes on one side of the fold, the open recipe on the other.
                GeometryReader { geo in
                    NavigationSplitView(columnVisibility: .constant(.all)) {
                        browser
                            .navigationSplitViewColumnWidth(geo.size.width / 2)
                    } detail: {
                        NavigationStack {
                            if let selected {
                                RecipeDetailView(recipe: selected) { self.selected = nil }
                                    .id(selected.id)
                            } else {
                                ContentUnavailableView("Pick a recipe", systemImage: "fork.knife",
                                                       description: Text("Choose a recipe on the left to see it here."))
                            }
                        }
                    }
                    .navigationSplitViewStyle(.balanced)
                }
            } else {
                NavigationStack(path: $path) {
                    browser
                        .navigationDestination(for: Recipe.self) { recipe in
                            RecipeDetailView(recipe: recipe)
                        }
                }
            }
        }
        // Keep the open recipe when the phone is folded or unfolded.
        .onChange(of: isWide) { _, wide in
            if wide {
                if let last = path.last { selected = last }
                path = []
            } else if let selected {
                path = [selected]
            }
        }
        .sheet(isPresented: $showImport) {
            ImportView { recipe in open(recipe) }
        }
        .sheet(item: $newDraft) { item in
            NavigationStack {
                RecipeEditView(draft: item.draft, recipe: nil)
            }
        }
        .confirmationDialog("Delete this recipe?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let toDelete {
                    if selected?.id == toDelete.id { selected = nil }
                    path.removeAll { $0.id == toDelete.id }
                    context.delete(toDelete)
                    try? context.save()
                }
                toDelete = nil
            }
        } message: {
            Text(toDelete?.displayTitle ?? "")
        }
    }

    private func open(_ recipe: Recipe) {
        if isWide { selected = recipe } else { path.append(recipe) }
    }

    private var browser: some View {
        Group {
            if recipes.isEmpty {
                emptyState
            } else {
                library
            }
        }
        .navigationTitle("Recipes")
        .searchable(text: $search, prompt: "Recipes, ingredients, tags")
        .toolbar { toolbar }
    }

    private var library: some View {
        ScrollView {
            filterBar
            if filtered.isEmpty {
                Group {
                    if search.isEmpty {
                        ContentUnavailableView("Nothing here yet", systemImage: filter == .favorites ? "heart" : "tray",
                                               description: Text(filter == .favorites ? "Tap the heart on a recipe to add it to Favorites." : "No recipes in this category."))
                    } else {
                        ContentUnavailableView.search(text: search)
                    }
                }
                .padding(.top, 40)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 14)], spacing: 18) {
                ForEach(filtered) { recipe in
                    Button {
                        open(recipe)
                    } label: {
                        RecipeCard(recipe: recipe)
                            .padding(4)
                            .background(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .stroke(Color.accentColor, lineWidth: isWide && selected?.id == recipe.id ? 3 : 0)
                            )
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            recipe.isFavorite.toggle()
                        } label: {
                            Label(recipe.isFavorite ? "Remove from Favorites" : "Add to Favorites",
                                  systemImage: recipe.isFavorite ? "heart.slash" : "heart")
                        }
                        ShareLink(item: recipe.shareText) { Label("Share", systemImage: "square.and.arrow.up") }
                        Button(role: .destructive) { toDelete = recipe } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", icon: nil, value: .all)
                chip("Favorites", icon: "heart.fill", value: .favorites)
                ForEach(categories, id: \.self) { c in chip(c, icon: nil, value: .category(c)) }
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
        }
    }

    private func chip(_ title: String, icon: String?, value: LibraryFilter) -> some View {
        let selected = filter == value
        return Button {
            withAnimation(.snappy) { filter = value }
        } label: {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon).font(.caption) }
                Text(title).font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(selected ? Color.accentColor : Color(.secondarySystemBackground), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                Picker("Sort", selection: $sort) {
                    ForEach(LibrarySort.allCases) { Text($0.rawValue).tag($0) }
                }
                if !recipes.isEmpty {
                    Divider()
                    Button {
                        if let pick = (filtered.isEmpty ? recipes : filtered).randomElement() { open(pick) }
                    } label: {
                        Label("What Should I Cook?", systemImage: "dice")
                    }
                }
            } label: {
                Image(systemName: "line.3.horizontal.decrease.circle")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { showImport = true } label: { Label("Import from Website", systemImage: "globe") }
                Button { newDraft = DraftItem(draft: RecipeDraft()) } label: { Label("Write a Recipe", systemImage: "square.and.pencil") }
            } label: {
                Image(systemName: "plus.circle.fill").font(.title3)
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No recipes yet", systemImage: "fork.knife")
        } description: {
            Text("Import a recipe from any website, share one from Safari with the Share button, or write your own.")
        } actions: {
            Button { showImport = true } label: { Label("Import from Website", systemImage: "globe") }
                .buttonStyle(.borderedProminent)
            Button { newDraft = DraftItem(draft: RecipeDraft()) } label: { Label("Write a Recipe", systemImage: "square.and.pencil") }
                .buttonStyle(.bordered)
        }
    }
}

struct RecipeCard: View {
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            RecipeImage(recipe: recipe)
                .frame(height: 150)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if recipe.isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(7)
                            .background(.black.opacity(0.35), in: Circle())
                            .padding(8)
                    }
                }
            Text(recipe.displayTitle)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                if recipe.totalMinutes > 0 {
                    Label(recipe.timeText, systemImage: "clock").labelStyle(.titleAndIcon)
                }
                if recipe.rating > 0 {
                    Label("\(recipe.rating)", systemImage: "star.fill")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .contentShape(Rectangle())
    }
}
