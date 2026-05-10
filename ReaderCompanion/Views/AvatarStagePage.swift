import SwiftUI

struct AvatarStagePage: View {
    @EnvironmentObject private var store: ReaderStore
    @State private var gender: PresenterGender = .female

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ZStack {
                    Image(gender.assetName)
                        .resizable()
                        .scaledToFill()
                        .scaleEffect(store.session.status == .playing ? 1 + CGFloat(min(1, max(0, store.avatarLevel))) * 0.01 : 1)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .animation(.easeOut(duration: 0.16), value: store.avatarLevel)
                        .accessibilityLabel("伴读舞台")

                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0), location: 0.35),
                            .init(color: .black.opacity(0.42), location: 0.78),
                            .init(color: .black.opacity(0.66), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .allowsHitTesting(false)

                    stageOverlay
                        .padding(.horizontal, RCSpacing.l)
                        .padding(.bottom, RCSpacing.l)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)

                    genderSwitcher
                        .padding(.top, RCSpacing.l)
                        .padding(.trailing, RCSpacing.l)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .ignoresSafeArea(.container, edges: .top)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var genderSwitcher: some View {
        HStack(spacing: 6) {
            ForEach(PresenterGender.allCases) { option in
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        gender = option
                    }
                    store.setPresenterVoice(isMale: option == .male)
                } label: {
                    Image(systemName: option.iconName)
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .foregroundStyle(gender == option ? .black : .white)
                        .background(gender == option ? .white : .clear, in: Circle())
                }
                .accessibilityLabel(option.accessibilityLabel)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: Capsule())
        .onAppear {
            store.setPresenterVoice(isMale: gender == .male)
        }
    }

    private var stageOverlay: some View {
        VStack(alignment: .leading, spacing: RCSpacing.m) {
            HStack(alignment: .bottom, spacing: RCSpacing.m) {
                VStack(alignment: .leading, spacing: RCSpacing.xs) {
                    Label(statusTitle, systemImage: AvatarCompanionView.icon(for: store.session.status))
                        .font(.rcFootnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.86))

                    Text(store.selectedVoice.name)
                        .font(.system(.title2, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(store.selectedDocument?.title ?? "先在文档页选择一本书")
                        .font(.rcFootnote)
                        .foregroundStyle(.white.opacity(0.74))
                        .lineLimit(1)

                    Text(stageCaption)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(4)
                        .lineSpacing(3)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.16), value: stageCaption)
                }

                Spacer(minLength: RCSpacing.m)

                AvatarCompanionView(level: store.avatarLevel, status: store.session.status, size: .compact)
                    .padding(8)
                    .background(.ultraThinMaterial, in: Capsule())
            }

            HStack(spacing: RCSpacing.m) {
                Button {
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
                } label: {
                    Label(primaryTitle, systemImage: primaryIcon)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(.white)
                .foregroundStyle(.black)
                .disabled(store.selectedDocument == nil)

                Button {
                    store.stop()
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.headline)
                        .frame(width: 50, height: 50)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .tint(.white)
            }
            .padding(10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: RCRadius.card, style: .continuous))
        }
    }

    private var statusTitle: String {
        switch store.session.status {
        case .idle: "准备就绪"
        case .loading: "正在准备"
        case .playing: "正在朗读"
        case .paused: "已暂停"
        case .failed: "需要处理"
        }
    }

    private var stageCaption: String {
        if let liveCaption = store.liveCaptionSnippet {
            return liveCaption
        }

        guard let document = store.selectedDocument else {
            return "字幕会跟随朗读显示"
        }

        let paragraphs = document.paragraphs
        guard paragraphs.indices.contains(store.session.paragraphIndex) else {
            return paragraphs.first ?? "字幕会跟随朗读显示"
        }

        return paragraphs[store.session.paragraphIndex]
    }

    private var primaryTitle: String {
        switch store.session.status {
        case .playing: "暂停"
        case .paused: "继续"
        case .loading: "取消"
        default: "开始播读"
        }
    }

    private var primaryIcon: String {
        switch store.session.status {
        case .playing: "pause.fill"
        case .loading: "xmark"
        default: "play.fill"
        }
    }
}

private enum PresenterGender: String, CaseIterable, Identifiable {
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

    var accessibilityLabel: String {
        switch self {
        case .female: "切换到女声舞台形象"
        case .male: "切换到男声舞台形象"
        }
    }
}
