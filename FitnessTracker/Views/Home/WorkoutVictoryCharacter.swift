import SwiftUI
import UIKit

/// Original Azar Arc gym mascot — anime-inspired, not based on any existing IP.
/// Drawn in SwiftUI so limbs can animate without external assets.
struct WorkoutVictoryCharacter: View {
    var poseProgress: CGFloat
    var auraPulse: CGFloat
    var prefersReducedMotion: Bool

    var body: some View {
        ZStack {
            aura
            character
        }
        .frame(width: 220, height: 260)
        .accessibilityHidden(true)
    }

    private var aura: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.brandAccent.opacity(0.35 * Double(auraPulse)),
                            Color.brandAccent.opacity(0.08 * Double(auraPulse)),
                            .clear
                        ],
                        center: .center,
                        startRadius: 20,
                        endRadius: 120
                    )
                )
                .scaleEffect(0.85 + 0.25 * auraPulse)
                .blur(radius: prefersReducedMotion ? 0 : 8)

            ForEach(0..<3, id: \.self) { ring in
                Circle()
                    .stroke(
                        Color.brandAccent.opacity(0.35 - Double(ring) * 0.1),
                        lineWidth: 2
                    )
                    .scaleEffect(0.55 + CGFloat(ring) * 0.18 + auraPulse * 0.35)
                    .opacity(Double(max(0, 1 - auraPulse)))
            }
        }
        .offset(y: 20)
    }

    private var character: some View {
        ZStack {
            // Shadow pool
            Ellipse()
                .fill(Color.black.opacity(0.35))
                .frame(width: 90, height: 16)
                .offset(y: 118)
                .scaleEffect(x: 0.7 + 0.3 * poseProgress, y: 1)

            // Legs
            Capsule()
                .fill(Color(red: 0.12, green: 0.14, blue: 0.22))
                .frame(width: 22, height: 54)
                .rotationEffect(.degrees(-8 + Double(poseProgress) * 4), anchor: .top)
                .offset(x: -16, y: 78)
            Capsule()
                .fill(Color(red: 0.12, green: 0.14, blue: 0.22))
                .frame(width: 22, height: 54)
                .rotationEffect(.degrees(10 - Double(poseProgress) * 4), anchor: .top)
                .offset(x: 18, y: 78)

            // Shoes
            Capsule()
                .fill(Color.brandAccent)
                .frame(width: 30, height: 12)
                .offset(x: -18, y: 108)
            Capsule()
                .fill(Color.brandAccent)
                .frame(width: 30, height: 12)
                .offset(x: 20, y: 108)

            // Torso / tank
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.18, green: 0.22, blue: 0.32),
                            Color(red: 0.10, green: 0.12, blue: 0.18)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 78, height: 92)
                .overlay(alignment: .top) {
                    Text("ARC")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.5)
                        .foregroundStyle(Color.brandAccent.opacity(0.9))
                        .padding(.top, 28)
                }
                .offset(y: 22)

            // Raised victory arm (right)
            Capsule()
                .fill(Color(red: 0.93, green: 0.78, blue: 0.68))
                .frame(width: 18, height: 70)
                .overlay(alignment: .top) {
                    // Fist
                    Circle()
                        .fill(Color(red: 0.93, green: 0.78, blue: 0.68))
                        .frame(width: 26, height: 26)
                        .overlay {
                            Circle()
                                .stroke(Color.brandAccent.opacity(0.5), lineWidth: 2)
                        }
                        .offset(y: -10)
                }
                .rotationEffect(.degrees(-35 - Double(poseProgress) * 25), anchor: .bottom)
                .offset(x: 48, y: -10 - 18 * poseProgress)

            // Supporting arm (left, flexed)
            Capsule()
                .fill(Color(red: 0.93, green: 0.78, blue: 0.68))
                .frame(width: 18, height: 56)
                .overlay(alignment: .top) {
                    Circle()
                        .fill(Color(red: 0.93, green: 0.78, blue: 0.68))
                        .frame(width: 24, height: 24)
                        .offset(y: -8)
                }
                .rotationEffect(.degrees(45 - Double(poseProgress) * 10), anchor: .bottom)
                .offset(x: -46, y: 8)

            // Head
            ZStack {
                // Spiky hair back
                HairSilhouette()
                    .fill(Color(red: 0.12, green: 0.55, blue: 0.92))
                    .frame(width: 92, height: 70)
                    .offset(y: -18)

                // Face
                Ellipse()
                    .fill(Color(red: 0.96, green: 0.82, blue: 0.72))
                    .frame(width: 64, height: 72)

                // Eyes
                HStack(spacing: 16) {
                    Capsule()
                        .fill(Color.black)
                        .frame(width: 8, height: 18 + 4 * poseProgress)
                    Capsule()
                        .fill(Color.black)
                        .frame(width: 8, height: 18 + 4 * poseProgress)
                }
                .offset(y: -4)

                // Determined brows
                HStack(spacing: 14) {
                    Capsule()
                        .fill(Color(red: 0.08, green: 0.42, blue: 0.75))
                        .frame(width: 16, height: 3)
                        .rotationEffect(.degrees(-18))
                    Capsule()
                        .fill(Color(red: 0.08, green: 0.42, blue: 0.75))
                        .frame(width: 16, height: 3)
                        .rotationEffect(.degrees(18))
                }
                .offset(y: -18)

                // Grin
                Capsule()
                    .fill(Color(red: 0.85, green: 0.28, blue: 0.32))
                    .frame(width: 22 + 6 * poseProgress, height: 6)
                    .offset(y: 18)

                // Headband
                Capsule()
                    .fill(Color.brandAccent)
                    .frame(width: 68, height: 10)
                    .overlay {
                        Text("AZAR")
                            .font(.system(size: 7, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .offset(y: -28)
            }
            .offset(y: -58 - 6 * poseProgress)
            .rotationEffect(.degrees(-2 + Double(poseProgress) * 4))
        }
        .scaleEffect(0.92 + 0.08 * poseProgress)
    }
}

