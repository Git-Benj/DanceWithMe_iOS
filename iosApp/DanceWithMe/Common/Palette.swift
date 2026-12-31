import Shared
import SwiftUI

enum Palette {
    static let accent = Color(hex: 0xD84315)

    /// Dark enough for white text; index = CourseColors.colorIndex (same colours as Android).
    static let courses: [Color] = [
        Color(hex: 0xD84315), // casino / salsa
        Color(hex: 0xC2185B), // bachata
        Color(hex: 0x7B1FA2), // timba
        Color(hex: 0x3949AB), // son
        Color(hex: 0x00796B), // chachacha
        Color(hex: 0x2E7D32),
        Color(hex: 0x6D4C41), // afro
        Color(hex: 0x1565C0), // kizomba
        Color(hex: 0x00838F), // zouk
        Color(hex: 0xC62828)  // rueda
    ]

    static func course(_ name: String) -> Color {
        courses[Int(CourseColors.shared.colorIndex(courseName: name)) % courses.count]
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// A course in the weekly schedule: name (and start time if there is room).
/// Signed up: filled with the course colour. Not signed up: grey with a coloured edge.
struct CourseTile: View {
    let name: String
    let time: String?
    let signedUp: Bool

    var body: some View {
        let color = Palette.course(name)
        GeometryReader { geo in
            let roomy = geo.size.height >= 44
            let narrow = geo.size.width < 64
            HStack(spacing: 0) {
                if !signedUp {
                    Rectangle().fill(color).frame(width: 4)
                }
                VStack(spacing: 1) {
                    Text(name)
                        .font(.system(size: narrow ? 10 : 11, weight: .semibold))
                        .lineLimit(geo.size.height >= 32 && !narrow ? 2 : 1)
                        .multilineTextAlignment(.center)
                    if roomy, let time {
                        Text(time)
                            .font(.system(size: 9))
                            .opacity(0.85)
                    }
                }
                .foregroundStyle(signedUp ? Color.white : Color.secondary)
                .padding(.horizontal, 3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(signedUp ? color : Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}

/// Round badge with the course's initials, for lists and dialogs.
struct CourseBadge: View {
    let name: String
    var size: CGFloat = 48

    var body: some View {
        Circle()
            .fill(Palette.course(name))
            .frame(width: size, height: size)
            .overlay(
                Text(CourseColors.shared.initials(courseName: name))
                    .font(.system(size: size * 0.36, weight: .bold))
                    .foregroundStyle(.white)
            )
    }
}

/// The style's name on its colour, with its basic step: one dot per count (big = step, small = tap, ring = pause).
struct DanceStyleArt: View {
    let style: String
    var dotSize: CGFloat = 14

    var body: some View {
        let color = Palette.course(style)
        let steps = DanceSteps.shared.basicStep(style: style)
        ZStack {
            LinearGradient(colors: [color, color.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 8) {
                Text(style)
                    .font(dotSize < 14 ? .title2.bold() : .title.bold())
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    // one long word gets smaller instead of being split
                    .lineLimit(style.contains(" ") ? 2 : 1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 8)
                HStack(spacing: dotSize / 3) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, kind in
                        VStack(spacing: 2) {
                            StepDot(kind: kind, size: dotSize)
                            Text("\(index + 1)")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Basic step: \(DanceSteps.shared.describe(steps: steps))")
            }
        }
    }
}

private struct StepDot: View {
    let kind: StepKind
    let size: CGFloat

    var body: some View {
        Group {
            if kind == StepKind.pause {
                Circle().stroke(.white.opacity(0.8), lineWidth: 1.5)
            } else if kind == StepKind.tap {
                Circle().fill(.white.opacity(0.8)).padding(size * 0.25)
            } else {
                Circle().fill(.white)
            }
        }
        .frame(width: size, height: size)
    }
}
