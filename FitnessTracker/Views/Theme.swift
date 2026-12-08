//
//  Theme.swift
//  Reusable color palette extracted from TDEEArch
//
//  Drop this file into any SwiftUI project to reuse the color scheme.
//  Usage: .tint(.brandAccent), Color.appBackground, .background(Color.cardDarkGrey), etc.
//
//  Dark palette only: black screens, grey cards, one sky-blue accent.
//  brandAccent is the fill behind white labels. brandAccentBright is for icons and text.
//

import SwiftUI

extension Color {
    // MARK: - Surfaces and text

    static let appBackground = Color.black // Screen background.

    // Primary labels and icons on appBackground, surface, and surfaceElevated.
    static let textPrimary = Color.white

    // Secondary labels. Stays at or above 4.5:1 on appBackground and on surface.
    static let textSecondary = Color(red: 0.65, green: 0.65, blue: 0.68)
    static let lightGrey = textSecondary // Alias of textSecondary.

    // Cards and grouped content sitting on appBackground.
    static let surface = Color(red: 0.13, green: 0.13, blue: 0.15)
    static let cardDarkGrey = surface // Alias of surface.

    // Raised cards and sheets, one step above surface.
    static let surfaceElevated = Color(red: 0.18, green: 0.18, blue: 0.21)

    // Borders and inactive chrome. Clears 3:1 on appBackground and on surface.
    static let border = Color(red: 0.43, green: 0.43, blue: 0.46)
    static let midGrey = border // Alias of border.

    // MARK: - Brand (single sky-blue)

    // Fill behind white text (tints, borderedProminent). White on this color meets 4.5:1. Not for icons on black.
    static let brandAccent = Color(red: 0.02, green: 0.48, blue: 0.74)
    static let brandPurple = brandAccent // Legacy alias of the fill. Not a second brand.

    // Icons and labels on appBackground and surface. Brighter sky blue; do not use as a white-text fill.
    static let brandAccentBright = Color(red: 0.25, green: 0.72, blue: 0.98)

    // MARK: - Macros

    static let macroProtein  = Color(red: 0.35, green: 0.65, blue: 1.00) // blue
    static let macroCarb     = Color(red: 0.95, green: 0.75, blue: 0.20) // gold
    static let macroFat      = Color(red: 0.95, green: 0.45, blue: 0.30) // orange-red

    // MARK: - Status / goals
    // Pair every status color with a text label. Hue is not the only signal.

    static let statusRed     = Color(red: 1.00, green: 0.25, blue: 0.25) // extreme deficit
    static let statusOrange  = Color(red: 0.95, green: 0.55, blue: 0.20) // intensive
    static let statusGold    = Color(red: 0.95, green: 0.75, blue: 0.20) // moderate
    static let statusTeal    = Color(red: 0.35, green: 0.80, blue: 0.65) // maingain
    static let statusGreen   = Color(red: 0.25, green: 0.75, blue: 0.45) // bulk
    static let accentGreen   = Color(red: 0.35, green: 0.80, blue: 0.45) // positive / fiber

    // Positive status on dark surfaces. Views must pair this color with a text label.
    static let statusSuccess = statusGreen
    // Caution status on dark surfaces. Views must pair this color with a text label.
    static let statusWarning = statusGold
    // Problem status on dark surfaces. Views must pair this color with a text label.
    static let statusError = statusRed
    // Informational status, separate from the sky-blue brand. Views must pair this color with a text label.
    static let statusInfo = Color(red: 0.52, green: 0.56, blue: 1.00)

    // MARK: - Micronutrient accents

    static let microCalcium   = Color(red: 0.55, green: 0.75, blue: 0.95)
    static let microIron      = Color(red: 0.90, green: 0.35, blue: 0.35)
    static let microMagnesium = Color(red: 0.65, green: 0.45, blue: 0.95)
    static let microZinc      = Color(red: 0.35, green: 0.65, blue: 0.65)
    static let microB12       = Color(red: 0.75, green: 0.35, blue: 0.85)
}
