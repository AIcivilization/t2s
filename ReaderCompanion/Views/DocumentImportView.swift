import SwiftUI
import UniformTypeIdentifiers

struct DocumentImportView: View {
    @EnvironmentObject private var store: ReaderStore
    @State private var isImporterPresented = false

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
        NavigationStack {
            List {
                if store.documents.isEmpty {
                    emptySection
                } else {
                    if let recent = store.selectedDocument {
                        Section("最近在读") {
                            RecentDocumentRow(document: recent) {
                                store.selectDocument(recent)
                                store.play()
                            }
                        }
                    }

                    Section("全部文档") {
                        ForEach(store.documents) { document in
                            Button {
                                store.selectDocument(document)
                            } label: {
                                DocumentRow(document: document, isSelected: store.selectedDocument?.id == document.id)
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
            }
            .listStyle(.insetGrouped)
            .navigationTitle("文档")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isImporterPresented = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("导入文档")
                }
            }
            .fileImporter(
                isPresented: $isImporterPresented,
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
    }

    private var emptySection: some View {
        Section {
            ContentUnavailableView {
                Label("还没有文档", systemImage: "books.vertical")
            } description: {
                Text("导入 PDF、EPUB、图片或文本后即可朗读。")
            } actions: {
                Button("导入文档") {
                    isImporterPresented = true
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}

private struct RecentDocumentRow: View {
    let document: ReadableDocument
    let play: () -> Void

    var body: some View {
        HStack(spacing: RCSpacing.m) {
            VStack(alignment: .leading, spacing: RCSpacing.s) {
                Text(document.title)
                    .font(.rcHeadline)
                    .foregroundStyle(RCColor.fgPrimary)
                    .lineLimit(2)

                HStack(spacing: RCSpacing.s) {
                    Text(document.format.label.uppercased())
                    Text("·")
                    Text("\(document.wordCountEstimate) 字词")
                    Text("·")
                    Text("\(Int(document.readingProgress * 100))%")
                }
                .font(.rcCaption.monospacedDigit())
                .foregroundStyle(RCColor.fgSecondary)

                ProgressView(value: document.readingProgress)
                    .tint(RCColor.accent)
            }

            Spacer()

            Button(action: play) {
                Image(systemName: "play.fill")
                    .font(.title3.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.vertical, RCSpacing.s)
    }
}

struct DocumentRow: View {
    let document: ReadableDocument
    let isSelected: Bool

    var body: some View {
        HStack(spacing: RCSpacing.m) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: RCSpacing.s) {
                    Text(document.title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(isSelected ? RCColor.accent : RCColor.fgPrimary)
                        .lineLimit(1)

                    if isSelected {
                        Circle()
                            .foregroundStyle(RCColor.accent)
                            .frame(width: 7, height: 7)
                    }
                }

                HStack(spacing: RCSpacing.s) {
                    Text(document.format.label.uppercased())
                    Text("·")
                    Text("\(document.wordCountEstimate) 字词")
                    Text("·")
                    Text("\(Int(document.readingProgress * 100))%")
                    if document.ocrStatus == .completed {
                        Text("· OCR")
                    }
                }
                .font(.rcCaption.monospacedDigit())
                .foregroundStyle(RCColor.fgSecondary)
                .lineLimit(1)
            }

            Spacer()

            ProgressRing(progress: document.readingProgress)
                .frame(width: 18, height: 18)
        }
        .padding(.vertical, 6)
    }
}
