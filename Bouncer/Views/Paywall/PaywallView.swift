//
//  PaywallView.swift
//  Bouncer
//

import SwiftUI
import StoreKit

/// The offer to subscribe. The price, the purchase, restoring and the legal
/// links are the system's own subscription view; only the pitch above them is
/// ours.
struct PaywallView: View {
    let trigger: PaywallTrigger

    var body: some View {
        SubscriptionStoreView(productIDs: [PurchaseConfiguration.monthlyProductID]) {
            pitch
        }
        .subscriptionStoreButtonLabel(.action)
        .storeButton(.visible, for: .restorePurchases)
        .modifier(PolicyLinks())
        .tint(Brand.tint)
    }

    /// Says why the offer appeared, so it reads as an answer rather than an
    /// interruption.
    private var reason: LocalizedStringKey {
        let limit = PurchaseConfiguration.freeRuleLimit
        switch trigger {
        case .ruleLimit: return "PAYWALL_REASON_RULE_LIMIT \(limit)"
        case .importLimit: return "PAYWALL_REASON_IMPORT_LIMIT \(limit)"
        case .meter, .settings: return "PAYWALL_REASON_DEFAULT \(limit)"
        }
    }

    private var pitch: some View {
        VStack(spacing: Metrics.xl) {
            VStack(spacing: Metrics.m) {
                Image("AppLogo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 72, height: 72)
                    .clipShape(.rect(cornerRadius: 16, style: .continuous))
                    .accessibilityHidden(true)
                Text("PLAN_NAME_UNLIMITED")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(reason)
                    .font(.body)
                    .foregroundStyle(Stage.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: Metrics.l) {
                benefit("infinity", "PAYWALL_BENEFIT_RULES_TITLE", "PAYWALL_BENEFIT_RULES_BODY")
                benefit("square.and.arrow.down", "PAYWALL_BENEFIT_IMPORT_TITLE", "PAYWALL_BENEFIT_IMPORT_BODY")
                benefit("lock.shield", "PAYWALL_BENEFIT_PRIVATE_TITLE", "PAYWALL_BENEFIT_PRIVATE_BODY")
            }
        }
        .padding(.horizontal, Metrics.xl)
        .padding(.top, Metrics.xxl)
        .padding(.bottom, Metrics.l)
        .accessibilityIdentifier("paywall.pitch")
    }

    private func benefit(_ symbol: String,
                         _ title: LocalizedStringKey,
                         _ body: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: Metrics.l) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(Brand.tint)
                .frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(body)
                    .font(.subheadline)
                    .foregroundStyle(Stage.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Shows the terms and privacy links when both destinations are configured.
private struct PolicyLinks: ViewModifier {
    func body(content: Content) -> some View {
        if let terms = PurchaseConfiguration.termsOfUseURL,
           let privacy = PurchaseConfiguration.privacyPolicyURL {
            content
                .subscriptionStorePolicyDestination(url: terms, for: .termsOfService)
                .subscriptionStorePolicyDestination(url: privacy, for: .privacyPolicy)
                .storeButton(.visible, for: .policies)
        } else {
            content
        }
    }
}

// MARK: - Presentation

/// Presents the paywall when the store asks for it.
///
/// A sheet can only rise from the screen currently on top, so each screen that
/// can prompt the offer hosts it for its own triggers.
private struct PaywallPresenter: ViewModifier {
    let triggers: Set<PaywallTrigger>
    @EnvironmentObject private var store: AppStore

    private var presented: Binding<PaywallTrigger?> {
        Binding(
            get: { store.state.purchases.paywall.flatMap { triggers.contains($0) ? $0 : nil } },
            set: { trigger in
                if trigger == nil { store.dispatch(.purchases(action: .dismissPaywall)) }
            }
        )
    }

    func body(content: Content) -> some View {
        content.sheet(item: presented) { trigger in
            PaywallView(trigger: trigger)
        }
    }
}

extension View {
    func presentsPaywall(for triggers: PaywallTrigger...) -> some View {
        modifier(PaywallPresenter(triggers: Set(triggers)))
    }
}

#Preview {
    PaywallView(trigger: .ruleLimit)
}
