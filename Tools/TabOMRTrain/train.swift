import CreateML
import Foundation
import Combine
import CryptoKit

// swift Tools/TabOMRTrain/train.swift DATA ITERATIONS OUTPUT.mlmodel [SESSION_DIR] [--resume]
setbuf(stdout, nil)

let args = CommandLine.arguments.filter { $0 != "--resume" }
guard args.count >= 4, let iterations = Int(args[2]), iterations > 0 else {
    fatalError("Usage: train.swift DATA ITERATIONS OUTPUT.mlmodel [SESSION_DIR] [--resume]")
}
let data = URL(fileURLWithPath: args[1]).standardizedFileURL
let output = URL(fileURLWithPath: args[3]).standardizedFileURL
let fm = FileManager.default
guard !fm.fileExists(atPath: output.path) else {
    fatalError("Output model already exists; choose a new path.")
}
try fm.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)

let train = MLObjectDetector.DataSource.directoryWithImagesAndJsonAnnotation(at: data.appendingPathComponent("train"))
let validation = MLObjectDetector.DataSource.directoryWithImagesAndJsonAnnotation(at: data.appendingPathComponent("validation"))
let parameters = MLObjectDetector.ModelParameters(validation: .dataSource(validation), batchSize: 16, maxIterations: iterations)
let start = Date()
let detector: MLObjectDetector

if args.count > 4 {
    let sessionURL = URL(fileURLWithPath: args[4]).standardizedFileURL
    let sessionParameters = MLTrainingSessionParameters(
        sessionDirectory: sessionURL,
        reportInterval: 25,
        checkpointInterval: 250,
        iterations: iterations
    )
    let job: MLJob<MLObjectDetector>
    if CommandLine.arguments.contains("--resume") {
        job = try MLObjectDetector.resume(MLObjectDetector.restoreTrainingSession(sessionParameters: sessionParameters))
    } else {
        guard !fm.fileExists(atPath: sessionURL.path) else {
            fatalError("Session directory already exists; use --resume or a fresh directory.")
        }
        job = try MLObjectDetector.train(
            trainingData: train,
            annotationType: .boundingBox(units: .pixel, origin: .topLeft, anchor: .center),
            parameters: parameters,
            sessionParameters: sessionParameters
        )
    }
    var completed = false
    var result: MLObjectDetector?
    var failure: Error?
    let checkpoints = job.checkpoints.receive(on: DispatchQueue.main).sink { checkpoint in
        print("CHECKPOINT phase=\(checkpoint.phase) iteration=\(checkpoint.iteration) \(checkpoint.url.path)")
        fflush(stdout)
    }
    let subscription = job.result.receive(on: DispatchQueue.main).sink(receiveCompletion: { completion in
        if case .failure(let error) = completion { failure = error }
        completed = true
    }, receiveValue: { result = $0 })
    while !completed { RunLoop.main.run(until: Date().addingTimeInterval(0.25)) }
    withExtendedLifetime((job, checkpoints, subscription)) {}
    if let failure { throw failure }
    guard let result else { fatalError("Training finished without a model result.") }
    detector = result
} else {
    detector = try MLObjectDetector(
        trainingData: train,
        parameters: parameters,
        annotationType: .boundingBox(units: .pixel, origin: .topLeft, anchor: .center)
    )
}

let elapsed = Date().timeIntervalSince(start)
func metrics(_ value: MLObjectDetectorMetrics) -> [String: Any] {
    [
        "valid": value.isValid,
        "mAP50": value.meanAveragePrecision.IoU50,
        "mAP50_95": value.meanAveragePrecision.variedIoU,
        "AP50": value.averagePrecision.IoU50,
        "AP50_95": value.averagePrecision.variedIoU,
    ]
}
print(String(format: "Training finished in %.0f s", elapsed))
print("Train:", detector.trainingMetrics)
print("Validation:", detector.validationMetrics)

let temporary = output.deletingPathExtension().appendingPathExtension("partial.mlmodel")
try detector.write(
    to: temporary,
    metadata: MLModelMetadata(
        author: "Sakura Guitar",
        shortDescription: "Guitar TAB fret digit detector (f0..f24, x)",
        version: "1.0"
    )
)
try fm.moveItem(at: temporary, to: output)
let sha = SHA256.hash(data: try Data(contentsOf: output)).map { String(format: "%02x", $0) }.joined()
var report: [String: Any] = [
    "iterations": iterations,
    "elapsedSeconds": elapsed,
    "data": data.path,
    "model": output.path,
    "sha256": sha,
    "training": metrics(detector.trainingMetrics),
    "validation": metrics(detector.validationMetrics),
]
if let manifest = try? Data(contentsOf: data.appendingPathComponent("dataset.json")),
   let metadata = try? JSONSerialization.jsonObject(with: manifest) {
    report["dataset"] = metadata
}
try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
    .write(to: output.deletingPathExtension().appendingPathExtension("metrics.json"), options: .atomic)
print("Saved", output.path, "SHA256", sha)
