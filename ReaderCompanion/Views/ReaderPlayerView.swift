import SwiftUI

struct ReaderPlayerView: View {
    @EnvironmentObject private var store: ReaderStore

    var body: some View {
        VStack(spacing: RCSpacing.m) {
            NowPlayingHeader(document: store.selectedDocument)

            ParagraphReader(
                document: store.selectedDocument,
                currentIndex: store.session.paragraphIndex,
                captionRows: currentCaptionRows
            )
            .layoutPriority(0)

            TransportBar(
                progress: store.selectedDocument?.readingProgress ?? 0,
                rate: store.session.rate,
                status: store.session.status,
                hasDocument: store.selectedDocument != nil,
                primaryIcon: primaryControlIcon,
                playPauseAction: playPause,
                stopAction: store.stop,
                seekAction: store.seek,
                setRate: store.setRate
            )
            .layoutPriority(2)
            .zIndex(2)

            CompanionStrip(
                level: store.avatarLevel,
                status: store.session.status,
                selectedVoice: store.selectedVoice
            )
            .layoutPriority(1)
            .zIndex(2)
        }
        .padding(.horizontal, RCSpacing.l)
        .padding(.vertical, RCSpacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(RCColor.bgSystem)
        .navigationTitle("播放")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var primaryControlIcon: String {
        switch store.session.status {
        case .playing: "pause.fill"
        case .loading: "xmark"
        default: "play.fill"
        }
    }

    private func playPause() {
        switch store.session.status {
        case .playing:
            store.pause()
        case .paused:
            store.resume()
        case .loading:
            store.stop()
        default:
            store.play()
        }
    }

    private var currentCaptionRows: [String] {
        if let liveCaptionRows = store.liveCaptionRows {
            return liveCaptionRows
        }

        guard let document = store.selectedDocument else {
            return ["", "字幕会跟随朗读显示", "", ""]
        }

        let paragraphs = document.paragraphs
        let paragraph = paragraphs.indices.contains(store.session.paragraphIndex)
            ? paragraphs[store.session.paragraphIndex]
            : (paragraphs.first ?? "字幕会跟随朗读显示")
        return store.previewCaptionRows(for: paragraph)
    }
}

private struct NowPlayingHeader: View {
    let document: ReadableDocument?

    var body: some View {
        VStack(alignment: .leading, spacing: RCSpacing.s) {
            Text(document?.title ?? "准备开始朗读")
                .font(.rcTitle)
                .foregroundStyle(RCColor.fgPrimary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let document {
                HStack(spacing: RCSpacing.s) {
                    Text("\(document.format.label)")
                    Text("·")
                    Text("\(document.wordCountEstimate) 字词")
                    Text("·")
                    Text("\(Int(document.readingProgress * 100))%")
                }
                .font(.rcCaption.monospacedDigit())
                .foregroundStyle(RCColor.fgSecondary)
            } else {
                Text("导入文档后，可以在这里继续听上次进度。")
                    .font(.rcBody)
                    .foregroundStyle(RCColor.fgSecondary)
            }
        }
    }
}

struct VirtualPresenterStage: View {
    let level: Double
    let status: PlaybackStatus
    let voiceName: String
    let documentTitle: String?
    var layout: Layout = .compact
    @State private var breatheOffset: CGFloat = 0
    @State private var loadingPhase: Double = 0

    enum Layout {
        case compact
        case full
    }

    var body: some View {
        Group {
            if layout == .full {
                VStack(spacing: RCSpacing.xl) {
                    presenter
                        .frame(width: 260, height: 260)

                    presenterText(alignment: .center)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: RCSpacing.l) {
                    presenter
                        .frame(width: 112, height: 112)

                    presenterText(alignment: .leading)

                    Spacer(minLength: 0)
                }
            }
        }
        .padding(RCSpacing.m)
        .frame(maxWidth: .infinity, minHeight: layout == .full ? nil : 132, alignment: .leading)
        .background(RCColor.bgSecondary, in: RoundedRectangle(cornerRadius: RCRadius.card, style: .continuous))
        .onAppear {
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                breatheOffset = -2
            }
            withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) {
                loadingPhase = .pi * 2
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("虚拟播讲人，\(statusText)，系统声音")
    }

    private func presenterText(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: RCSpacing.s) {
            Label(statusText, systemImage: AvatarCompanionView.icon(for: status))
                .font(.rcFootnote.weight(.medium))
                .foregroundStyle(RCColor.fgSecondary)

            Text(voiceName)
                .font(layout == .full ? .system(.largeTitle, weight: .bold) : .rcTitle)
                .foregroundStyle(RCColor.fgPrimary)
                .lineLimit(1)

            Text(documentTitle == nil ? "导入文档后，虚拟播讲人会在这里朗读。" : "正在为你播读当前文档")
                .font(layout == .full ? .rcBody : .rcFootnote)
                .foregroundStyle(RCColor.fgSecondary)
                .lineLimit(2)
        }
    }

    @ViewBuilder
    private var presenter: some View {
        if layout == .full {
            fullPortraitPresenter
        } else {
            compactPresenter
        }
    }

    private var fullPortraitPresenter: some View {
        ZStack(alignment: .bottomTrailing) {
            Image("virtual-presenter-handsome")
                .resizable()
                .scaledToFill()
                .scaleEffect(status == .playing ? 1 + CGFloat(min(1, max(0, level))) * 0.012 : 1)
                .frame(width: 260, height: 260)
                .clipShape(RoundedRectangle(cornerRadius: RCRadius.card, style: .continuous))
                .animation(.easeOut(duration: 0.16), value: level)

            RoundedRectangle(cornerRadius: RCRadius.card, style: .continuous)
                .stroke(RCColor.separator.opacity(0.35), lineWidth: 0.5)

            AvatarCompanionView(level: level, status: status, size: .compact)
                .padding(8)
                .background(.thinMaterial, in: Capsule())
                .padding(12)
        }
        .background(RCColor.bgSystem, in: RoundedRectangle(cornerRadius: RCRadius.card, style: .continuous))
    }

    private var compactPresenter: some View {
        ZStack {
            RoundedRectangle(cornerRadius: RCRadius.card, style: .continuous)
                .fill(RCColor.bgSystem)
                .overlay {
                    RoundedRectangle(cornerRadius: RCRadius.card, style: .continuous)
                        .stroke(RCColor.separator.opacity(0.35), lineWidth: 0.5)
                }

            VStack(spacing: 0) {
                head
                    .frame(width: headSize.width, height: headSize.height)
                    .offset(y: breatheOffset)

                shoulders
                    .frame(width: shoulderSize.width, height: shoulderSize.height)
                    .offset(y: -2)
            }
        }
    }

    private var head: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color(.systemGray5))
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color(.systemGray3))
                        .frame(height: layout == .full ? 52 : 23)
                        .padding(.horizontal, 6)
                        .padding(.top, 5)
                }

            HStack(spacing: layout == .full ? 36 : 15) {
                Capsule()
                    .fill(RCColor.fgSecondary)
                    .frame(width: layout == .full ? 10 : 5, height: eyeHeight)
                Capsule()
                    .fill(RCColor.fgSecondary)
                    .frame(width: layout == .full ? 10 : 5, height: eyeHeight)
            }
            .offset(y: layout == .full ? -8 : -3)

            Capsule()
                .fill(mouthColor)
                .frame(width: mouthWidth, height: mouthHeight)
                .offset(y: layout == .full ? 48 : 20)
                .animation(.spring(response: 0.10, dampingFraction: 0.68), value: level)
                .animation(.easeInOut(duration: 0.25), value: status)
        }
    }

    private var shoulders: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(.systemGray5))
                .frame(height: layout == .full ? 78 : 34)

            Capsule()
                .fill(status == .playing ? RCColor.accent : RCColor.fgTertiary)
                .frame(width: layout == .full ? 76 : 32, height: layout == .full ? 8 : 4)
                .padding(.bottom, layout == .full ? 22 : 9)
        }
    }

    private var headSize: CGSize {
        layout == .full ? CGSize(width: 150, height: 164) : CGSize(width: 66, height: 72)
    }

    private var shoulderSize: CGSize {
        layout == .full ? CGSize(width: 190, height: 82) : CGSize(width: 82, height: 34)
    }

    private var eyeHeight: CGFloat {
        if layout == .full {
            return status == .paused ? 4 : 16
        }
        return status == .paused ? 2.5 : 7
    }

    private var mouthWidth: CGFloat {
        let scale = layout == .full ? 2.35 : 1
        switch status {
        case .playing:
            return (16 + CGFloat(min(1, max(0, level))) * 11) * scale
        case .loading:
            return (16 + CGFloat(0.5 + 0.5 * sin(loadingPhase)) * 8) * scale
        case .failed:
            return 6 * scale
        default:
            return 18 * scale
        }
    }

    private var mouthHeight: CGFloat {
        let scale = layout == .full ? 2.25 : 1
        switch status {
        case .playing:
            return (4 + CGFloat(min(1, max(0, level))) * 8) * scale
        case .loading:
            return 5 * scale
        case .failed:
            return 6 * scale
        default:
            return 3 * scale
        }
    }

    private var mouthColor: Color {
        switch status {
        case .playing, .loading:
            return RCColor.accent
        case .failed:
            return RCColor.fgSecondary
        default:
            return RCColor.fgTertiary
        }
    }

    private var statusText: String {
        switch status {
        case .idle: "等待文档"
        case .loading: "准备播读"
        case .playing: "虚拟人正在朗读"
        case .paused: "播读已暂停"
        case .failed: "播读遇到问题"
        }
    }
}

