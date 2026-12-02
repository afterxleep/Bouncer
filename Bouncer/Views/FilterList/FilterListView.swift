//
//  FilterListView.swift
//  Bouncer
//

import SwiftUI
import UniformTypeIdentifiers

/// The three lanes through the door. Kept separate from `FilterDestination` so
/// the selector stays a UI concern.
enum RuleScope: String, CaseIterable, Identifiable {
    case junk, allow, categories

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .allow: return "SCOPE_SAFE"
        case .junk: return "SCOPE_JUNK"
        case .categories: return "SCOPE_CATEGORIES"
        }
    }

    var symbol: String {
        switch self {
        case .allow: return "checkmark.shield.fill"
        case .junk: return "hand.raised.fill"
        case .categories: return "square.grid.2x2.fill"
        }
    }

    var tint: Color {
        switch self {
        case .allow: return Brand.safe
        case .junk: return Brand.junk
        // The brand tint rather than a category hue: this lane holds every
        // colour, so borrowing one made the same amber mean "this lane" and
        // "Offers" on a single screen.
        case .categories: return Brand.tint
        }
    }

    /// The destination a rule added from this lane should default to.
    var defaultDestination: FilterDestination {
        switch self {
        case .allow: return .allow
        case .junk: return .junk
        case .categories: return .promotionOther
        }
    }

    var emptyTitle: LocalizedStringKey {
        switch self {
        case .allow: return "EMPTY_LIST_ALLOW_TITLE"
        case .junk: return "EMPTY_LIST_JUNK_TITLE"
        case .categories: return "EMPTY_LIST_OTHER_TITLE"
        }
    }

    /// The empty-state button says what it will make, so it doesn't read as a
    /// duplicate of the toolbar's "+".
    var addRuleTitle: LocalizedStringKey {
        switch self {
        case .allow: return "ADD_RULE_SAFE"
        case .junk: return "ADD_RULE_JUNK"
        case .categories: return "ADD_RULE_CATEGORY"
        }
    }

    var emptyMessage: LocalizedStringKey {
        switch self {
        case .allow: return "EMPTY_LIST_ALLOW_MESSAGE"
        case .junk: return "EMPTY_LIST_JUNK_MESSAGE"
        case .categories: return "EMPTY_LIST_OTHER_MESSAGE"
        }
    }

    func contains(_ filter: Filter) -> Bool {
        switch self {
        case .allow: return filter.action == .allow
        case .junk: return filter.action == .junk
        case .categories: return filter.action != .allow && filter.action != .junk
        }
    }

    /// Which lane a save lands in, so the list can jump there right after —
    /// a rule you just wrote shouldn't disappear into a tab you're not on.
    init(destination: FilterDestination) {
        switch destination {
        case .allow: self = .allow
        case .junk, .none: self = .junk
        default: self = .categories
        }
    }
}

extension Filter {
    /// Surrounding spaces are ignored: a trailing space from the keyboard
    /// shouldn't turn "mom " into "No results".
    func matchesSearch(_ query: String) -> Bool {
        let trimmed = query.trimmed
        return trimmed.isEmpty || phrase.localizedCaseInsensitiveContains(trimmed)
    }
}

struct FilterListView: View {
    var filters: [Filter]
    let onDelete: (UUID) -> Void
    let onImport: ([Filter]) -> Void
    let importFiltersFromURL: (URL) -> Void
    let showError: (FilterError) -> Void
    /// How many more rules this customer may add.
    var allowance: RuleAllowance
    /// Rules the filter skips because the plan doesn't cover them.
    var pausedRuleIDs: Set<UUID> = []
    let onUpgrade: (PaywallTrigger) -> Void
    @Binding var shouldShowImportList: Bool

