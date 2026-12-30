import SwiftUI
import UIKit
import UserNotifications
import AudioToolbox

/// Big-text, one-step-at-a-time view that keeps the screen awake while you cook.
struct CookModeView: View {
    let title: String
    let ingredients: [String]
    let servings: Int
    var onFinished: () -> Void

    private let steps: [String]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var widthClass
    @State private var index = 0
    @State private var showIngredients = false
    @StateObject private var timer = CookTimer()

    init(title: String, steps: [String], ingredients: [String], servings: Int, onFinished: @escaping () -> Void) {
        self.title = title
        self.steps = steps.filter { !RecipeText.isHeader($0) }
        self.ingredients = ingredients
        self.servings = servings
        self.onFinished = onFinished
    }

    private var isLast: Bool { index >= steps.count - 1 }

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                stepsColumn
                    .frame(maxWidth: .infinity)
                if widthClass == .regular {
                    // iPhone Duo inner display: ingredients stay open on the other side of the fold.
                    Divider().ignoresSafeArea()
                    ingredientsPanel
                        .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
                if widthClass != .regular {
                    ToolbarItem(placement: .primaryAction) {
                        Button { showIngredients = true } label: { Label("Ingredients", systemImage: "list.bullet") }
                    }
                }
            }
            .sheet(isPresented: $showIngredients) {
                NavigationStack {
                    ingredientsList
                        .navigationTitle("Ingredients · \(servings) servings")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) { Button("Done") { showIngredients = false } }
                        }
                }
                .presentationDetents([.medium, .large])
            }
            .alert("Timer done", isPresented: $timer.finished) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("\(timer.label) is ready.")
            }
            .onChange(of: widthClass) { _, new in
                if new == .regular { showIngredients = false }
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            timer.cancel()
        }
    }

    private var ingredientsPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("INGREDIENTS · \(servings) SERVINGS")
                .font(.subheadline.weight(.bold))
                .tracking(1)
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 20)
                .padding(.top, 12)
            ingredientsList
        }
    }

    private var ingredientsList: some View {
        List(Array(ingredients.enumerated()), id: \.offset) { _, line in
            if RecipeText.isHeader(line) {
                Text(line).font(.headline)
            } else {
                Text(line).font(.title3)
            }
        }
        .listStyle(.plain)
    }

    private var stepsColumn: some View {
            VStack(spacing: 0) {
                ProgressView(value: Double(index + 1), total: Double(max(steps.count, 1)))
                    .tint(Color.accentColor)
                    .padding(.horizontal)
                    .padding(.top, 4)

                TabView(selection: $index) {
                    ForEach(steps.indices, id: \.self) { i in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 22) {
                                Text("STEP \(i + 1) OF \(steps.count)")
                                    .font(.subheadline.weight(.bold))
                                    .tracking(1)
                                    .foregroundStyle(Color.accentColor)
                                Text(steps[i])
                                    .font(.system(size: 28, weight: .medium, design: .serif))
                                    .lineSpacing(6)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let minutes = CookTimer.minutes(in: steps[i]) {
                                    Button {
                                        timer.start(minutes: minutes, label: "Step \(i + 1)", recipe: title)
                                    } label: {
                                        Label("Start \(Recipe.durationText(minutes)) timer", systemImage: "timer")
                                            .font(.headline)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.large)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(24)
                        }
                        .tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                if timer.isRunning { timerBar }

                HStack(spacing: 12) {
                    Button {
                        withAnimation { index -= 1 }
                    } label: {
                        Label("Back", systemImage: "chevron.left").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(index == 0)

                    Button {
                        if isLast {
                            onFinished()
                            dismiss()
                        } else {
                            withAnimation { index += 1 }
                        }
                    } label: {
                        Label(isLast ? "Done" : "Next", systemImage: isLast ? "checkmark" : "chevron.right")
                            .labelStyle(TrailingIconLabelStyle(trailing: !isLast))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .controlSize(.large)
                .font(.headline)
                .padding()
            }
    }

    private var timerBar: some View {
        HStack {
            Image(systemName: "timer").foregroundStyle(Color.accentColor)
            Text(timer.label).font(.subheadline.weight(.semibold))
            Spacer()
            Text(timer.remainingText)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
            Button { timer.cancel() } label: {
                Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

private struct TrailingIconLabelStyle: LabelStyle {
    var trailing: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            if trailing {
                configuration.title
                configuration.icon
            } else {
                configuration.icon
                configuration.title
            }
        }
    }
}

private let cookTimerNotificationID = "cook-timer"

@MainActor
final class CookTimer: ObservableObject {
    @Published var endDate: Date?
    @Published var remaining: TimeInterval = 0
    @Published var label = ""
    @Published var finished = false

    private var ticker: Timer?

    var isRunning: Bool { endDate != nil }

    var remainingText: String {
        let total = Int(remaining.rounded(.up))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    func start(minutes: Int, label: String, recipe: String) {
        cancel()
        self.label = label
        let end = Date().addingTimeInterval(TimeInterval(minutes * 60))
        withAnimation { endDate = end }
        remaining = end.timeIntervalSinceNow
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }

        // Alert even if the phone is locked or you leave the app.
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Timer done"
            content.body = "\(label) of \(recipe) is ready."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(minutes * 60), repeats: false)
            center.add(UNNotificationRequest(identifier: cookTimerNotificationID, content: content, trigger: trigger))
        }
    }

    private func tick() {
        guard let endDate else { return }
        remaining = max(0, endDate.timeIntervalSinceNow)
        if remaining <= 0 {
            ticker?.invalidate()
            ticker = nil
            withAnimation { self.endDate = nil }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            AudioServicesPlayAlertSound(SystemSoundID(1005))
            finished = true
        }
    }

    func cancel() {
        ticker?.invalidate()
        ticker = nil
        withAnimation { endDate = nil }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [cookTimerNotificationID])
    }

    /// Finds a cooking time in a step: "bake 25 minutes", "simmer 1 to 2 hours", "rest 10-15 mins".
    static func minutes(in text: String) -> Int? {
        let pattern = #"(\d+)(?:\s*(?:-|–|to)\s*(\d+))?\s*(hours?|hrs?|minutes?|mins?)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let first = Int(ns.substring(with: m.range(at: 1))) ?? 0
        var value = first
        if m.range(at: 2).location != NSNotFound, let second = Int(ns.substring(with: m.range(at: 2))) {
            value = max(first, second)
        }
        let unit = ns.substring(with: m.range(at: 3)).lowercased()
        let minutes = unit.hasPrefix("h") ? value * 60 : value
        return (1...1440).contains(minutes) ? minutes : nil
    }
}
