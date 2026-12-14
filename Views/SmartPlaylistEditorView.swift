import SwiftData
import SwiftUI

struct SmartPlaylistEditorView: View {
    @EnvironmentObject private var library: LibraryService
    @Environment(\.horizonPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var rules: [SmartRule] = [SmartRule(field: .artist, comparison: .contains)]
    @State private var limitText = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvas.color.ignoresSafeArea()
                Form {
                    Section("Name") {
                        TextField("Smart playlist name", text: $name)
                    }
                    Section("Rules (all must match)") {
                        ForEach(rules.indices, id: \.self) { index in
                            ruleEditor(index: index)
                        }
                        .onDelete { offsets in
                            rules.remove(atOffsets: offsets)
                            if rules.isEmpty { rules.append(SmartRule(field: .artist, comparison: .contains)) }
                        }
                        Button {
                            rules.append(SmartRule(field: .genre, comparison: .contains))
                        } label: {
                            Label("Add Rule", systemImage: "plus")
                        }
                    }
                    Section("Limit") {
                        TextField("Optional track limit", text: $limitText)
                            .keyboardType(.numberPad)
                    }
                    if let errorMessage {
                        Section {
                            Text(errorMessage)
                                .font(HorizonTypography.footnote.font)
                                .foregroundStyle(palette.destructive.color)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("New Smart Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }.fontWeight(.semibold)
                }
            }
        }
    }

    @ViewBuilder
    private func ruleEditor(index: Int) -> some View {
        let rule = rules[index]
        VStack(alignment: .leading, spacing: HorizonSpacing.x2) {
            Picker("Field", selection: Binding(
                get: { rules[index].field },
                set: { newValue in
                    rules[index].field = newValue
                    switch newValue {
                    case .isFavorite, .lossless, .hiRes:
                        rules[index].comparison = .isTrue
                    case .rating, .minRating, .minPlayCount, .notPlayedRecently:
                        rules[index].comparison = .atLeast
                        if rules[index].numberValue == 0 { rules[index].numberValue = 3 }
                    default:
                        rules[index].comparison = .contains
                    }
                }
            )) {
                ForEach(SmartRule.Field.allCases, id: \.self) { field in
                    Text(fieldTitle(field)).tag(field)
                }
            }
            if !isBooleanField(rule.field) {
                Picker("Comparison", selection: Binding(
                    get: { rules[index].comparison },
                    set: { rules[index].comparison = $0 }
                )) {
                    ForEach(comparisonOptions(for: rule.field), id: \.self) { comparison in
                        Text(comparisonTitle(comparison)).tag(comparison)
                    }
                }
                if isNumericField(rule.field) {
                    Stepper(value: Binding(
                        get: { rules[index].numberValue },
                        set: { rules[index].numberValue = $0 }
                    ), in: 0...1000, step: rule.field == .rating || rule.field == .minRating ? 1 : 1) {
                        Text("Value: \(Int(rules[index].numberValue))")
                            .font(HorizonTypography.callout.font.monospacedDigit())
                    }
                } else {
                    TextField("Value", text: Binding(
                        get: { rules[index].value },
                        set: { rules[index].value = $0 }
                    ))
                    .textInputAutocapitalization(.never)
                }
            }
        }
        .padding(.vertical, HorizonSpacing.x1)
    }

    private func isBooleanField(_ field: SmartRule.Field) -> Bool {
        [.isFavorite, .lossless, .hiRes].contains(field)
    }

    private func isNumericField(_ field: SmartRule.Field) -> Bool {
        [.rating, .minRating, .minPlayCount, .notPlayedRecently].contains(field)
    }

    private func comparisonOptions(for field: SmartRule.Field) -> [SmartRule.Comparison] {
        if isNumericField(field) { return [.atLeast, .atMost, .equals] }
        return [.contains, .equals]
    }

    private func fieldTitle(_ field: SmartRule.Field) -> String {
        switch field {
        case .title: return "Title"
        case .artist: return "Artist"
        case .album: return "Album"
        case .genre: return "Genre"
        case .isFavorite: return "Favorite"
        case .rating: return "Rating"
        case .minRating: return "Minimum Rating"
        case .lossless: return "Lossless"
        case .hiRes: return "Hi-Res"
        case .minPlayCount: return "Minimum Play Count"
        case .notPlayedRecently: return "Not Played In (days)"
        }
    }

    private func comparisonTitle(_ comparison: SmartRule.Comparison) -> String {
        switch comparison {
        case .contains: return "Contains"
        case .equals: return "Equals"
        case .atLeast: return "At Least"
        case .atMost: return "At Most"
        case .isTrue: return "Is True"
        }
    }

    private func save() {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            errorMessage = "Give the smart playlist a name."
            return
        }
        let invalid = rules.contains { rule in
            if isBooleanField(rule.field) { return false }
            if isNumericField(rule.field) { return false }
            return rule.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if invalid {
            errorMessage = "Fill in a value for every rule."
            return
        }
        let limit = Int(limitText).flatMap { $0 > 0 ? $0 : nil }
        let smart = SmartPlaylist(name: cleaned, rulesJSON: "[]", limit: limit)
        smart.rules = rules
        library.context.insert(smart)
        try? library.context.save()
        dismiss()
    }
}
