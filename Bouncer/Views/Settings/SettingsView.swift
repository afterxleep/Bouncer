//
//  SettingsView.swift
//  Bouncer
//
//  Everything that isn't a rule: finishing the setup iOS requires, the privacy
//  choice, and how to reach a person.
//

import SwiftUI
import MessageUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.analytics) private var analytics
    @EnvironmentObject private var store: AppStore

    @State private var isShowingWalkthrough = false
    @State private var isShowingContact = false
    @State private var isShowingMailAlert = false
    @State private var isManagingSubscription = false

    private var canSendMail: Bool { MFMailComposeViewController.canSendMail() }

    var body: some View {
        NavigationStack {
            Form {
                planSection
                setupSection
                privacySection
                supportSection
            }
            .navigationTitle("SETTINGS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("DONE", role: .close) { dismiss() }
                        .accessibilityIdentifier("help.done")
                }
            }
        }
        .sheet(isPresented: $isShowingWalkthrough) {
            OnboardingContainerView(mode: .help)
        }
        .sheet(isPresented: $isShowingContact) {
            ContactView(result: $isShowingContact)
        }
        .alert("ASK_ANYTHING", isPresented: $isShowingMailAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("NO_EMAIL_CONFIGURED")
        }
        .alert("PLAN_RESTORE", isPresented: restoreResultIsShown, presenting: restoreMessage) { _ in
            Button("OK", role: .cancel) { }
        } message: { message in
            Text(message)
        }
        .manageSubscriptionsSheet(isPresented: $isManagingSubscription)
        .presentsPaywall(for: .settings)
    }
}

// MARK: - Plan

private extension SettingsView {

    var purchases: PurchaseState { store.state.purchases }

    var planSection: some View {
        Section {
            LabeledContent("PLAN_CURRENT") {
                Text(purchases.entitlement.hasUnlimitedRules ? "PLAN_NAME_UNLIMITED" : "PLAN_NAME_FREE")
            }
            .accessibilityIdentifier("plan.current")

            switch purchases.entitlement {
            case .free:
                Button("PLAN_UPGRADE") {
                    store.dispatch(.purchases(action: .showPaywall(.settings)))
                }
                .accessibilityIdentifier("plan.upgrade")
                restoreButton
            case .subscriber:
                Button("PLAN_MANAGE") { isManagingSubscription = true }
                    .accessibilityIdentifier("plan.manage")
            case .lifetime:
                EmptyView()
            }
        } header: {
            Text("PLAN_SECTION")
        } footer: {
            switch purchases.entitlement {
            case .free:
                Text("PLAN_FREE_FOOTER \(PurchaseConfiguration.freeRuleLimit)")
            case .subscriber:
                Text("PLAN_SUBSCRIBER_FOOTER")
            case .lifetime:
                Text("PLAN_LIFETIME_FOOTER")
            }
        }
    }

    var restoreButton: some View {
        Button {
            store.dispatch(.purchases(action: .restore))
        } label: {
            HStack {
                Text("PLAN_RESTORE")
                Spacer()
                if purchases.restore == .inProgress {
                    ProgressView()
                }
            }
        }
        .disabled(purchases.restore == .inProgress)
        .accessibilityIdentifier("plan.restore")
    }

    /// Present while a restore has an outcome to report.
    var restoreMessage: LocalizedStringKey? {
        switch purchases.restore {
        case .restored: return "RESTORE_RESTORED"
        case .nothingToRestore: return "RESTORE_NOTHING"
        case .failed: return "RESTORE_FAILED"
        case .idle, .inProgress: return nil
        }
    }

    var restoreResultIsShown: Binding<Bool> {
        Binding(
            get: { restoreMessage != nil },
            set: { isShown in
                if !isShown { store.dispatch(.purchases(action: .clearRestoreStatus)) }
            }
        )
    }
}

// MARK: - Sections

private extension SettingsView {

    /// iOS will not let an app turn its own message filter on, so the only
    /// honest thing to do is show exactly where the switch lives.
    var setupSection: some View {
        Section {
            ForEach(Array(SetupStep.allCases.enumerated()), id: \.element) { index, step in
                Label {
                    Text(step.title)
                } icon: {
                    Image(systemName: "\(index + 1).circle.fill")
                        .foregroundStyle(Brand.tint)
                }
            }

            Button {
                analytics.track(.helpActionTapped(.openSettings))
                SystemSettings.open()
            } label: {
                Label("HELP_OPEN_SETTINGS", systemImage: "arrow.up.forward.app")
            }
            .accessibilityIdentifier("help.openSettings")

            Button {
                analytics.track(.helpActionTapped(.walkthrough))
                isShowingWalkthrough = true
            } label: {
                Label("HELP_SHOW_WALKTHROUGH", systemImage: "list.number")
            }
            .accessibilityIdentifier("help.walkthrough")
        } header: {
            Text("HELP_SETUP_SECTION")
        } footer: {
            VStack(alignment: .leading, spacing: Metrics.s) {
                Text("HELP_INTRO")
                Text("HELP_SETUP_FOOTER")
            }
        }
    }

    var analyticsConsent: Binding<Bool> {
        Binding(
            get: { store.state.settings.analyticsConsent.isGranted },
            set: { isOn in
                let choice: AnalyticsConsent = isOn ? .granted : .denied
                store.dispatch(.settings(action: .setAnalyticsConsent(choice)))
                // Dropped by the consent gate when the answer is "no".
                analytics.track(.privacyChoiceMade(choice, source: .help))
            }
        )
    }

    var privacySection: some View {
        Section {
            Toggle("HELP_ANALYTICS_TOGGLE", isOn: analyticsConsent)
                .accessibilityIdentifier("help.analytics")
        } header: {
            Text("HELP_PRIVACY_SECTION")
        } footer: {
            VStack(alignment: .leading, spacing: Metrics.s) {
                Text("HELP_ANALYTICS_FOOTER")
                Text("HELP_PRIVACY")
            }
        }
    }

    var supportSection: some View {
        Section {
            Button {
                analytics.track(.helpActionTapped(.emailSupport))
                analytics.track(.supportRequested(source: .help, mailAvailable: canSendMail))
                // Without a mail account the compose sheet appears and does
                // nothing, so offer the address instead.
                if canSendMail {
                    isShowingContact = true
                } else {
                    isShowingMailAlert = true
                }
            } label: {
                Label("HELP_EMAIL_SUPPORT", systemImage: "envelope")
            }
            .accessibilityIdentifier("help.email")
        } header: {
            Text("HELP_SUPPORT_SECTION")
        } footer: {
            VStack(alignment: .leading, spacing: Metrics.s) {
                Text("HELP_SUPPORT_FOOTER")
                // What support needs quoted back to them.
                Text("HELP_VERSION \(Bundle.main.displayVersion)")
                    .textSelection(.enabled)
            }
        }
    }
}

// MARK: - Steps

/// The setup iOS requires, in the order Settings presents it. Kept in one place
/// so the list here and the walkthrough can never describe different steps.
private enum SetupStep: CaseIterable {
    case openSettings, apps, messages, filter, enable

    var title: LocalizedStringKey {
        switch self {
        case .openSettings: return "ONBOARDING_STEP_1_TITLE"
        case .apps: return "ONBOARDING_STEP_2_TITLE"
        case .messages: return "ONBOARDING_STEP_3_TITLE"
        case .filter: return "ONBOARDING_STEP_4_TITLE"
        case .enable: return "ONBOARDING_STEP_5_TITLE"
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(AppStore(initialState: AppState(settings: SettingsState(), filters: FilterState()),
                                    reducer: appReducer))
}
