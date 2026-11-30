//
//  FilterDetailView.swift
//  Bouncer
//

import SwiftUI

/// The rule editor, used both as a sheet (new rule) and pushed (edit).
///
/// Built around the phrase, because the phrase is the rule. Everything else is
/// two short answers — where to look, where it goes — and the whole thing is
/// summed up in one plain sentence so you can read what you've built without
/// decoding the controls.
struct FilterDetailView<L: View, R: View>: View {

    var isEmbedded = true
    var title: LocalizedStringKey
    var leadingBarItem: L
    var trailingBarItem: R

    @Binding var filterType: FilterType
    @Binding var filterDestination: FilterDestination
    @Binding var filterTerm: String
    @Binding var exactMatch: Bool
    @Binding var useRegex: Bool
    @Binding var isCaseSensitive: Bool
    /// Present when editing an existing rule.
    var onDelete: (() -> Void)? = nil

    @Environment(\.analytics) private var analytics
    @FocusState private var termIsFocused: Bool
    @State private var confirmingDelete = false

    var body: some View {
        if isEmbedded {
            NavigationStack {
                form
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { leadingBarItem }
                        ToolbarItem(placement: .confirmationAction) { trailingBarItem }
                    }
            }
            .presentationDetents([.large])
            .onAppear { termIsFocused = filterTerm.isEmpty }
        } else {
            form
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { trailingBarItem }
                }
        }
    }
}

// MARK: - Form

private extension FilterDetailView {

    static var transactionDestinations: [FilterDestination] {
        [.transactionOrder, .transactionFinance, .transactionReminders, .transactionHealth, .transactionOther]
    }

    static var promotionDestinations: [FilterDestination] {
        [.promotionOffers, .promotionCoupons, .promotionOther]
    }

    var form: some View {
        Form {
            phraseSection
            routingSection
            advancedSection
            if onDelete != nil {
                deleteSection
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: filterDestination) { _, destination in
            analytics.track(.ruleDestinationSelected(destination: destination.rawValue))
        }
        .onChange(of: useRegex) { _, enabled in
            analytics.track(.ruleOptionToggled(.regex, enabled: enabled))
        }
        .onChange(of: isCaseSensitive) { _, enabled in
            analytics.track(.ruleOptionToggled(.caseSensitive, enabled: enabled))
        }
    }

    var phraseSection: some View {
        Section {
            TextField("FILTER_TEXT_PLACEHOLDER", text: $filterTerm, axis: .vertical)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .lineLimit(1...3)
                .focused($termIsFocused)
                .font(useRegex ? .body.monospaced() : .body)
                .accessibilityIdentifier("rule.phrase")
        } header: {
            Text("FILTER_CONTAINS_TEXT_LABEL")
        } footer: {
            Text(summaryText)
                .accessibilityIdentifier("rule.summary")
        }
    }

    /// Menus rather than rows of chips: both answers stay on screen above the
    /// keyboard, and every destination is one tap away instead of behind a
    /// second sheet.
    var routingSection: some View {
        Section {
            Picker(selection: $filterType) {
                ForEach(FilterType.allCases, id: \.self) { type in
                    Label(type.shortTitle, systemImage: type.symbol).tag(type)
                }
            } label: {
                Text("FILTER_SCOPE_SECTION")
            }
            .accessibilityIdentifier("rule.scope")

            Picker(selection: $filterDestination) {
                Section {
                    destinationOption(.allow)
                    destinationOption(.junk)
                }
                Section("TRANSACTIONS") {
                    ForEach(Self.transactionDestinations, id: \.self, content: destinationOption)
                }
                Section("PROMOTIONS") {
                    ForEach(Self.promotionDestinations, id: \.self, content: destinationOption)
                }
            } label: {
                Text("FILTER_ACTION_SECTION")
            } currentValueLabel: {
                // The menu's group headings supply the context for "Other";
                // the collapsed row has none, so it spells the name out.
                Text(filterDestination.category.title)
            }
            .accessibilityIdentifier("rule.destination")
        }
    }

    func destinationOption(_ destination: FilterDestination) -> some View {
        Label(destination.category.shortTitle, systemImage: destination.category.symbol)
            .tag(destination)
    }

    /// Regex and case-sensitivity are for the rules that need precision, so
    /// they sit below the two questions every rule has to answer.
    var advancedSection: some View {
        Section {
            Toggle(isOn: $useRegex) {
                Text("USE_REGULAR_EXPRESSIONS")
                Text("USE_REGULAR_EXPRESSIONS_DETAIL")
            }
            .accessibilityIdentifier("rule.option.regex")

            Toggle(isOn: $isCaseSensitive) {
                Text("IS_CASE_SENSITIVE")
                Text("IS_CASE_SENSITIVE_DETAIL")
            }
            .accessibilityIdentifier("rule.option.caseSensitive")
        } header: {
            Text("ADVANCED")
        } footer: {
            regexPrimerLink
        }
    }

    /// Regular expressions are the one thing in this form that can't be
    /// explained in a sentence, so point at somewhere that teaches them from
    /// nothing rather than trying.
    @ViewBuilder var regexPrimerLink: some View {
        if let url = URL(string: "https://regexone.com") {
            Link("REGEX_LEARN_MORE", destination: url)
                .font(.footnote)
                .environment(\.openURL, OpenURLAction { _ in
                    analytics.track(.regexHelpOpened)
                    return .systemAction
                })
                .accessibilityIdentifier("rule.regexHelp")
        }
    }

    var deleteSection: some View {
        Section {
            Button("DELETE_RULE", role: .destructive) {
                confirmingDelete = true
            }
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("rule.delete")
            .confirmationDialog("DELETE_RULE_CONFIRM", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("DELETE_RULE", role: .destructive) { onDelete?() }
            }
        }
    }
}

// MARK: - Summary

private extension FilterDetailView {

