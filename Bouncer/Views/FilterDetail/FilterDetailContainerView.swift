//
//  FilterDetailContainerView.swift
//  Bouncer
//

import SwiftUI

enum InteractionType: Equatable {
    case add
    case update
}

struct FilterDetailContainerView: View {
    
    var interactionType: InteractionType
    var filterId: UUID?
    /// Kept as is when editing; decides which rules keep filtering on the
    /// free plan.
    var createdAt: Date?
    var selectedDestination: FilterDestination
    /// Lets the list jump to whichever lane the saved rule landed in.
    var onSave: ((FilterDestination) -> Void)?

    @State private var filterType: FilterType
    @State var filterDestination: FilterDestination
    @State private var filterTerm: String
    @State private var exactMatch: Bool
    @State private var useRegex: Bool
    @State private var isCaseSensitive: Bool

    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.analytics) private var analytics

    var body: some View {
        editor
            .onAppear {
                analytics.track(.ruleEditorOpened(interactionType == .add ? .add : .edit))
            }
            // The list's alert can't present over this sheet, so a rejected
            // save would otherwise look like a Save button that does nothing.
            // Pushed for editing, the list's alert is already in front.
            .alert(item: sheetErrorBinding) { error in
                Alert(title: Text("ERROR"), message: error.textView)
            }
            // A swipe shouldn't silently throw away a rule being written.
            .interactiveDismissDisabled(interactionType == .add && !filterTerm.isBlank)
            .presentsPaywall(for: .editorSave)
    }

    private var sheetErrorBinding: Binding<FilterError?> {
        Binding(
            get: { interactionType == .add ? store.state.filters.filterError : nil },
            set: { _ in store.dispatch(.filter(action: .clearError)) }
        )
    }

    @ViewBuilder private var editor: some View {
        switch interactionType {
        case .add:
            FilterDetailView(title: "NEW_FILTER",
                             leadingBarItem: cancelButton,
                             trailingBarItem: saveButton,
                             filterType: $filterType,
                             filterDestination: $filterDestination,
                             filterTerm: $filterTerm,
                             exactMatch: $exactMatch,
                             useRegex: $useRegex,
                             isCaseSensitive: $isCaseSensitive)
        case .update:
            FilterDetailView(isEmbedded: false,
                             title: "UPDATE_FILTER",
                             leadingBarItem: EmptyView(),
                             trailingBarItem: saveButton,
                             filterType: $filterType,
                             filterDestination: $filterDestination,
                             filterTerm: $filterTerm,
                             exactMatch: $exactMatch,
                             useRegex: $useRegex,
                             isCaseSensitive: $isCaseSensitive,
                             onDelete: deleteFilter)
        }
    }
    
}

extension FilterDetailContainerView {
    
    init(interactionType: InteractionType = .add, filter: Filter? = nil, selectedDestination: FilterDestination = .junk,
         onSave: ((FilterDestination) -> Void)? = nil) {
        self.interactionType = interactionType
        self.filterId = filter?.id
        self.createdAt = filter?.createdAt
        self.selectedDestination = selectedDestination
        self.onSave = onSave
        self._filterType = .init(initialValue: filter?.type ?? .any)
        self._filterTerm = .init(initialValue: filter?.phrase ?? "")
        self._filterDestination = .init(initialValue: filter?.editorDestination ?? selectedDestination)
        self._exactMatch = .init(initialValue: false)
        self._useRegex = .init(initialValue: filter?.useRegex ?? false)
        self._isCaseSensitive = .init(initialValue: filter?.caseSensitive ?? false)
    }
    
    private var cancelButton: some View {
        Button("CANCEL", role: .cancel) {
            analytics.track(.ruleEditorCancelled)
            dismiss()
        }
        .accessibilityIdentifier("rule.cancel")
    }

    /// `.disabled` belongs on the button, not on its label — on the label the
    /// control stayed tappable and a blank rule could be saved.
    private var saveButton: some View {
        Button("SAVE", role: .confirm) {
            let outcome = RuleSaveValidator.makeRule(
                id: filterId,
                phrase: filterTerm,
                type: filterType,
                destination: filterDestination,
                useRegex: useRegex,
                existing: store.state.filters.filters
            )
            switch outcome {
            case .accept:
                // The plan can change while the editor is open; keep the draft
                // and offer the subscription rather than dropping it.
                if interactionType == .add,
                   store.state.paywallTrigger(blocking: .filter(action: .add(filter: filterToSave))) != nil {
                    store.dispatch(.purchases(action: .showPaywall(.editorSave)))
                    return
                }
                saveFilter()
                onSave?(filterDestination)
                dismiss()
            case .reject(let message):
                store.dispatch(.filter(action: .error(.invalidRegex(message))))
            case .duplicate:
                store.dispatch(.filter(action: .error(.duplicateRule)))
            }
        }
        .disabled(filterTerm.isBlank)
        .accessibilityIdentifier("rule.save")
    }
    
    private func deleteFilter() {
        guard let filterId else { return }
        analytics.track(.ruleDeleteTapped(.editor))
        store.dispatch(.filter(action: .delete(uuid: filterId)))
        dismiss()
    }

    private func saveFilter() {
        let action: FilterAction = interactionType == .add ? .add(filter: filterToSave) : .update(filter: filterToSave)
        store.dispatch(.filter(action: action))
    }
    
    
    private var filterToSave: Filter {
        var action: FilterDestination
        var subAction: FilterDestination
        switch filterDestination {
        case .promotion, .promotionOffers, .promotionCoupons, .promotionOther:
            action = .promotion
            subAction = filterDestination
        case .transaction, .transactionOrder, .transactionFinance, .transactionReminders, .transactionHealth, .transactionOther:
            action = .transaction
            subAction = filterDestination
        case .junk:
            action = .junk
            subAction = .none
        case .none:
            action = .none
            subAction = .none
        case .allow:
            action = .allow
            subAction = .allow
        }
        let filter = Filter(id: filterId ?? UUID(),
                            phrase: filterTerm.trimmed,
                            type: filterType,
                            action: action,
                            subAction: subAction,
                            useRegex: useRegex,
                            caseSensitive: isCaseSensitive,
                            createdAt: interactionType == .add ? Date() : createdAt)
        return filter
    }
    
}

struct FilterDetailContainerView_Previews: PreviewProvider {
    static var previews: some View {
        FilterDetailContainerView()
    }
}
