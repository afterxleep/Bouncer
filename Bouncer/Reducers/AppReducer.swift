//
//  AppReducer.swift
//  Bouncer
//

import Foundation

typealias Reducer<State, Action> = (inout State, Action) -> Void

func appReducer(state: inout AppState, action: AppAction) -> Void {
    switch(action) {

    case .filter(let filterAction):
        // `ruleLimitMiddleware` stops the same action from being saved.
        if let trigger = state.paywallTrigger(blocking: action) {
            state.purchases.paywall = trigger
            return
        }
        filterReducer(state: &state.filters, action: filterAction)

    case .settings(let action):
        settingsReducer(state: &state.settings, action: action)

    case .purchases(let action):
        purchaseReducer(state: &state.purchases, action: action)
        
    case .none:
      return
    }
}
