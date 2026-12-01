import CreateML
import Foundation

// swift Tools/TabOMRTrain/export_checkpoint.swift SESSION_DIR ITERATION OUTPUT.mlmodel
let args = CommandLine.arguments
guard args.count == 4, let iteration = Int(args[2]) else {
    fatalError("Usage: export_checkpoint.swift SESSION_DIR ITERATION OUTPUT.mlmodel")
}
let sessionURL = URL(fileURLWithPath: args[1]).standardizedFileURL
let output = URL(fileURLWithPath: args[3]).standardizedFileURL
guard !FileManager.default.fileExists(atPath: output.path) else {
    fatalError("Output already exists.")
}
let session = try MLObjectDetector.restoreTrainingSession(
    sessionParameters: MLTrainingSessionParameters(sessionDirectory: sessionURL)
)
guard let checkpoint = session.checkpoints.first(where: { $0.iteration == iteration && $0.phase == .training }) else {
    fatalError("No training checkpoint at iteration \(iteration)")
}
let detector = try MLObjectDetector(checkpoint: checkpoint)
try detector.write(
    to: output,
    metadata: MLModelMetadata(
        author: "Sakura Guitar",
        shortDescription: "Guitar TAB fret digit detector checkpoint",
        version: "1.0-\(iteration)"
    )
)
print("Exported checkpoint", iteration, "->", output.path)
