//
//  ShelfActions.swift
//  MyNotch
//
//  Ce qu'on peut faire d'un fichier de l'étagère. L'original n'est jamais modifié : chaque
//  résultat est un nouveau fichier, ajouté à l'étagère.
//

import AppKit
import Defaults
import SwiftUI
import UniformTypeIdentifiers
import os

@MainActor
enum ShelfAction: CaseIterable, Identifiable {
    case preview, share, zip, pdf, cutout, remove

    nonisolated var id: Self { self }

    var label: LocalizedStringKey {
        switch self {
        case .preview: return "Preview"
        case .share: return LocalizedStringKey(ShelfActions.shareProvider.id)
        case .zip: return "Compress"
        case .pdf: return "Make a PDF"
        case .cutout: return "Remove background"
        case .remove: return "Remove from the shelf"
        }
    }

    var icon: String {
        switch self {
        case .preview: return "eye.fill"
        case .share: return "square.and.arrow.up"
        case .zip: return "doc.zipper"
        case .pdf: return "doc.richtext.fill"
        case .cutout: return "person.and.background.dotted"
        case .remove: return "xmark"
        }
    }

    var color: Color {
        switch self {
        case .preview: return Color(rgb: 0x8DB8FF)
        case .share: return Color(rgb: 0x6FD3FF)
        case .zip: return Color(rgb: 0xFFC46B)
        case .pdf: return Color(rgb: 0xFF7F78)
        case .cutout: return Color(rgb: 0xC3A1FF)
        case .remove: return NotchTheme.secondary
        }
    }

    func accepts(_ item: ShelfItem) -> Bool {
        switch self {
        case .share, .remove: return true
        case .preview: return item.URL != nil
        case .zip: return item.fileURL != nil
        case .pdf, .cutout: return item.fileURL.map(DraggedFiles.isImage) ?? false
        }
    }
}

@MainActor
enum ShelfDestination: CaseIterable, Identifiable {
    case keep, share, zip, pdf

    nonisolated var id: Self { self }

    var label: LocalizedStringKey {
        switch self {
        case .keep: return "Keep"
        case .share: return ShelfAction.share.label
        case .zip: return ShelfAction.zip.label
        case .pdf: return ShelfAction.pdf.label
        }
    }

    var icon: String {
        switch self {
        case .keep: return "tray.and.arrow.down.fill"
        case .share: return ShelfAction.share.icon
        case .zip: return ShelfAction.zip.icon
        case .pdf: return ShelfAction.pdf.icon
        }
    }

    var color: Color {
        switch self {
        case .keep: return ShelfAction.preview.color
        case .share: return ShelfAction.share.color
        case .zip: return ShelfAction.zip.color
        case .pdf: return ShelfAction.pdf.color
        }
    }
}

/// Les fichiers en train d'être glissés, lus sans attendre qu'ils soient lâchés.
enum DraggedFiles {
    static func isImage(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false
    }

    static var areAllImages: Bool {
        let urls = NSPasteboard(name: .drag).readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return !urls.isEmpty && urls.allSatisfy(isImage)
    }
}

@MainActor
@Observable
final class ShelfActions {
    static let shared = ShelfActions()

    enum Product { case zip, pdf, cutout }

    private(set) var isBusy = false
    /// Message montré à la place du compteur quand une action échoue.
    var problem: LocalizedStringKey?

    private let logger = Logger(subsystem: bundleIdentifier, category: "étagère")

    static var shareProvider: QuickShareProvider {
        QuickShareService.shared.availableProviders.first { $0.id == Defaults[.quickShareProvider] }
            ?? .defaultProvider
    }

    func receive(_ providers: [NSItemProvider], for destination: ShelfDestination, from view: NSView?) async {
        problem = nil
        let items = await ShelfDropService.items(from: providers)
        guard !items.isEmpty else {
            problem = "This could not be read"
            return
        }
        switch destination {
        case .keep: ShelfStateViewModel.shared.add(items)
        case .share: await share(items, from: view)
        case .zip: await make(.zip, from: items)
        case .pdf: await make(.pdf, from: items)
        }
    }

    func share(_ items: [ShelfItem], from view: NSView?) async {
        let shared: [Any] = items.compactMap { item in
            if case .text(let text) = item.kind { return text }
            return item.URL
        }
        guard !shared.isEmpty else {
            problem = "File not found"
            return
        }
        await QuickShareService.shared.shareFilesOrText(shared, using: Self.shareProvider, from: view)
    }

    func make(_ product: Product, from items: [ShelfItem]) async {
        let urls = items.compactMap(\.fileURL)
        guard !urls.isEmpty else {
            problem = "Only files can be used here"
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            let result = try await urls.accessSecurityScopedResources { try await Self.result(product, from: $0) }
            guard let result else { throw CocoaError(.fileWriteUnknown) }
            let bookmark = try Bookmark(url: result)
            ShelfStateViewModel.shared.add([ShelfItem(kind: .file(bookmark: bookmark.data), isTemporary: true)])
        } catch {
            logger.error("Action impossible : \(error.localizedDescription, privacy: .public)")
            problem = product == .cutout ? "No subject found in this image" : "This action failed"
        }
    }

    private static func result(_ product: Product, from urls: [URL]) async throws -> URL? {
        let name = urls[0].deletingPathExtension().lastPathComponent
        switch product {
        case .zip: return await TemporaryFileStorageService.shared.createZip(from: urls)
        case .pdf: return try await ImageProcessingService.shared.createPDF(from: urls, outputName: name)
        case .cutout: return try await ImageProcessingService.shared.removeBackground(from: urls[0])
        }
    }
}
