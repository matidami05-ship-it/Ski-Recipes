import SwiftUI
import SwiftData

@main
struct SkiRecipesApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: Recipe.self)
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var banner: String?
    @State private var importing = false

    var body: some View {
        RecipeListView()
            .overlay(alignment: .top) {
                if let banner {
                    BannerView(text: banner, busy: importing)
                        .padding(.top, 4)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .task { await importShared() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await importShared() } }
            }
    }

    /// Imports links saved with the Share button while the app was closed.
    @MainActor
    private func importShared() async {
        let urls = SharedQueue.takeAll()
        guard !urls.isEmpty else { return }
        importing = true
        withAnimation { banner = urls.count == 1 ? "Importing shared recipe…" : "Importing \(urls.count) shared recipes…" }
        for url in urls {
            let draft: RecipeDraft
            do { draft = try await RecipeImporter.importRecipe(from: url) } catch { draft = .placeholder(for: url) }
            context.insert(draft.makeRecipe())
        }
        try? context.save()
        importing = false
        withAnimation { banner = urls.count == 1 ? "Recipe saved" : "\(urls.count) recipes saved" }
        try? await Task.sleep(for: .seconds(2.5))
        withAnimation { banner = nil }
    }
}

struct BannerView: View {
    let text: String
    var busy = false

    var body: some View {
        HStack(spacing: 10) {
            if busy { ProgressView() } else { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
            Text(text).font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    }
}
