import SwiftUI

enum RCColor {
    static let accent = Color.teal
    static let accentMuted = Color.teal.opacity(0.12)
    static let fgPrimary = Color.primary
    static let fgSecondary = Color.secondary
    static let fgTertiary = Color(.tertiaryLabel)
    static let bgSystem = Color(.systemBackground)
    static let bgGrouped = Color(.systemGroupedBackground)
    static let bgSecondary = Color(.secondarySystemBackground)
    static let bgFill = Color(.systemFill)
    static let separator = Color(.separator)
    static let recording = Color.red
}

enum RCSpacing {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 32
}

enum RCRadius {
    static let card: CGFloat = 12
    static let button: CGFloat = 10
}

extension Font {
    static let rcTitle = Font.system(.title2, weight: .bold)
    static let rcSectionHeader = Font.system(.subheadline, weight: .semibold).smallCaps()
    static let rcHeadline = Font.system(.headline)
    static let rcBody = Font.system(.body)
    static let rcParagraphActive = Font.system(.title3, weight: .semibold)
    static let rcParagraphInactive = Font.system(.body)
    static let rcCaption = Font.system(.caption)
    static let rcFootnote = Font.system(.footnote)
    static let rcMonoNumeric = Font.system(.body, design: .rounded).monospacedDigit()
}

struct ProgressRing: View {
    let progress: Double
    var lineWidth: CGFloat = 3

    var body: some View {
        ZStack {
            Circle()
                .stroke(RCColor.bgFill, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(RCColor.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .accessibilityLabel("阅读进度")
        .accessibilityValue("\(Int(progress * 100))%")
    }
}