private struct HairSilhouette: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        path.move(to: CGPoint(x: w * 0.15, y: h * 0.55))
        path.addLine(to: CGPoint(x: w * 0.05, y: h * 0.15))
        path.addLine(to: CGPoint(x: w * 0.28, y: h * 0.32))
        path.addLine(to: CGPoint(x: w * 0.35, y: 0))
        path.addLine(to: CGPoint(x: w * 0.48, y: h * 0.28))
        path.addLine(to: CGPoint(x: w * 0.55, y: h * 0.02))
        path.addLine(to: CGPoint(x: w * 0.68, y: h * 0.30))
        path.addLine(to: CGPoint(x: w * 0.82, y: h * 0.05))
        path.addLine(to: CGPoint(x: w * 0.90, y: h * 0.38))
        path.addLine(to: CGPoint(x: w * 0.98, y: h * 0.22))
        path.addLine(to: CGPoint(x: w * 0.88, y: h * 0.62))
        path.addQuadCurve(
            to: CGPoint(x: w * 0.15, y: h * 0.55),
            control: CGPoint(x: w * 0.50, y: h * 0.95)
        )
        path.closeSubpath()
        return path
    }
}

/// One-shot spark burst for the victory moment. Settles; does not loop forever.
struct VictorySparkBurst: View {
    var progress: CGFloat

    private let sparks: [(angle: Double, distance: CGFloat, size: CGFloat)] = [
        (12, 78, 7), (48, 96, 5), (78, 70, 6), (118, 102, 4),
        (152, 84, 7), (198, 94, 5), (238, 76, 6), (288, 100, 5),
        (328, 88, 6), (355, 64, 4)
    ]

