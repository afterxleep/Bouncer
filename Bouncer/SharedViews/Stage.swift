//
//  Stage.swift
//  Bouncer
//
//  Shared surfaces and text colors for the app's screens.
//

import SwiftUI

// MARK: - Stage

/// The app's surfaces and text colours. Surfaces are the system's own grouped
/// backgrounds; the text greys are a little stronger than the system's, which
/// fall short of 4.5:1 on a light background.
enum Stage {

    /// A colour that resolves per appearance. Wrapping `UIColor` rather than
    /// branching on `@Environment(\.colorScheme)` means these work inside
    /// `Canvas`, `UIKit` and previews without any of them having to care.
    static func adaptive(light: Color, dark: Color) -> Color {
        Color(UIColor { traits in
            UIColor(traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    /// The canvas behind lists and forms.
    static let top = Color(.systemGroupedBackground)
    static let bottom = Color(.systemGroupedBackground)

    /// Rows and cards standing on the canvas.
    static let card = Color(.secondarySystemGroupedBackground)
    static let cardStroke = Color(.separator)
    static let well = Color(.tertiarySystemFill)

    static let label = Color(.label)
    static let secondary = adaptive(light: Color.black.opacity(0.62),
                                    dark: Color.white.opacity(0.64))
    static let tertiary = adaptive(light: Color.black.opacity(0.58),
                                   dark: Color.white.opacity(0.55))
    /// Chevrons, hairlines, disclosure marks — never text.
    static let quaternary = Color(.tertiaryLabel)

    /// Drop shadows stay soft on the light surface.
    static var isDarkFallbackShadow: Double { 0.12 }

    /// A category tint softened into a fill.
    static func fill(_ tint: Color, weight: Double = 1) -> Color {
        adaptive(light: tint.opacity(0.12 * weight), dark: tint.opacity(0.22 * weight))
    }
}

#Preview("FlowDeck verification") {
    Color.clear
        .frame(width: 320, height: 200)
}
