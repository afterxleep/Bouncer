//
//  ImportFilterListContainerView.swift
//  Bouncer
//

import SwiftUI

struct ImportFilterListContainerView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss

    var body: some View {
        ImportFilterListView(
            existingFilters: store.state.filters.filters,
            filters: store.state.filters.importedFilters,
            allowance: store.state.ruleAllowance,
            onAdd: { filters in
                // The plan can change while the review is open; stay here and
                // offer the subscription rather than closing on a no-op.
                guard store.state.ruleAllowance.canAdd(filters.count) else {
                    store.dispatch(.purchases(action: .showPaywall(.importLimit)))
                    return
                }
                addFilters(filters: filters)
                doneImporting()
            },
            onCancel: doneImporting,
            onUpgrade: {
                store.dispatch(.purchases(action: .showPaywall(.importLimit)))
            }
        )
        .presentsPaywall(for: .importLimit)
    }
}

struct ImportFilterListContainerView_Previews: PreviewProvider {
    static var previews: some View {
        ImportFilterListContainerView()
    }
}

extension ImportFilterListContainerView {
    
    /// Imported rules are new to this phone, so they count as written now
    /// unless the file says otherwise.
    func addFilters(filters: [Filter]) {
        let now = Date()
        let dated = filters.map { filter -> Filter in
            var filter = filter
            filter.createdAt = filter.createdAt ?? now
            return filter
        }
        store.dispatch(.filter(action: .addMany(filters: dated)))
    }
    
    func doneImporting() {
        store.dispatch(.filter(action: .import(filters: [])))        
        self.dismiss()
    }
}