    @State private var showingHelp = false
    @State private var showingFilterDetail = false
    @State private var showingFileImporter = false
    @State private var searchText = ""
    @State private var scope: RuleScope = .junk
    @State private var deleteCount = 0
    @State private var editingFilter: Filter?
    /// What each rule has caught, read from the shared container the filter
    /// extension writes to. Refreshed whenever the app comes forward, since the
    /// extension runs while we're in the background.
    @State private var activity = RuleActivityLog()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.analytics) private var analytics

    private var scopedFilters: [Filter] {
        filters.filter { scope.contains($0) }
    }

    /// What the list actually shows, busiest first. Sorting by matches puts the
    /// rules doing the work at the top and lets the dead ones sink, which is the
    /// order you want the moment a list grows past a screenful. Ties fall back
    /// to alphabetical so the order is stable.
    private var visibleFilters: [Filter] {
        let matching = searchText.trimmed.isEmpty
            ? scopedFilters
            : scopedFilters.filter { $0.matchesSearch(searchText) }
        let today = RuleActivityStore.dayIndex()
        return matching.sorted { first, second in
            let a = activity.rules[first.id.uuidString]?.recentTotal(endingOn: today) ?? 0
            let b = activity.rules[second.id.uuidString]?.recentTotal(endingOn: today) ?? 0
            if a != b { return a > b }
            return first.phrase.localizedCaseInsensitiveCompare(second.phrase) == .orderedAscending
        }
    }

    /// Rules, not messages: the lane summary owns the message count.
    private var subtitle: LocalizedStringKey {
        filters.isEmpty ? "HEADER_NO_RULES" : "HEADER_RULE_SUMMARY \(filters.count)"
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("LIST_VIEW_TITLE")
                .navigationSubtitle(Text(subtitle))
                .navigationDestination(item: $editingFilter) { filter in
                    FilterDetailContainerView(interactionType: .update, filter: filter) { destination in
                        scope = RuleScope(destination: destination)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { libraryMenu }
                    DefaultToolbarItem(kind: .search, placement: .bottomBar)
                    ToolbarSpacer(.flexible, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) { addButton }
                }
        }
        .searchable(text: $searchText, prompt: Text("SEARCH_RULES"))
        // Rule phrases are lower-case far more often than not; the keyboard
        // shifting on every query was fighting the user.
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .task { refreshActivity() }
        .onChange(of: searchText) { old, new in
            if old.isEmpty, !new.isEmpty { analytics.track(.ruleSearchStarted(lane: scope)) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshActivity() }
        }
        .sensoryFeedback(.selection, trigger: scope)
        .sensoryFeedback(.impact(weight: .light), trigger: deleteCount)
        .fileImporter(isPresented: $showingFileImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                importFiltersFromURL(url)
            case .failure(let error):
                showError(.diskError(message: error.localizedDescription))
            }
        }
        .sheet(isPresented: $shouldShowImportList) {
            ImportFilterListContainerView()
        }
        .sheet(isPresented: $showingHelp) {
            SettingsView()
        }
        .sheet(isPresented: $showingFilterDetail) {
            FilterDetailContainerView(selectedDestination: scope.defaultDestination) { destination in
                scope = RuleScope(destination: destination)
            }
        }
    }
}

// MARK: - Content

private extension FilterListView {

    func count(_ scope: RuleScope) -> Int {
        filters.filter { scope.contains($0) }.count
    }

    /// The lane's own last 30 days, summed across its rules — the answer to
    /// "is this thing actually doing anything?".
    var laneHistory: [Int] {
        let today = RuleActivityStore.dayIndex()
        // Always a full window, even with no data at all — an empty array left
        // the chart as a blank gap instead of a flat baseline.
        var totals = [Int](repeating: 0, count: RuleActivity.historyLength)
        for filter in scopedFilters {
            guard let history = activity.rules[filter.id.uuidString]?.history(endingOn: today) else { continue }
            for (day, value) in history.enumerated() where day < totals.count {
                totals[day] += value
            }
        }
        return totals
    }

    /// The busiest three-day bucket belonging to any single rule in this lane.
    /// Every row chart is drawn to this scale, so bar height is comparable
    /// between rows. It must come from individual rules, not from the lane
    /// total — scaling to the sum flattened every row to a fifth of its height.
    var lanePeak: Int {
        let today = RuleActivityStore.dayIndex()
        let peaks = scopedFilters.map { filter -> Int in
            guard let history = activity.rules[filter.id.uuidString]?.history(endingOn: today) else { return 0 }
            let buckets = stride(from: 0, to: history.count, by: 3).map { start in
                history[start..<min(start + 3, history.count)].reduce(0, +)
            }
            return buckets.max() ?? 0
        }
        return max(peaks.max() ?? 1, 1)
    }

    /// Rules that haven't matched anything in the window.
    var idleRules: [Filter] {
        let today = RuleActivityStore.dayIndex()
        // A paused rule can't match, so it isn't one worth flagging.
        return scopedFilters.filter {
            !pausedRuleIDs.contains($0.id)
                && (activity.rules[$0.id.uuidString]?.recentTotal(endingOn: today) ?? 0) == 0
        }
    }

    func refreshActivity() {
        activity = RuleActivityStore.shared.load()
        // Never prune against an empty list. The filter reducer leaves
        // `filters` empty when the store fails to load, and pruning on the
        // strength of a failed read would delete every rule's history.
        guard !filters.isEmpty else { return }
        RuleActivityStore.shared.prune(keeping: Set(filters.map(\.id)))
    }

