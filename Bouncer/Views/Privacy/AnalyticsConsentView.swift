//
//  AnalyticsConsentView.swift
//  Bouncer
//

import SwiftUI

/// Asked once, before anything is measured: new installs see it over the
/// welcome page, and people who had the app before analytics existed see it on
/// their next launch. Both answers are equally easy to give and equally final
/// until changed in Help.
struct AnalyticsConsentView: View {
    let onChoice: (AnalyticsConsent) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: Metrics.xl) {
                    hero
                    VStack(alignment: .leading, spacing: Metrics.xl) {
                        point(symbol: "hand.raised.slash.fill", tint: Brand.safe,
                              title: "PRIVACY_NO_TRACKING_TITLE", body: "PRIVACY_NO_TRACKING_BODY")
                        point(symbol: "iphone.gen3", tint: Brand.tint,
                              title: "PRIVACY_ON_DEVICE_TITLE", body: "PRIVACY_ON_DEVICE_BODY")
                        point(symbol: "chart.bar.fill", tint: Brand.tint,
                              title: "PRIVACY_USAGE_TITLE", body: "PRIVACY_USAGE_BODY")
                    }
                    .padding(.horizontal, Metrics.s)
                }
                .padding(.horizontal, Metrics.xl)
                .padding(.top, Metrics.xl)
                .padding(.bottom, Metrics.l)
            }
            .scrollBounceBehavior(.basedOnSize)
            buttons
        }
        .background(Color(.systemBackground))
        .tint(Brand.tint)
    }

    private var hero: some View {
        VStack(spacing: Metrics.m) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 56))
                .foregroundStyle(Brand.tint)
                .accessibilityHidden(true)
            Text("PRIVACY_TITLE")
                .font(.largeTitle.bold())
                .foregroundStyle(Stage.label)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("PRIVACY_SUBTITLE")
                .font(.body)
                .foregroundStyle(Stage.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func point(symbol: String, tint: Color,
                       title: LocalizedStringKey, body: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: Metrics.l) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(tint)
                .frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Stage.label)
                Text(body)
                    .font(.subheadline)
                    .foregroundStyle(Stage.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var buttons: some View {
        VStack(spacing: Metrics.m) {
            Button { onChoice(.granted) } label: {
                Text("PRIVACY_ACCEPT")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .modifier(CallToAction())
            .accessibilityIdentifier("privacy.accept")

            // Equal weight to the answer above: declining must be as easy as
            // agreeing.
            Button { onChoice(.denied) } label: {
                Text("PRIVACY_DECLINE")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .modifier(CallToAction())
            .accessibilityIdentifier("privacy.decline")

            Text("PRIVACY_CHANGE_ANYTIME")
                .font(.footnote)
                .foregroundStyle(Stage.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, Metrics.xl)
        .padding(.top, Metrics.m)
        .padding(.bottom, Metrics.l)
    }
}

#Preview {
    AnalyticsConsentView { _ in }
}
