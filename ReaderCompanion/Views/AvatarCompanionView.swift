import SwiftUI

struct AvatarCompanionView: View {
    enum Size {
        case compact
        case regular

        var diameter: CGFloat {
            switch self {
            case .compact: 44
            case .regular: 96
            }
        }

        var barCount: Int {
            switch self {
            case .compact: 5
            case .regular: 7
            }
        }
    }

    let level: Double
    let status: PlaybackStatus
    var size: Size = .regular

    @State private var breatheOffset: CGFloat = 0
    @State private var loadingPhase: Double = 0
    @State private var frozenLevel: Double = 0

    var body: some View {
        VStack(spacing: RCSpacing.s) {
            ZStack {
                Circle()
                    .fill(.regularMaterial)
                    .overlay {
                        Circle()
                            .stroke(RCColor.separator.opacity(0.45), lineWidth: 0.5)
                    }

                if status == .failed {
                    Image(systemName: Self.icon(for: status))
                        .font(.system(size: size.diameter * 0.28, weight: .semibold))
                        .foregroundStyle(RCColor.fgSecondary)
                } else {
                    waveformBars
                        .padding(size == .compact ? 10 : 20)
                }
            }
            .frame(width: size.diameter, height: size.diameter)
            .offset(y: breatheOffset)

            if size == .regular {
                Label(statusText, systemImage: Self.icon(for: status))
                    .font(.rcFootnote.weight(.medium))
                    .foregroundStyle(RCColor.fgSecondary)
                    .labelStyle(.titleAndIcon)
            }
        }
        .onAppear {
            frozenLevel = level
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
                breatheOffset = -3
            }
            withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
                loadingPhase = .pi * 2
            }
        }
        .onChange(of: level) { _, newValue in
            if status != .paused {
                frozenLevel = newValue
            }
        }
        .accessibilityLabel("伴读声波")
        .accessibilityValue(statusText)
    }

    private var waveformBars: some View {
        HStack(alignment: .center, spacing: size == .compact ? 3 : 5) {
            ForEach(0..<size.barCount, id: \.self) { index in
                Capsule()
                    .fill(status == .idle ? RCColor.fgTertiary : RCColor.accent)
                    .frame(width: size == .compact ? 3.5 : 6, height: barHeight(at: index))
                    .animation(.spring(response: 0.12, dampingFraction: 0.72), value: level)
                    .animation(.easeInOut(duration: 0.3), value: status)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func barHeight(at index: Int) -> CGFloat {
        let base = size == .compact ? 4.0 : 6.0
        let maxHeight = size == .compact ? 22.0 : 48.0

        switch status {
        case .idle:
            return base
        case .loading:
            let offset = Double(index) * 0.75
            let wave = 0.5 + 0.5 * sin(loadingPhase + offset)
            return base + (maxHeight - base) * (0.22 + wave * 0.42)
        case .playing:
            let weight = 0.55 + 0.45 * sin(Double(index + 1) * 1.37)
            return base + (maxHeight - base) * max(0.18, min(1, level * weight))
        case .paused:
            return base + (maxHeight - base) * max(0.16, min(0.72, frozenLevel))
        case .failed:
            return base
        }
    }

    private var statusText: String {
        switch status {
        case .idle: "准备就绪"
        case .loading: "正在准备"
        case .playing: "正在朗读"
        case .paused: "已暂停"
        case .failed: "需要处理"
        }
    }

    static func icon(for status: PlaybackStatus) -> String {
        switch status {
        case .idle: "waveform"
        case .loading: "hourglass"
        case .playing: "waveform"
        case .paused: "pause.circle"
        case .failed: "exclamationmark"
        }
    }
}

#Preview {
    AvatarCompanionView(level: 0.8, status: .playing)
        .padding()
}
