import Foundation
import Observation
import UIKit

struct ImportedOverlayBox: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let pageIndex: Int
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let label: String
    let confidence: Float
    let startTick: Int

    init(
        id: UUID = UUID(),
        pageIndex: Int,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        label: String,
        confidence: Float,
        startTick: Int
    ) {
        self.id = id
        self.pageIndex = pageIndex
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.label = label
        self.confidence = confidence
        self.startTick = startTick
    }
}

struct ImportedTabRecord: Codable, Identifiable, Equatable {
    let id: UUID
    var lesson: GuitarLesson
    let createdAt: Date
    let sourceKind: String // "tab" | "sheet"
    var warnings: [String]
    var overlayBoxes: [ImportedOverlayBox]
    var pageImageNames: [String]
    var pageSizes: [[Int]] // [width, height]
}

@MainActor
@Observable
final class ImportedTabStore {
    private(set) var records: [ImportedTabRecord] = []

    private let folderURL: URL
    private let indexURL: URL

    init(directory: URL? = nil) {
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("SakuraGuitar/ImportedTabs", isDirectory: true)
        self.folderURL = base
        self.indexURL = base.appendingPathComponent("records.json")
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        load()
    }

    func record(for uuid: UUID) -> ImportedTabRecord? {
        records.first { $0.id == uuid }
    }

    func lesson(for lessonID: String) -> GuitarLesson? {
        records.first { $0.lesson.id == lessonID }?.lesson
    }

    func save(
        lesson: GuitarLesson,
        sourceKind: String,
        warnings: [String],
        overlayBoxes: [ImportedOverlayBox],
        pageImages: [UIImage]
    ) -> ImportedTabRecord {
        let entryID = UUID()
        var names: [String] = []
        var sizes: [[Int]] = []
        for (idx, img) in pageImages.enumerated() {
            let name = "\(entryID.uuidString)_\(idx).jpg"
            let url = folderURL.appendingPathComponent(name)
            if let data = img.jpegData(compressionQuality: 0.85) {
                try? data.write(to: url, options: .atomic)
                names.append(name)
                sizes.append([Int(img.size.width), Int(img.size.height)])
            }
        }
        let record = ImportedTabRecord(
            id: entryID,
            lesson: lesson,
            createdAt: Date(),
            sourceKind: sourceKind,
            warnings: warnings,
            overlayBoxes: overlayBoxes,
            pageImageNames: names,
            pageSizes: sizes
        )
        records.insert(record, at: 0)
        persist()
        return record
    }

    func update(record: ImportedTabRecord) {
        if let idx = records.firstIndex(where: { $0.id == record.id }) {
            records[idx] = record
        } else {
            records.insert(record, at: 0)
        }
        persist()
    }

    func delete(id: UUID) {
        if let idx = records.firstIndex(where: { $0.id == id }) {
            for name in records[idx].pageImageNames {
                try? FileManager.default.removeItem(at: folderURL.appendingPathComponent(name))
            }
            records.remove(at: idx)
            persist()
        }
    }

    func images(for record: ImportedTabRecord) -> [UIImage] {
        record.pageImageNames.compactMap { name in
            let url = folderURL.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: url) else { return nil }
            return UIImage(data: data)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([ImportedTabRecord].self, from: data) else {
            records = []
            return
        }
        records = decoded
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}
