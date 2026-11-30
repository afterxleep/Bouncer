//
//  PurchaseConfiguration.swift
//  Bouncer
//

import Foundation

/// The commercial terms of the app, in one place.
enum PurchaseConfiguration {

    /// How many rules the free plan holds.
    static let freeRuleLimit = 5

    /// Must match the auto-renewable subscription in App Store Connect and in
    /// `Bouncer.storekit`.
    static let monthlyProductID = "com.banshai.bouncer.unlimited.monthly"

    /// The first build distributed for free. iOS reports the *build number* a
    /// customer originally downloaded, so anything below this was paid for.
    /// No paid build may ever reach this number.
    static let firstFreeBuild = "1500"

    static let termsOfUseURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
    static let privacyPolicyURL = URL(string: "https://github.com/afterxleep/Bouncer/blob/main/Documentation/PrivacyPolicy.md")
}
