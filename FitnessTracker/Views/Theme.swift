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

    // MARK: - Progress media viewer
    // Opened photos and videos sit on a lifted mat. The well is darker so the media is the figure.

    /// Mat around an opened progress photo or video. One step above the sheet ground.
    static let mediaFrameFill = surfaceElevated
    /// Recessed well behind the media. Darker than the mat so the image reads as figure.
    static let mediaWell = Color.black
    /// Hairline around the mat. Clears 3:1 on appBackground.
    static let mediaFrameBorder = border
    /// Captured date under the media. 4.5:1 on the mat.
    static let mediaCaption = textSecondary
    /// Photo vs Video label on the mat.
    static let mediaKindLabel = textPrimary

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

    // MARK: - Body heatmap
    // Neutral mass, shade, and rim on the lift-detail figure. Pair heat with a muscle name.

    /// Unlit muscle and silhouette fill on the body diagram.
    static let bodyMuscleNeutral = Color(red: 0.30, green: 0.30, blue: 0.33)
    /// Top-left sheen so the figure reads as rounded, not a flat cutout.
    static let bodyMuscleHighlight = Color(red: 0.44, green: 0.44, blue: 0.48)
    /// Underside and right-edge shade for depth.
    static let bodyMuscleShade = Color(red: 0.13, green: 0.13, blue: 0.15)
    /// Outer stroke. Clears 3:1 against the card and the neutral fill.
    static let bodyOutline = Color(red: 0.55, green: 0.55, blue: 0.58)
    /// Ground contact shadow under each figure.
    static let bodyGroundShadow = Color.black.opacity(0.55)
    /// Lit primary muscle. Bright cyan against the grayscale anatomy. Pair with a label.
    /// Clears 3:1 against the charcoal body and 4.5:1 against black.
    static let bodyHeat = Color(red: 0.15, green: 0.86, blue: 1.00)
    /// Specular on the lit muscle.
    static let bodyHeatHighlight = Color(red: 0.55, green: 0.96, blue: 1.00)
    /// Shaded edge of the lit muscle so the heat still looks dimensional.
    static let bodyHeatShade = Color(red: 0.00, green: 0.52, blue: 0.72)
    /// Secondary muscle heat. Same cyan family as the primary, quieter so the primary still leads.
    static let bodyHeatSecondary = Color(red: 0.12, green: 0.62, blue: 0.78)
    /// Emphasized region. Darker than the surrounding lit muscle and darker than the gray body.
    /// Pair with a text label; the darker fill is not the only signal.
    static let bodyHeatEmphasis = Color(red: 0.00, green: 0.24, blue: 0.36)
    /// Black plate behind the anatomical figures so the grayscale body reads as a lit volume.
    static let bodyPlate = Color.black
}