    /// The rule, read back as a sentence. Built from one format string rather
    /// than concatenated fragments so translators control the word order, then
    /// the three substituted values are emphasised by finding them in the
    /// result — which keeps the emphasis wherever the sentence puts them.
    var summaryText: AttributedString {
        let scope = filterType.sentenceFragment
        let phrase = filterTerm.isBlank
            ? String(localized: "RULE_SENTENCE_ANY_PHRASE")
            : "“\(filterTerm.trimmed)”"
        let destination = filterDestination.category.name

        let sentence = useRegex
            ? String(localized: "RULE_SENTENCE_REGEX %1$@ %2$@ %3$@")
            : String(localized: "RULE_SENTENCE %1$@ %2$@ %3$@")
        var plain = String(format: sentence, scope, phrase, destination)
        if isCaseSensitive {
            plain += " " + String(localized: "RULE_SENTENCE_CASE_SENSITIVE")
        }
        var text = AttributedString(plain)

        for (value, colour) in [(scope, Stage.label),
                                (phrase, Stage.label),
                                (destination, filterDestination.category.tint)] {
            if let range = text.range(of: value) {
                text[range].foregroundColor = colour
                text[range].font = .footnote.weight(.semibold)
            }
        }
        return text
    }
}

// MARK: - Sentence fragments

extension FilterType {
    /// The clause this scope contributes to the plain-language summary.
    var sentenceFragment: String {
        switch self {
        case .any: return String(localized: "RULE_SENTENCE_SCOPE_ANY")
        case .sender: return String(localized: "RULE_SENTENCE_SCOPE_SENDER")
        case .message: return String(localized: "RULE_SENTENCE_SCOPE_MESSAGE")
        }
    }
}

#Preview {
    FilterDetailView(title: "NEW_FILTER",
                     leadingBarItem: Button("CANCEL") {},
                     trailingBarItem: Button("SAVE") {},
                     filterType: .constant(.sender),
                     filterDestination: .constant(.promotionOffers),
                     filterTerm: .constant("casino"),
                     exactMatch: .constant(false),
                     useRegex: .constant(false),
                     isCaseSensitive: .constant(false))
}
