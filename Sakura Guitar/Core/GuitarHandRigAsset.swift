import Foundation

struct RigGuitarString: Codable, Equatable {
    let string: Int
    let isBass: Bool
    let radius: Float
    let headstockPoint: [Float]
    let nutPoint: [Float]
    let bridgePoint: [Float]
}

struct RigStaticMesh: Codable, Equatable {
    let name: String
    let material: String
    let positions: [Float]
    let normals: [Float]
    let indices: [Int32]
}

struct RigPickMesh: Codable, Equatable {
    let name: String
    let material: String
    let pivot: [Float]
    let positions: [Float]
    let normals: [Float]
    let indices: [Int32]
}

struct RigBoneDef: Codable, Equatable {
    let index: Int
    let name: String
    let fingerGroup: Int
    let parentIndex: Int
    let length: Float
    let restLocalPosition: [Float]
    let restLocalOrientation: [Float]
    let inverseBindColumnMajor: [Float]
}

struct RigSubmesh: Codable, Equatable {
    let material: String
    let indices: [Int32]
}

struct RigSkinnedHandMesh: Codable, Equatable {
    let vertexCount: Int
    let positions: [Float]
    let normals: [Float]
    let boneIndices: [UInt16]
    let boneWeights: [Float]
    let submeshes: [RigSubmesh]
}

struct RigFingerTarget: Codable, Equatable {
    let string: Int
    let fret: Int
    let worldPoint: [Float]
}

struct RigPoseSnapshot: Codable, Equatable {
    let armaturePosition: [Float]
    let armatureOrientation: [Float]
    let pressedBoneOrientations: [[Float]]
    let hoverBoneOrientations: [[Float]]
    let fingerTargets: [String: RigFingerTarget]

    func resolving(with bones: [RigBoneDef], pressedFingers: Set<Int>) -> ResolvedRigBonePose {
        var combined: [[Float]] = []
        combined.reserveCapacity(bones.count)
        for bone in bones {
            let idx = bone.index
            let usePressed = bone.fingerGroup == 0 || pressedFingers.contains(bone.fingerGroup)
            let source = usePressed ? pressedBoneOrientations : hoverBoneOrientations
            if idx >= 0 && idx < source.count {
                combined.append(source[idx])
            } else {
                combined.append(bone.restLocalOrientation)
            }
        }
        var targetsByFinger: [Int: RigFingerTarget] = [:]
        for (rawKey, target) in fingerTargets {
            if let finger = Int(rawKey) {
                targetsByFinger[finger] = target
            }
        }
        return ResolvedRigBonePose(
            armaturePosition: armaturePosition,
            armatureOrientation: armatureOrientation,
            boneOrientations: combined,
            fingerTargets: targetsByFinger
        )
    }
}

struct ResolvedRigBonePose: Equatable {
    let armaturePosition: [Float]
    let armatureOrientation: [Float]
    let boneOrientations: [[Float]]
    let fingerTargets: [Int: RigFingerTarget]
}

struct GuitarHandRigAsset: Codable, Equatable {
    let schemaVersion: Int
    let fretXs: [Float]
    let strings: [RigGuitarString]
    let stageMeshes: [RigStaticMesh]
    let pickMesh: RigPickMesh
    let bones: [RigBoneDef]
    let handMesh: RigSkinnedHandMesh
    let chordPoses: [String: RigPoseSnapshot]
    let gripPoses: [String: RigPoseSnapshot]

    private static let lock = NSLock()
    private static var cached: GuitarHandRigAsset?

    static func bundled() -> GuitarHandRigAsset? {
        lock.lock()
        if let existing = cached {
            lock.unlock()
            return existing
        }
        lock.unlock()

        guard let loaded = try? load() else {
            return nil
        }

        lock.lock()
        if cached == nil {
            cached = loaded
        }
        let result = cached
        lock.unlock()
        return result
    }

    static func load() throws -> GuitarHandRigAsset {
        guard let url = resolveResourceURL() else {
            throw CocoaError(.fileNoSuchFile)
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(GuitarHandRigAsset.self, from: data)
    }

    private static func resolveResourceURL() -> URL? {
        if let bundleURL = Bundle.main.url(forResource: "guitar-hand-rig", withExtension: "json") {
            return bundleURL
        }
        let fm = FileManager.default
        let cwdCandidate = URL(fileURLWithPath: fm.currentDirectoryPath)
            .appendingPathComponent("Sakura Guitar/Resources/guitar-hand-rig.json")
        if fm.fileExists(atPath: cwdCandidate.path) {
            return cwdCandidate
        }
        let fileDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let oneUpCandidate = fileDir
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/guitar-hand-rig.json")
        if fm.fileExists(atPath: oneUpCandidate.path) {
            return oneUpCandidate
        }
        let twoUpCandidate = fileDir
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/guitar-hand-rig.json")
        if fm.fileExists(atPath: twoUpCandidate.path) {
            return twoUpCandidate
        }
        return nil
    }
}
