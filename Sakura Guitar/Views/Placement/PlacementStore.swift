import Foundation

extension PlacementModel {
    static func bundled() -> PlacementModel? {
        guard let url = Bundle.main.url(forResource: "placement-model", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? PlacementModel.load(from: data)
    }
}

struct PlacementSnapshot: Codable, Equatable {
    let features: PlacementFeatures
    let level: Int
    let probabilities: [Double]
    let date: Date
}

enum PlacementHistoryStore {
    private struct Record: Codable {
        let features: [Double]
        let level: Int
        let date: Date
    }

    static var fileURL: URL? {
        let fm = FileManager.default
        guard let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return appSupport.appendingPathComponent("placement-results.jsonl")
    }

    static func append(features: PlacementFeatures, level: Int) {
        guard let url = fileURL else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let record = Record(features: features.vector, level: level, date: .now)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let lineData = try? encoder.encode(record),
              var line = String(data: lineData, encoding: .utf8) else { return }
        line.append("\n")
        if fm.fileExists(atPath: url.path) {
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: Data(line.utf8))
            }
        } else {
            try? Data(line.utf8).write(to: url, options: .atomic)
        }
    }

    static func loadLatest(from data: Data) -> PlacementSnapshot? {
        try? JSONDecoder().decode(PlacementSnapshot.self, from: data)
    }

    static func saveLatest(_ snapshot: PlacementSnapshot) -> Data {
        (try? JSONEncoder().encode(snapshot)) ?? Data()
    }
}
