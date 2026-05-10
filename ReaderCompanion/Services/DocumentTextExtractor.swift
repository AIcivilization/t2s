import Foundation
import UniformTypeIdentifiers

#if canImport(PDFKit)
import PDFKit
#endif

#if canImport(UIKit)
import UIKit
#endif

#if canImport(ZIPFoundation)
import ZIPFoundation
#endif

struct DocumentTextExtractor {
    func extractDocument(from sourceURL: URL) async throws -> ReadableDocument {
        let didAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let format = detectFormat(for: sourceURL)
        let text: String
        let ocrStatus: OCRStatus

        switch format {
        case .pdf:
            let result = try await extractPDFText(from: sourceURL)
            text = result.text
            ocrStatus = result.usedOCR ? .completed : .notNeeded
        case .text, .markdown:
            text = try String(contentsOf: sourceURL, encoding: .utf8)
            ocrStatus = .notNeeded
        case .rtf:
            text = try extractAttributedText(from: sourceURL, documentType: .rtf)
            ocrStatus = .notNeeded
        case .html:
            text = try extractAttributedText(from: sourceURL, documentType: .html)
            ocrStatus = .notNeeded
        case .image:
            text = try await extractImageText(from: sourceURL)
            ocrStatus = .completed
        case .epub:
            text = try extractEPUBPlaceholder(from: sourceURL)
            ocrStatus = .notNeeded
        case .unknown:
            throw ImportPipelineError.unsupportedFormat(sourceURL.pathExtension)
        }

        let cleaned = clean(text)
        guard !cleaned.isEmpty else { throw ImportPipelineError.emptyText }

        return ReadableDocument(
            id: UUID(),
            title: sourceURL.deletingPathExtension().lastPathComponent,
            format: format,
            originalFileName: sourceURL.lastPathComponent,
            extractedText: cleaned,
            ocrStatus: ocrStatus,
            readingProgress: 0,
            importedAt: Date()
        )
    }

    private func detectFormat(for url: URL) -> ReadableDocumentFormat {
        let ext = url.pathExtension.lowercased()
        if ["jpg", "jpeg", "png", "heic", "webp", "tiff"].contains(ext) { return .image }
        if ext == "pdf" { return .pdf }
        if ext == "txt" { return .text }
        if ["md", "markdown"].contains(ext) { return .markdown }
        if ext == "rtf" { return .rtf }
        if ["html", "htm"].contains(ext) { return .html }
        if ext == "epub" { return .epub }
        return .unknown
    }

    private func clean(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\u{0000}", with: "")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .reduce(into: [String]()) { lines, line in
                if line.isEmpty {
                    if lines.last?.isEmpty == false { lines.append("") }
                } else {
                    lines.append(line)
                }
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func extractPDFText(from url: URL) async throws -> (text: String, usedOCR: Bool) {
        #if canImport(PDFKit) && canImport(UIKit)
        guard let document = PDFDocument(url: url) else {
            throw ImportPipelineError.extractionFailed("The PDF could not be opened.")
        }

        var pages: [String] = []
        for index in 0..<document.pageCount {
            if let text = document.page(at: index)?.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pages.append(text)
            }
        }

        if !pages.isEmpty {
            return (pages.joined(separator: "\n\n"), false)
        }

        let ocr = OCRService()
        var ocrPages: [String] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            let image = render(page: page)
            let text = try await ocr.recognizeText(in: image)
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ocrPages.append(text)
            }
        }
        return (ocrPages.joined(separator: "\n\n"), true)
        #else
        throw ImportPipelineError.extractionFailed("PDF extraction is available in the iOS app target.")
        #endif
    }

    private func extractAttributedText(from url: URL, documentType: NSAttributedString.DocumentType) throws -> String {
        let attributed = try NSAttributedString(
            url: url,
            options: [.documentType: documentType],
            documentAttributes: nil
        )
        return attributed.string
    }

    private func extractImageText(from url: URL) async throws -> String {
        #if canImport(UIKit) && canImport(Vision)
        guard let image = UIImage(contentsOfFile: url.path) else {
            throw ImportPipelineError.extractionFailed("The image could not be opened.")
        }
        return try await OCRService().recognizeText(in: image)
        #else
        throw ImportPipelineError.extractionFailed("OCR is available in the iOS app target.")
        #endif
    }

    private func extractEPUBPlaceholder(from url: URL) throws -> String {
        #if canImport(ZIPFoundation)
        guard let archive = Archive(url: url, accessMode: .read) else {
            throw ImportPipelineError.extractionFailed("The EPUB archive could not be opened.")
        }

        let contentEntries = archive
            .filter { entry in
                let path = entry.path.lowercased()
                return path.hasSuffix(".xhtml") || path.hasSuffix(".html") || path.hasSuffix(".htm")
            }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }

        var chapters: [String] = []
        for entry in contentEntries {
            var data = Data()
            _ = try archive.extract(entry) { chunk in
                data.append(chunk)
            }

            let html = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .isoLatin1)
                ?? ""
            let chapter = attributedText(fromHTML: html)
            if !chapter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                chapters.append(chapter)
            }
        }

        guard !chapters.isEmpty else {
            throw ImportPipelineError.emptyText
        }

        return chapters.joined(separator: "\n\n")
        #else
        throw ImportPipelineError.extractionFailed("EPUB extraction requires the ZIPFoundation Swift package.")
        #endif
    }

    private func attributedText(fromHTML html: String) -> String {
        guard let data = html.data(using: .utf8),
              let attributed = try? NSAttributedString(
                data: data,
                options: [
                    .documentType: NSAttributedString.DocumentType.html,
                    .characterEncoding: String.Encoding.utf8.rawValue
                ],
                documentAttributes: nil
              ) else {
            return html
                .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        }
        return attributed.string
    }

    #if canImport(PDFKit) && canImport(UIKit)
    private func render(page: PDFPage) -> UIImage {
        let bounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = 2
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)

        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            UIColor.white.set()
            context.fill(CGRect(origin: .zero, size: size))
            context.cgContext.saveGState()
            context.cgContext.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: context.cgContext)
            context.cgContext.restoreGState()
        }
    }
    #endif
}