    var content: some View {
        // Everything derived from `filters` × `activity` is worked out once
        // here and handed down. Read as computed properties they were
        // re-evaluated several times per body, and `lanePeak` in particular ran
        // once per row — walking the whole lane each time.
        let rows = visibleFilters
        let peak = lanePeak
        let history = laneHistory
        let idle = idleRules

        return List {
            Section {
                lanePicker
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            if rows.isEmpty {
                Section {
                    emptyState
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            } else {
                // Above the rules, not below them: at the foot of a long list
                // the lane's summary is unreachable exactly when it matters
                // most. It only appears once there is something to report.
                if searchText.isEmpty, history.contains(where: { $0 > 0 }) {
                    Section {
                        LaneSummary(scope: scope, history: history, idleRules: idle)
                    }
                }

                Section {
                    ForEach(rows) { filter in
                        ruleRow(filter, peak: peak)
                    }
                } header: {
                    Text("RULE_SECTION_HEADER \(rows.count)")
                }
            }

            if let limit = allowance.limit, searchText.isEmpty {
                Section {
                    FreePlanMeter(used: allowance.ruleCount, limit: limit) {
                        onUpgrade(.meter)
                    }
                } footer: {
                    if pausedRuleIDs.isEmpty {
                        Text("PLAN_METER_FOOTER \(limit)")
                    } else {
                        Text("PLAN_PAUSED_FOOTER \(limit)")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .animation(.smooth(duration: 0.3), value: rows)
        .animation(.snappy(duration: 0.3), value: scope)
    }

    /// Reports only a lane the user picked, not one the list moved to by
    /// itself after a rule was saved into it.
    var lanePicker: some View {
        Picker("SCOPE_PICKER_LABEL", selection: Binding(
            get: { scope },
            set: { lane in
                if lane != scope {
                    analytics.track(.ruleLaneChanged(lane: lane, laneRuleCount: count(lane)))
                }
                scope = lane
            })
        ) {
            ForEach(RuleScope.allCases) { lane in
                Text(lane.title).tag(lane)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("rules.lane")
    }

    /// A button driving `navigationDestination` rather than a `NavigationLink`,
    /// so opening a rule can be reported before the editor appears.
    func ruleRow(_ filter: Filter, peak: Int) -> some View {
        Button {
            analytics.track(.ruleOpened(filter))
            editingFilter = filter
        } label: {
            RuleRow(filter: filter,
                    showsCategory: scope == .categories,
                    activity: activity[filter.id],
                    peak: peak,
                    isPaused: pausedRuleIDs.contains(filter.id))
        }
        // Destructive stays red whatever lane it is in: a green "Delete" in the
        // Safe lane would be actively misleading.
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button("DELETE", systemImage: "trash", role: .destructive) {
                delete(filter, method: .swipe)
            }
        }
        .contextMenu {
            Button("DELETE", systemImage: "trash", role: .destructive) {
                delete(filter, method: .contextMenu)
            }
        }
    }

    @ViewBuilder var emptyState: some View {
        if !searchText.trimmed.isEmpty {
            ContentUnavailableView.search(text: searchText.trimmed)
        } else {
            ContentUnavailableView {
                Label(scope.emptyTitle, systemImage: scope.symbol)
            } description: {
                Text(scope.emptyMessage)
            } actions: {
                // Says what it will make, so it doesn't read as a duplicate of
                // the toolbar's "+".
                Button(scope.addRuleTitle) {
                    analytics.track(.addRuleTapped(source: .emptyState, lane: scope))
                    startNewRule()
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .accessibilityIdentifier("rules.empty.add")
            }
        }
    }
}

// MARK: - Toolbar

private extension FilterListView {

    var addButton: some View {
        Button("ADD_RULE", systemImage: "plus") {
            analytics.track(.addRuleTapped(source: .toolbar, lane: scope))
            startNewRule()
        }
        .accessibilityIdentifier("rules.add")
    }

    var libraryMenu: some View {
        Menu {
            Button("IMPORT_BLOCK_LIST", systemImage: "square.and.arrow.down") {
                analytics.track(.importStarted)
                showingFileImporter = true
            }
            if let fileURL = FilterStoreFile.sharedFileURL {
                ShareLink(item: fileURL) {
                    Label("EXPORT_BLOCK_LIST", systemImage: "square.and.arrow.up")
                }
            }
            Divider()
            Button("SETTINGS", systemImage: "gearshape") {
                analytics.track(.helpOpened(source: .libraryMenu))
                showingHelp = true
            }
        } label: {
            Label("MORE_ACTIONS", systemImage: "ellipsis")
        }
        .accessibilityIdentifier("rules.more")
    }

    /// Offers the subscription instead of an editor whose rule couldn't be
    /// saved.
    func startNewRule() {
        if allowance.canAdd() {
            showingFilterDetail = true
        } else {
            onUpgrade(.ruleLimit)
        }
    }

    func delete(_ filter: Filter, method: RuleDeleteMethod) {
        analytics.track(.ruleDeleteTapped(method))
        deleteCount += 1
        withAnimation(.smooth(duration: 0.3)) {
            onDelete(filter.id)
        }
    }
}

#Preview {
    FilterListView(filters: [
        Filter(id: UUID(), phrase: "free bitcoin", type: .sender, action: .junk),
        Filter(id: UUID(), phrase: "you have won", action: .junk),
    ],
                   onDelete: { _ in },
                   onImport: { _ in },
                   importFiltersFromURL: { _ in },
                   showError: { _ in },
                   allowance: RuleAllowance(entitlement: .free, ruleCount: 2),
                   onUpgrade: { _ in },
                   shouldShowImportList: .constant(false))
}
