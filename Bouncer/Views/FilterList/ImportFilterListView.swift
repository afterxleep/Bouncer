//
//  ImportFilterListView.swift
//  Bouncer
//

import SwiftUI

/// Review step for an imported file: pick which rules to keep before they're
/// written to the store.
struct ImportFilterListView: View {
    var existingFilters: [Filter]
    var filters: [Filter]
    let onAdd: ([Filter]) -> Void
    let onCancel: () -> Void
    /// How many more rules this customer may add.
    var allowance: RuleAllowance
    var onUpgrade: () -> Void

    private let newFilters: [Filter]
    private let duplicateFilters: [Filter]

    @State private var selectedFilters: Set<Filter> = []
    @Environment(\.analytics) private var analytics

    init(existingFilters: [Filter],
         filters: [Filter],
         allowance: RuleAllowance,
         onAdd: @escaping ([Filter]) -> Void,
         onCancel: @escaping () -> Void,
         onUpgrade: @escaping () -> Void) {
        self.allowance = allowance
        self.onUpgrade = onUpgrade
        self.existingFilters = existingFilters
        self.filters = filters
        self.newFilters = filters.filter { !existingFilters.contains($0) }
        self.duplicateFilters = filters.filter { existingFilters.contains($0) }
        self.onAdd = onAdd
        self.onCancel = onCancel
        self._selectedFilters = .init(initialValue: Set(self.newFilters))
    }

    var body: some View {
        NavigationStack {
            list
                .navigationTitle("IMPORT_TITLE")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("CANCEL", role: .cancel) {
                            analytics.track(.importCancelled)
                            onCancel()
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) { selectionMenu }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            onAdd(Array(selectedFilters))
                        } label: {
                            // "Add 0" reads like a broken string; drop the
                            // count entirely when nothing is selected.
                            if selectedFilters.isEmpty {
                                Text("IMPORT_CONFIRM_EMPTY")
                            } else {
                                Text("IMPORT_CONFIRM \(selectedFilters.count)")
                            }
                        }
                        .disabled(selectedFilters.isEmpty || isOverLimit)
                        .accessibilityIdentifier("import.confirm")
                    }
                }
        }
    }
}

// MARK: - Content

private extension ImportFilterListView {

    /// The selection is larger than the free plan has room for.
    var isOverLimit: Bool {
        !allowance.canAdd(selectedFilters.count)
    }

    @ViewBuilder func limitNotice(remaining: Int) -> some View {
        Section {
            VStack(alignment: .leading, spacing: Metrics.m) {
                Label {
                    Text(remaining == 0 ? "IMPORT_LIMIT_FULL" : "IMPORT_LIMIT_NOTICE \(remaining)")
                        .font(.subheadline)
                        .foregroundStyle(Stage.label)
                } icon: {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(Brand.junk)
                }
                Button("PLAN_UPGRADE", action: onUpgrade)
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .accessibilityIdentifier("import.upgrade")
            }
            .padding(.vertical, Metrics.xs)
        }
    }

    @ViewBuilder var list: some View {
        if filters.isEmpty {
            ContentUnavailableView("EMPTY_IMPORT_FILE",
                                   systemImage: "doc",
                                   description: Text("EMPTY_IMPORT_FILE_DETAIL"))
        } else {
            List {
                if isOverLimit, let remaining = allowance.remaining {
                    limitNotice(remaining: remaining)
                }
                if !newFilters.isEmpty {
                    group("NEW_FILTERS", footer: "NEW_FILTERS_FOOTER", items: newFilters)
                }
                if !duplicateFilters.isEmpty {
                    group("DUPLICATE_FILTERS", footer: "DUPLICATE_FILTERS_FOOTER", items: duplicateFilters)
                }
            }
            .listStyle(.insetGrouped)
        }
    }

    func group(_ title: LocalizedStringKey,
               footer: LocalizedStringKey,
               items: [Filter]) -> some View {
        Section {
            ForEach(items) { row($0) }
        } header: {
            Text(title)
        } footer: {
            Text(footer)
        }
    }

    func row(_ filter: Filter) -> some View {
        let isSelected = selectedFilters.contains(filter)
        return Button {
            toggle(filter)
        } label: {
            HStack(spacing: Metrics.m) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Brand.tint : Stage.quaternary)
                    .contentTransition(.symbolEffect(.replace))
                RuleRow(filter: filter, showsCategory: true, showsChevron: false)
            }
        }
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }

    var selectionMenu: some View {
        Menu {
            Button("SELECT_ALL", systemImage: "checklist.checked") {
                analytics.track(.importSelectionChanged(.all))
                selectedFilters = Set(filters)
            }
            Button("SELECT_NEW", systemImage: "checklist") {
                analytics.track(.importSelectionChanged(.new))
                selectedFilters = Set(newFilters)
            }
            Button("SELECT_NONE", systemImage: "checklist.unchecked") {
                analytics.track(.importSelectionChanged(.none))
                selectedFilters = []
            }
        } label: {
            Label("SELECTION_OPTIONS", systemImage: "checklist")
        }
    }

    func toggle(_ filter: Filter) {
        if selectedFilters.contains(filter) {
            selectedFilters.remove(filter)
        } else {
            selectedFilters.insert(filter)
        }
    }
}

#Preview {
    ImportFilterListView(
        existingFilters: [Filter(id: UUID(), phrase: "casino", action: .junk)],
        filters: [
            Filter(id: UUID(), phrase: "lottery", type: .sender, action: .junk),
            Filter(id: UUID(), phrase: "casino", action: .junk),
        ],
        allowance: RuleAllowance(entitlement: .free, ruleCount: 5),
        onAdd: { _ in },
        onCancel: {},
        onUpgrade: {})
}
