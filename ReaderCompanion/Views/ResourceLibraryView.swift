import SwiftUI
import UniformTypeIdentifiers

struct ResourceLibraryView: View {
    @EnvironmentObject private var store: ReaderStore
    @State private var selectedTab: ResourceTab = .documents
    @State private var isDocumentImporterPresented = false

    private let readableTypes: [UTType] = [
        .pdf,
        .plainText,
        .text,
        .utf8PlainText,
        .rtf,
        .html,
        .image,
        UTType(filenameExtension: "md") ?? .plainText,
        UTType(filenameExtension: "markdown") ?? .plainText,
        UTType(filenameExtension: "epub") ?? .data
    ]

    var body: some View {
        VStack(spacing: 0) {
            tabBar
            Divider()

            switch selectedTab {
            case .documents:
                documentsContent
            case .voices:
                voicesContent
            }
        }
        .navigationTitle("资源")
        .navigationBarTitleDisplayMode(.inline)
        .background(RCColor.bgGrouped)
        .fileImporter(
            isPresented: $isDocumentImporterPresented,
            allowedContentTypes: readableTypes,
            allowsMultipleSelection: false
        ) { result in
            Task {
                do {
                    guard let url = try result.get().first else { return }
                    await store.importDocument(from: url)
                } catch {
                    store.userMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Tab Bar

    private var tabBar: some View {
        HStack(spacing: RCSpacing.s) {
            ForEach(ResourceTab.allCases) { tab in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedTab = tab
                    }
                } label: {
                    Text(tab.label)
                        .font(.system(size: 15, weight: selectedTab == tab ? .bold : .medium))
                        .foregroundStyle(selectedTab == tab ? .white : RCColor.fgSecondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background(
                            selectedTab == tab ? RCColor.accent : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.label)
            }

            Spacer()

            if selectedTab == .documents {
                Button {
                    isDocumentImporterPresented = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.circle)
                .accessibilityLabel("导入文档")
            }
        }
        .padding(.horizontal, RCSpacing.l)
        .padding(.top, RCSpacing.m)
        .padding(.bottom, RCSpacing.s)
    }

    // MARK: - Documents Tab

    private var documentsContent: some View {
        Group {
            if store.documents.isEmpty {
                ContentUnavailableView {
                    Label("还没有文档", systemImage: "books.vertical")
                } description: {
                    Text("点击右上角加号导入 PDF、EPUB、图片或文本。")
                }
            } else {
                List {
                    if let recent = store.selectedDocument {
                        Section("最近在读") {
                            Button {
                                store.selectDocument(recent)
                                store.play()
                            } label: {
                                ResourceDocumentRow(
                                    document: recent,
                                    isSelected: true,
                                    showProgress: true
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Section("全部文档 · \(store.documents.count)") {
                        ForEach(store.documents) { document in
                            Button {
                                store.selectDocument(document)
                            } label: {
                                ResourceDocumentRow(
                                    document: document,
                                    isSelected: store.selectedDocument?.id == document.id,
                                    showProgress: false
                                )
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .leading) {
                                Button("重听") {
                                    store.resetProgress(document)
                                }
                                .tint(RCColor.accent)
                            }
                            .swipeActions {
                                Button("删除", role: .destructive) {
                                    store.deleteDocument(document)
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    // MARK: - Voices Tab

    private var voicesContent: some View {
        let chineseProfiles = VoiceProfile.builtInProfiles.filter { $0.modelVersion.contains("zf_") || $0.modelVersion.contains("zm_") }
        let englishProfiles = VoiceProfile.builtInProfiles.filter { $0.modelVersion.contains("af_") || $0.modelVersion.contains("am_") }
        let systemVoices = chineseSystemVoices

        return List {
            if systemVoices.isEmpty {
                Section {
                    SystemVoiceDownloadHint(rescanAction: {
                        store.rescanSystemVoices()
                    })
                } header: {
                    Label("iPhone 系统中文声音", systemImage: "iphone.gen3.radiowaves.left.and.right")
                }
            } else {
                Section {
                    ForEach(systemVoices) { item in
                        SystemVoiceRow(
                            title: item.title,
                            option: item.option,
                            isSelected: item.usesMaleSlot
                                ? store.session.voiceProfileID == VoiceProfile.systemMale.id && store.session.systemMaleVoiceIdentifier == item.option.id
                                : store.session.voiceProfileID == VoiceProfile.systemFemale.id && store.session.systemFemaleVoiceIdentifier == item.option.id,
                            selectAction: {
                                store.assignSystemVoice(item.option, isMale: item.usesMaleSlot)
                            },
                            previewAction: {
                                store.previewSystemVoice(item.option)
                            },
                            stopPreviewAction: {
                                store.stopPreview()
                            }
                        )
                    }
                } header: {
                    Label("iPhone 系统中文声音", systemImage: "iphone.gen3.radiowaves.left.and.right")
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("这里显示本机当前开放给 App 使用的中文系统声音。刚下载新声音后，如果没有出现，可以点重新扫描。")

                        Button("重新扫描系统声音") {
                            store.rescanSystemVoices()
                        }
                    }
                }
            }

            Section {
                ForEach(chineseProfiles) { profile in
                    BuiltInVoiceRow(
                        profile: profile,
                        isSelected: store.session.voiceProfileID == profile.id,
                        showsPreview: true,
                        selectAction: {
                            store.selectVoice(profile)
                        },
                        previewAction: {
                            store.previewBuiltInVoice(profile)
                        },
                        stopPreviewAction: {
                            store.stopPreview()
                        }
                    )
                }
            } header: {
                Label("中文音色", systemImage: "waveform")
            } footer: {
                Text("Kokoro v1.1 本地合成引擎 · 支持中英文混读")
            }

            Section {
                ForEach(englishProfiles) { profile in
                    BuiltInVoiceRow(
                        profile: profile,
                        isSelected: store.session.voiceProfileID == profile.id,
                        showsPreview: false,
                        selectAction: {
                            store.selectVoice(profile)
                        },
                        previewAction: {
                            store.previewBuiltInVoice(profile)
                        },
                        stopPreviewAction: {
                            store.stopPreview()
                        }
                    )
                }
            } header: {
                Label("英文音色", systemImage: "globe.americas.fill")
            } footer: {
                Text("适合英文书籍朗读，也可用于中英混读。")
            }
        }
        .listStyle(.insetGrouped)
    }

    private var chineseSystemVoices: [ChineseSystemVoice] {
        store.systemVoiceOptions.map { option in
            ChineseSystemVoice(option: option)
        }
    }
}

private struct ChineseSystemVoice: Identifiable {
    var option: SystemSpeechVoiceOption

    var id: String {
        option.id
    }

    var title: String {
        switch option.language {
        case "zh-CN":
            "大陆中文 · \(option.name)"
        case "zh-TW":
            "台湾中文 · \(option.name)"
        case "zh-HK":
            "香港中文 · \(option.name)"
        default:
            "\(option.language) · \(option.name)"
        }
    }

    var usesMaleSlot: Bool {
        option.genderLabel == "男声"
    }
}

private struct SystemVoiceDownloadHint: View {
    let rescanAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("没有扫描到可用的中文系统声音", systemImage: "arrow.down.circle")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(RCColor.fgPrimary)

            Text("请先把系统高质量声音下载下来：")
                .font(.rcCaption)
                .foregroundStyle(RCColor.fgSecondary)

            Text("设置 → 辅助功能 → 朗读内容 → 声音 → 中文")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(RCColor.fgPrimary)
                .lineLimit(nil)

            Button("下载后重新扫描") {
                rescanAction()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Tab Enum

private enum ResourceTab: String, CaseIterable, Identifiable {
    case documents
    case voices

    var id: String { rawValue }

    var label: String {
        switch self {
        case .documents: "文档"
        case .voices: "音色"
        }
    }
}

// MARK: - Resource Document Row

private struct ResourceDocumentRow: View {
    let document: ReadableDocument
    let isSelected: Bool
    var showProgress = true

    var body: some View {
        HStack(spacing: RCSpacing.m) {
            Image(systemName: document.format.iconName)
                .foregroundStyle(RCColor.accent)
                .font(.system(size: 22))
                .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 3) {
                Text(document.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(RCColor.fgPrimary)
                    .lineLimit(1)

                if showProgress {
                    ProgressView(value: document.readingProgress)
                        .tint(RCColor.accent)
                }
            }

            Spacer()

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(RCColor.accent)
                    .font(.system(size: 18))
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Built-in Voice Row

private struct BuiltInVoiceRow: View {
    let profile: VoiceProfile
    let isSelected: Bool
    let showsPreview: Bool
    let selectAction: () -> Void
    let previewAction: () -> Void
    let stopPreviewAction: () -> Void

    private var isFemale: Bool {
        profile.modelVersion.contains("zf_") || profile.modelVersion.contains("af_") || profile.modelVersion.contains("bf_")
    }

    private var speakerCode: String {
        // Extract code like "zf_xiaobei" from "kokoro-v1.1-zf_xiaobei"
        profile.modelVersion.replacingOccurrences(of: "kokoro-v1.1-", with: "")
    }

    var body: some View {
        HStack(spacing: RCSpacing.m) {
            Button(action: selectAction) {
                HStack(spacing: RCSpacing.m) {
                    Image(systemName: isFemale ? "person.crop.circle.fill" : "person.crop.circle")
                        .font(.system(size: 28))
                        .foregroundStyle(isSelected ? RCColor.accent : RCColor.fgSecondary)
                        .frame(width: 36, height: 36)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(profile.name)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(RCColor.fgPrimary)

                            Text("Kokoro")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(RCColor.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(RCColor.accentMuted, in: Capsule())
                        }

                        Text(speakerCode)
                            .font(.rcCaption)
                            .foregroundStyle(RCColor.fgSecondary)
                    }

                    Spacer()

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(RCColor.accent)
                            .font(.system(size: 20))
                    } else {
                        Circle()
                            .strokeBorder(RCColor.fgTertiary, lineWidth: 1.5)
                            .frame(width: 20, height: 20)
                    }
                }
            }
            .buttonStyle(.plain)

            if showsPreview {
                HStack(spacing: 2) {
                    Button(action: previewAction) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(RCColor.accent)
                            .frame(width: 32, height: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("试听\(profile.name)")

                    Button(action: stopPreviewAction) {
                        Image(systemName: "stop.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(RCColor.fgSecondary)
                            .frame(width: 32, height: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("停止试听\(profile.name)")
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct SystemVoiceRow: View {
    let title: String
    let option: SystemSpeechVoiceOption
    let isSelected: Bool
    let selectAction: () -> Void
    let previewAction: () -> Void
    let stopPreviewAction: () -> Void

    var body: some View {
        HStack(spacing: RCSpacing.m) {
            Button(action: selectAction) {
                HStack(spacing: RCSpacing.m) {
                    Image(systemName: option.genderLabel == "女声" ? "person.crop.circle.fill" : "person.crop.circle")
                        .font(.system(size: 28))
                        .foregroundStyle(isSelected ? RCColor.accent : RCColor.fgSecondary)
                        .frame(width: 36, height: 36)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(title)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(RCColor.fgPrimary)

                            Text("iOS")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(RCColor.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(RCColor.accentMuted, in: Capsule())
                        }

                        Text("\(option.name) · \(option.detail)")
                            .font(.rcCaption)
                            .foregroundStyle(RCColor.fgSecondary)
                    }

                    Spacer()

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(RCColor.accent)
                            .font(.system(size: 20))
                    } else {
                        Circle()
                            .strokeBorder(RCColor.fgTertiary, lineWidth: 1.5)
                            .frame(width: 20, height: 20)
                    }
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 2) {
                Button(action: previewAction) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(RCColor.accent)
                        .frame(width: 32, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("试听\(title)")

                Button(action: stopPreviewAction) {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(RCColor.fgSecondary)
                        .frame(width: 32, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("停止试听\(title)")
            }
        }
        .padding(.vertical, 4)
    }
}