    var body: some View {
        ZStack {
            ForEach(Array(sparks.enumerated()), id: \.offset) { _, spark in
                Circle()
                    .fill(Color.brandAccent)
                    .frame(width: spark.size, height: spark.size)
                    .offset(
                        x: cos(spark.angle * .pi / 180) * spark.distance * progress,
                        y: sin(spark.angle * .pi / 180) * spark.distance * progress - 20
                    )
                    .opacity(Double(max(0, 1.1 - progress)))
                    .blur(radius: progress > 0.7 ? 1.5 : 0)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Full celebration stage used on the Workout Complete screen.
struct WorkoutVictoryStage: View {
    var prCount: Int
    /// Optional override; when nil the stage loads from `VictoryCharacterStore`.
    var customImage: UIImage? = nil
    var characterName: String = ""

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var appeared = false
    @State private var poseProgress: CGFloat = 0
    @State private var auraPulse: CGFloat = 0
    @State private var sparkProgress: CGFloat = 0
    @State private var showCopy = false
    @State private var showSpeech = false
    @State private var resolvedImage: UIImage?

    private var displayName: String {
        let trimmed = characterName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        // Keep names user-supplied — never invent a copyrighted character label.
        return resolvedImage == nil ? "Arc" : "Your champ"
    }

    private var usingCustom: Bool { resolvedImage != nil }

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .top) {
                ZStack {
                    if let resolvedImage {
                        customPortrait(resolvedImage)
                    } else {
                        WorkoutVictoryCharacter(
                            poseProgress: poseProgress,
                            auraPulse: auraPulse,
                            prefersReducedMotion: reduceMotion
                        )
                    }
                    VictorySparkBurst(progress: sparkProgress)
                        .frame(width: 220, height: 260)
                }

                if showSpeech {
                    speechBubble
                        .offset(y: usingCustom ? -8 : -4)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 36)
            .scaleEffect(appeared ? 1 : 0.86)

            Text(headline)
                .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                .multilineTextAlignment(.center)
                .opacity(showCopy ? 1 : 0)
                .offset(y: showCopy ? 0 : 12)

            Text(subhead)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
                .opacity(showCopy ? 1 : 0)
        }
        .onAppear {
            if resolvedImage == nil {
                resolvedImage = customImage ?? VictoryCharacterStore.loadImage()
            }
            runEntrance()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(headline). \(congratulation). \(subhead)")
    }

    private func customPortrait(_ image: UIImage) -> some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.brandAccent.opacity(0.4 * Double(auraPulse)),
                            Color.brandAccent.opacity(0.1 * Double(auraPulse)),
                            .clear
                        ],
                        center: .center,
                        startRadius: 40,
                        endRadius: 130
                    )
                )
                .frame(width: 240, height: 240)
                .scaleEffect(0.9 + 0.12 * auraPulse)

            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 168, height: 168)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color.brandAccent.opacity(0.85), lineWidth: 3)
                }
                .shadow(color: Color.brandAccent.opacity(0.35), radius: 16, y: 6)
                .rotationEffect(.degrees(appeared ? (reduceMotion ? 0 : -2) : 8))
                .scaleEffect(0.92 + 0.08 * poseProgress)
        }
        .frame(width: 220, height: 260)
    }

    private var speechBubble: some View {
        Text(congratulation)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(GymTheme.cardElevated)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.brandAccent.opacity(0.35), lineWidth: 1)
                    }
            )
            .padding(.horizontal, 24)
            .offset(y: usingCustom ? 8 : 0)
    }

    private var headline: String {
        if prCount > 0 {
            return prCount == 1 ? "New PR!" : "\(prCount) New PRs!"
        }
        return "Workout Complete"
    }

    private var congratulation: String {
        if prCount > 0 {
            return "\(displayName): \"That PR is yours. Incredible!\""
        }
        return "\(displayName): \"You finished strong — congrats!\""
    }

    private var subhead: String {
        if usingCustom {
            return prCount > 0
                ? "\(displayName) saw that grind. Session locked."
                : "\(displayName) is celebrating with you."
        }
        if prCount > 0 {
            return "Arc says you earned that one. Lock it in."
        }
        return "Session sealed. Arc is hyped for you."
    }

    private func runEntrance() {
        if reduceMotion {
            appeared = true
            poseProgress = 1
            auraPulse = 0.6
            sparkProgress = 0
            showCopy = true
            showSpeech = true
            return
        }

        withAnimation(GymMotion.entrance) {
            appeared = true
        }
        withAnimation(.spring(response: 0.48, dampingFraction: 0.72)) {
            poseProgress = 1
        }
        withAnimation(.easeOut(duration: 0.55)) {
            auraPulse = 1
            sparkProgress = 1
        }
        withAnimation(GymMotion.entrance.delay(0.12)) {
            showSpeech = true
        }
        withAnimation(GymMotion.entrance.delay(0.22)) {
            showCopy = true
        }
    }
}

#Preview {
    ZStack {
        GymTheme.background.ignoresSafeArea()
        WorkoutVictoryStage(prCount: 2)
    }
    .preferredColorScheme(.dark)
}
