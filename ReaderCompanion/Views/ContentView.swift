import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: ReaderStore
    @State private var navigationPath = NavigationPath()
    @State private var presenter: HomePresenterGender = .female

    var body: some View {
        NavigationStack(path: $navigationPath) {
            SafeHomeView(
                presenter: $presenter,
                document: store.selectedDocument,
                captionRows: currentCaptionRows,
                progress: store.selectedDocument?.readingProgress ?? 0,
                status: store.session.status,
                rate: store.session.rate,
                avatarLevel: store.avatarLevel,
                openReader: { navigationPath.append(HomeRoute.reader) },
                openResources: { navigationPath.append(HomeRoute.resources) },
                stop: store.stop,
                playPause: playPause,
                seek: store.seek,
                setRate: store.setRate,
                setPresenter: { option in
                    presenter = option
                    store.setPresenterVoice(isMale: option == .male)
                }
            )
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .reader:
                    ReaderPlayerView()
                case .resources:
                    ResourceLibraryView()
                }
            }
        }
        .tint(RCColor.accent)
        .alert("提示", isPresented: messageBinding) {
            Button("好", role: .cancel) {
                store.userMessage = nil
            }
        } message: {
            Text(store.userMessage ?? "")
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

    private var messageBinding: Binding<Bool> {
        Binding(
            get: { store.userMessage != nil },
            set: { newValue in
                if !newValue {
                    store.userMessage = nil
                }
            }
        )
    }

    private func playPause() {
        guard store.selectedDocument != nil else {
            navigationPath.append(HomeRoute.resources)
            return
        }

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
}

private enum HomeRoute: Hashable {
    case reader
    case resources
}

private struct SafeHomeView: View {
    @Binding var presenter: HomePresenterGender
    let document: ReadableDocument?
    let captionRows: [String]
    let progress: Double
    let status: PlaybackStatus
    let rate: Double
    let avatarLevel: Double
    let openReader: () -> Void
    let openResources: () -> Void
    let stop: () -> Void
    let playPause: () -> Void
    let seek: (Double, Bool) -> Void
    let setRate: (Double) -> Void
    let setPresenter: (HomePresenterGender) -> Void

    @State private var sliderProgress = 0.0
    @State private var wasPlayingBeforeDrag = false

    var body: some View {
        GeometryReader { proxy in
            let fullWidth = proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing
            let fullHeight = proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom

            ZStack {
                Color.black.ignoresSafeArea()

                Image(presenter.assetName)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(status == .playing ? 1 + CGFloat(min(1, max(0, avatarLevel))) * 0.008 : 1)
                    .frame(width: fullWidth, height: fullHeight)
                    .clipped()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                LinearGradient(
                    colors: [.clear, .black.opacity(0.18), .black.opacity(0.78)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)

                HomeFullScreenSubtitleView(
                    title: document?.title ?? "选择一本文档开始播放",
                    rows: captionRows,
                    status: status
                )
                .padding(.horizontal, 22)
                .padding(.top, proxy.safeAreaInsets.top + 96)
                .padding(.bottom, proxy.safeAreaInsets.bottom + 142)
                .frame(width: fullWidth, height: fullHeight)
                .allowsHitTesting(false)

                VStack(spacing: 14) {
                    topPresenterSwitch

                    Spacer()

                    VStack(spacing: 12) {
                        Slider(
                            value: Binding(
                                get: { sliderProgress },
                                set: { sliderProgress = $0 }
                            ),
                            in: 0...1,
                            onEditingChanged: handleProgressEditing
                        )
                        .tint(.white)
                        .disabled(document == nil)

                        HStack(spacing: 12) {
                            Button {
                                openReader()
                            } label: {
                                Image(systemName: "text.bubble.fill")
                                    .frame(width: 38, height: 38)
                            }
                            .buttonStyle(.bordered)
                            .tint(.white)

                            Button {
                                stop()
                            } label: {
                                Image(systemName: "stop.fill")
                                    .frame(width: 38, height: 38)
                            }
                            .buttonStyle(.bordered)
                            .tint(.white)
                            .disabled(document == nil)

                            Button {
                                playPause()
                            } label: {
                                Image(systemName: primaryIcon)
                                    .font(.system(size: 28, weight: .bold))
                                    .frame(width: 66, height: 66)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.white)
                            .foregroundStyle(.black)
                            .accessibilityLabel("播放或暂停")

                            Menu {
                                ForEach([0.8, 1.0, 1.2, 1.5, 2.0], id: \.self) { value in
                                    Button("\(value, specifier: "%.1f")x") {
                                        setRate(value)
                                    }
                                }
                            } label: {
                                Text("\(rate, specifier: "%.1f")x")
                                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
                                    .frame(width: 48, height: 38)
                            }
                            .buttonStyle(.bordered)
                            .tint(.white)

                            Button {
                                openResources()
                            } label: {
                                Image(systemName: "folder.fill")
                                    .frame(width: 38, height: 38)
                            }
                            .buttonStyle(.bordered)
                            .tint(.white)
                        }

                        Text(statusText)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.62))
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .padding(14)
                    .background(.black.opacity(0.30), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .padding(.horizontal, 18)
                .padding(.top, proxy.safeAreaInsets.top + 28)
                .padding(.bottom, proxy.safeAreaInsets.bottom + 12)
                .frame(width: fullWidth, height: fullHeight)
            }
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            sliderProgress = progress
        }
        .onChange(of: progress) { _, newValue in
            if !wasPlayingBeforeDrag {
                sliderProgress = newValue
            }
        }
    }

    private var topPresenterSwitch: some View {
        HStack(spacing: 10) {
            Spacer()
            ForEach(HomePresenterGender.allCases) { option in
                Button {
                    setPresenter(option)
                } label: {
                    Image(systemName: option.iconName)
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.circle)
                .tint(presenter == option ? .white : .black.opacity(0.42))
                .foregroundStyle(presenter == option ? .black : .white)
                .accessibilityLabel(option == .male ? "切换男声" : "切换女声")
            }
        }
        .padding(.horizontal, 18)
    }

    private var primaryIcon: String {
        switch status {
        case .playing:
            "pause.fill"
        case .loading:
            "xmark"
        default:
            "play.fill"
        }
    }

    private var statusText: String {
        switch status {
        case .idle:
            document == nil ? "先从资源选择文档" : "准备播放"
        case .loading:
            "正在准备，点中间按钮可取消"
        case .playing:
            "正在朗读"
        case .paused:
            "已暂停"
        case .failed:
            "播放失败"
        }
    }

    private func handleProgressEditing(_ editing: Bool) {
        if editing {
            wasPlayingBeforeDrag = status == .playing
            if wasPlayingBeforeDrag {
                stop()
            }
        } else {
            seek(sliderProgress, wasPlayingBeforeDrag)
            wasPlayingBeforeDrag = false
        }
    }
}

private struct HomeFullScreenSubtitleView: View {
    let title: String
    let rows: [String]
    let status: PlaybackStatus

    private var normalizedRows: [String] {
        let padded = rows + Array(repeating: "", count: max(0, 4 - rows.count))
        return Array(padded.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            titleBlock

            Spacer(minLength: 26)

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

            Spacer(minLength: 18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.26), value: normalizedRows.joined(separator: "|"))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(([title] + normalizedRows).filter { !$0.isEmpty }.joined(separator: " "))
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(2)
                .shadow(color: .black.opacity(0.72), radius: 8, x: 0, y: 3)

            Text(statusText)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.60))
                .lineLimit(1)
                .shadow(color: .black.opacity(0.66), radius: 5, x: 0, y: 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func captionLine(_ text: String, index: Int) -> some View {
        let isActive = index == 1
        return Text(text.isEmpty ? " " : text)
            .font(.system(size: isActive ? 23 : 19, weight: isActive ? .semibold : .medium))
            .foregroundStyle(.white.opacity(isActive ? 0.96 : 0.58))
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .shadow(color: .black.opacity(isActive ? 0.82 : 0.68), radius: isActive ? 10 : 7, x: 0, y: 3)
            .frame(maxWidth: .infinity, minHeight: isActive ? 66 : 54, alignment: .leading)
            .contentTransition(.opacity)
    }

    private var statusText: String {
        switch status {
        case .idle:
            "准备播放"
        case .loading:
            "正在准备"
        case .playing:
            "正在朗读"
        case .paused:
            "已暂停"
        case .failed:
            "播放失败"
        }
    }
}

private enum HomePresenterGender: String, CaseIterable, Identifiable {
    case female
    case male

    var id: String { rawValue }

    var assetName: String {
        switch self {
        case .female: "AvatarPresenterFemale"
        case .male: "AvatarPresenterMale"
        }
    }

    var iconName: String {
        switch self {
        case .female: "person.fill"
        case .male: "person"
        }
    }
}

struct LiveCaptionQueueView: View {
    let rows: [String]
    var fontSize: CGFloat = 13
    var minLineHeight: CGFloat = 17
    var lineLimit: Int = 1
    var textColor: Color = .white
    var activeOpacity: Double = 0.92
    var inactiveOpacity: Double = 0.58

    private var normalizedRows: [String] {
        let padded = rows + Array(repeating: "", count: max(0, 4 - rows.count))
        return Array(padded.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(0..<4, id: \.self) { index in
                let line = normalizedRows[index]
                Text(line.isEmpty ? " " : line)
                    .font(.system(size: fontSize, weight: index == 1 ? .semibold : .medium))
                    .foregroundStyle(textColor.opacity(index == 1 ? activeOpacity : inactiveOpacity))
                    .lineLimit(lineLimit)
                    .frame(maxWidth: .infinity, minHeight: minLineHeight, alignment: .leading)
                    .id("\(index)-\(line)")
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: normalizedRows.joined(separator: "|"))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(normalizedRows.filter { !$0.isEmpty }.joined(separator: " "))
    }
}

#Preview {
    ContentView()
        .environmentObject(ReaderStore())
}
