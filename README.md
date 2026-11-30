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
Bouncer is free to download and holds 5 rules. **Bouncer Unlimited**, a monthly subscription, removes the limit.

* Anyone who bought Bouncer while it was a paid app has unlimited rules forever. The app recognises the original App Store purchase by itself; there is nothing to restore.
* Going over the limit never deletes or disables anything. If a subscription ends, every existing rule keeps filtering and can still be edited or deleted; only adding and importing new rules waits until you resubscribe or drop below 5.

The limit, product identifier and the build number that separates paid downloads from free ones live in `Bouncer/Models/Purchases/PurchaseConfiguration.swift`. `Bouncer/Config/Bouncer.storekit` mirrors the App Store Connect product for local testing.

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
