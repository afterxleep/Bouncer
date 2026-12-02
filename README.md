# Bouncer: SMS Filter for iOS

Welcome to **Bouncer**, a privacy-focused SMS filtering app for iOS devices. Utilizing the ILMessageFilterExtension, Bouncer organizes unwanted and specific messages into the "Junk", "Promotion", and "Transaction" sections of the Messages app.

## Prioritizing Privacy and Security

Unlike other SMS filtering apps, Bouncer does not upload or send your SMS messages to a remote server — every filter decision happens on your phone. When you create, change, or delete a rule, the rule itself (the phrase, where to look, what it does) is sent to a server the developer controls, along with your general region and the time. A sender rule's phrase can be a phone number, so treat it like any other personal detail you choose to type into the app.

## Customize Your Messaging Experience

Bouncer checks messages against a user-defined blacklist, providing a personalized and clutter-free messaging experience.

## Features
* Filter SMS messages using a simple list of words
* Categorize filtered messages in iOS 16+ sections (Junk, Transaction, Promotion) and subcategories
* Free for up to 5 filter rules; unlimited rules with the Bouncer Unlimited subscription
* Localized in English, Spanish, and more
* Support for both word lists and regular (PCRE) expressions
* Import and export filter rules

## Latest Release

### Stable Version
Version 2.x is [available in the App Store](https://apps.apple.com/us/app/bouncer-private-sms-blocker/id1457476313).

### Try the Beta
Feeling adventurous? Join the [beta test group in TestFlight](https://testflight.apple.com/join/Lls6XUfx).

### Looking for an Older Version?
The older 1.x version (UIKit-based) is no longer available in the App Store, but you can obtain the source code and build it from [the 1.20 release](https://github.com/afterxleep/Bouncer/releases/tag/v1.2.0).

## Plans
Bouncer is free to download and holds 5 rules. **Bouncer Unlimited**, a monthly or yearly subscription, removes the limit.

* Anyone who bought Bouncer while it was a paid app has unlimited rules forever. The app recognises the original App Store purchase by itself; there is nothing to restore.
* Unlimited rules follow the Apple Account, so a paid purchase is recognised on a new iPhone too, even one set up from scratch; Restore Purchases asks the App Store again.
* When a subscription ends, nothing is deleted. The 5 oldest rules keep filtering; the rest are shown as paused and filter again the moment the subscription is renewed. Rules created before this version count as the oldest.
* The message filter can't ask the App Store itself, so it acts on what the app last saw. Once the app has seen a cancellation, the filter pauses the extra rules on the day the paid period ends, even if the app isn't opened again. A cancellation or billing failure the app hasn't seen yet takes effect the next time Bouncer is opened, and until then every rule keeps working. The reverse also applies: someone who cancels, opens Bouncer, then subscribes again elsewhere sees rules paused on the old end date until they next open Bouncer.
* Nobody is limited until the App Store has answered once, so a paid customer whose first launch after updating is offline never sees rules paused.

The filter extension reads which rules to apply from `RuleQuota` in the shared app group (`Bouncer/Models/Purchases/RuleQuota.swift`); the app rewrites it whenever the App Store reports a change. The limit, product identifier and the build number that separates paid downloads from free ones live in `Bouncer/Models/Purchases/PurchaseConfiguration.swift`. `Bouncer/Config/Bouncer.storekit` mirrors the App Store Connect product for local testing.

## Tech Stack/Specs
Bouncer is written entirely in Swift and features:

* SwiftUI lifecycle (no storyboards or AppDelegate)
* Redux-like architecture
* Combine framework
* SwiftUI 2.x features and improvements
* Zero UIKit dependency

For more information on the architectural approach, check out the [Redux-like architecture with SwiftUI series](https://danielbernal.co/redux-like-architecture-with-swiftui-basics/).

## Building
To build Bouncer, simply open Bouncer.xcodeproj in Xcode and click Build. 

## Analytics
The production version of Bouncer stores basic analytics for filter creation/update/deletion, using a SupaDB backend.

## Contribute
Feel free to report any issues, fork the repo, and open pull requests with fixes, features, or updates.

## License
Bouncer is distributed under the [MIT license](https://github.com/afterxleep/Bouncer/blob/master/LICENSE).
