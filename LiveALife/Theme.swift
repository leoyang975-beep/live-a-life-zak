import SwiftUI
import UIKit

/// zak edition design: warm paper, deep ink, editorial serif.
/// Deliberately a fixed light "paper" look (like a printed book page),
/// so it reads the same in light and dark mode.
extension Color {
    static let paper = Color(red: 0.980, green: 0.965, blue: 0.937)
    static let paperCard = Color(red: 1.0, green: 0.992, blue: 0.973)
    static let ink = Color(red: 0.110, green: 0.098, blue: 0.090)
    static let inkSoft = Color(red: 0.420, green: 0.392, blue: 0.361)
    static let clay = Color(red: 0.706, green: 0.325, blue: 0.149)
    static let clayDeep = Color(red: 0.580, green: 0.251, blue: 0.106)
    static let hairline = Color(red: 0.110, green: 0.098, blue: 0.090).opacity(0.12)
}

extension Font {
    static func serif(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif).weight(weight)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var enabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.paper)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .background(
                Capsule().fill(enabled ? Color.ink : Color.ink.opacity(0.35))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Color.inkSoft)
            .padding(.vertical, 10)
            .opacity(configuration.isPressed ? 0.5 : 1.0)
    }
}

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func recordStart() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    static func pageMade() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