private struct ParagraphReader: View {
    let document: ReadableDocument?
    let currentIndex: Int
    let captionRows: [String]

    var body: some View {
        Group {
            if let document, !document.paragraphs.isEmpty {
                FullScreenCaptionPanel(
                    rows: captionRows,
                    progressText: "\(min(100, max(0, Int(document.readingProgress * 100))))%"
                )
            } else {
                empty
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private var empty: some View {
        ContentUnavailableView(
            "还没有文档",
            systemImage: "books.vertical",
            description: Text("到“文档”里导入 PDF、EPUB、图片或文本。")
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct FullScreenCaptionPanel: View {
    let rows: [String]
    let progressText: String

    private var normalizedRows: [String] {
        let padded = rows + Array(repeating: "", count: max(0, 4 - rows.count))
        return Array(padded.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("滚动字幕")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(RCColor.fgSecondary)

                Spacer()

                Text(progressText)
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(RCColor.fgTertiary)
            }
            .padding(.bottom, RCSpacing.l)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 18) {
                ForEach(0..<4, id: \.self) { index in
                    captionLine(normalizedRows[index], index: index)
                        .id("\(index)-\(normalizedRows[index])")
                        .transition(.asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity),
                            removal: .move(edge: .top).combined(with: .opacity)
                        ))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, RCSpacing.l)
        .padding(.vertical, RCSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RCColor.bgSecondary)
        .clipShape(RoundedRectangle(cornerRadius: RCRadius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: RCRadius.card, style: .continuous)
                .stroke(RCColor.separator.opacity(0.55), lineWidth: 0.5)
        }
        .animation(.easeInOut(duration: 0.24), value: normalizedRows.joined(separator: "|"))
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(normalizedRows.filter { !$0.isEmpty }.joined(separator: " "))
    }

    private func captionLine(_ text: String, index: Int) -> some View {
        let isActive = index == 1
        return Text(text.isEmpty ? " " : text)
            .font(.system(size: isActive ? 25 : 20, weight: isActive ? .semibold : .medium))
            .foregroundStyle(isActive ? RCColor.fgPrimary : RCColor.fgSecondary)
            .lineSpacing(5)
            .lineLimit(isActive ? 3 : 2)
            .minimumScaleFactor(0.86)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: isActive ? 92 : 70, alignment: .leading)
            .opacity(isActive ? 1 : 0.64)
            .contentTransition(.opacity)
    }
}

private struct TransportBar: View {
    let progress: Double
    let rate: Double
    let status: PlaybackStatus
    let hasDocument: Bool
    let primaryIcon: String
    let playPauseAction: () -> Void
    let stopAction: () -> Void
    let seekAction: (Double, Bool) -> Void
    let setRate: (Double) -> Void
    @State private var sliderProgress: Double = 0
    @State private var wasPlayingBeforeDrag = false

    var body: some View {
        VStack(spacing: RCSpacing.m) {
            Slider(
                value: Binding(
                    get: { sliderProgress },
                    set: { newValue in
                        sliderProgress = newValue
                    }
                ),
                in: 0...1,
                onEditingChanged: { editing in
                    if editing {
                        wasPlayingBeforeDrag = status == .playing
                        if wasPlayingBeforeDrag {
                            stopAction()
                        }
                    } else {
                        seekAction(sliderProgress, wasPlayingBeforeDrag)
                        wasPlayingBeforeDrag = false
                    }
                }
            )
                .tint(RCColor.accent)
                .disabled(!hasDocument)
                .accessibilityLabel("播放进度")
                .accessibilityValue("\(Int(sliderProgress * 100))%")
                .onAppear {
                    sliderProgress = progress
                }
                .onChange(of: progress) { _, newValue in
                    if !wasPlayingBeforeDrag {
                        sliderProgress = newValue
                    }
                }

            HStack(spacing: RCSpacing.m) {
                Button(action: stopAction) {
                    Image(systemName: "stop.fill")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.bordered)

                Button(action: playPauseAction) {
                    Image(systemName: primaryIcon)
                        .font(.system(size: 32, weight: .semibold))
                        .frame(width: 76, height: 76)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!hasDocument)

                Menu {
                    ForEach([0.8, 1.0, 1.2, 1.5, 2.0], id: \.self) { value in
                        Button("\(value, specifier: "%.1f")x") {
                            setRate(value)
                        }
                    }
                } label: {
                    Text("\(rate, specifier: "%.1f")x")
                        .font(.rcMonoNumeric.weight(.semibold))
                        .frame(width: 54, height: 44)
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

private struct CompanionStrip: View {
    let level: Double
    let status: PlaybackStatus
    let selectedVoice: VoiceProfile

    var body: some View {
        HStack(spacing: RCSpacing.m) {
            AvatarCompanionView(level: level, status: status, size: .compact)

            VStack(alignment: .leading, spacing: RCSpacing.xs) {
                Label(statusText, systemImage: AvatarCompanionView.icon(for: status))
                    .font(.rcFootnote.weight(.medium))
                    .foregroundStyle(RCColor.fgSecondary)

                Text(selectedVoice.name)
                    .font(.rcHeadline)
                    .foregroundStyle(RCColor.fgPrimary)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding(RCSpacing.m)
        .background(RCColor.bgSecondary, in: RoundedRectangle(cornerRadius: RCRadius.card, style: .continuous))
    }

    private var statusText: String {
        switch status {
        case .idle: "准备朗读"
        case .loading: "准备音频"
        case .playing: "正在朗读"
        case .paused: "已暂停"
        case .failed: "需要处理"
        }
    }
}
