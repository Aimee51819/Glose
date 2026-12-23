import CoreML
import Foundation

final class SpeechActivity: @unchecked Sendable {
    private let model: MLModel
    private var hidden = MLMultiArray(MLShapedArray<Float>(repeating: 0, shape: [1, 128]))
    private var cell = MLMultiArray(MLShapedArray<Float>(repeating: 0, shape: [1, 128]))
    private var samples = [Float](repeating: 0, count: 64)
    private var speaking = false
    private var scores: [Float] = []

    func takeScores() -> [Float] {
        defer { scores.removeAll(keepingCapacity: true) }
        return scores
    }

    init() throws {
        model = try Self.sharedModel()
    }

    private static let lock = NSLock()
    private static var loaded: MLModel?

    private static func sharedModel() throws -> MLModel {
        lock.lock()
        defer { lock.unlock() }
        if let loaded { return loaded }
        guard let url = Bundle.module.url(forResource: "silero-vad-unified-v6.0.0", withExtension: "mlmodelc", subdirectory: "Speech")
                ?? Bundle.module.url(forResource: "silero-vad-unified-v6.0.0", withExtension: "mlmodelc")
        else { throw Failure("Silero VAD") }
        let config = MLModelConfiguration()
        config.computeUnits = .cpuOnly
        let model = try MLModel(contentsOf: url, configuration: config)
        loaded = model
        return model
    }

    static func preload() {
        DispatchQueue.global(qos: .userInitiated).async { _ = try? sharedModel() }
    }

    func containsSpeech(_ data: Data) throws -> Bool {
        data.withUnsafeBytes { bytes in
            samples.append(contentsOf: bytes.bindMemory(to: Int16.self).lazy.map { Float($0) / 32768 })
        }
        guard samples.count >= 576 else { return speaking }
        var offset = 0, voiced = false
        while samples.count - offset >= 576 {
            let input = MLShapedArray<Float>(scalars: samples[offset..<(offset + 576)], shape: [1, 576])
            let features = try MLDictionaryFeatureProvider(dictionary: [
                "audio_input": MLMultiArray(input), "hidden_state": hidden, "cell_state": cell,
            ])
            let output = try model.prediction(from: features)
            guard let score = output.featureValue(for: "vad_output")?.multiArrayValue?[0].floatValue,
                  score.isFinite,
                  let nextHidden = output.featureValue(for: "new_hidden_state")?.multiArrayValue,
                  let nextCell = output.featureValue(for: "new_cell_state")?.multiArrayValue
            else { throw Failure("Silero VAD") }
            scores.append(score)
            hidden = nextHidden
            cell = nextCell
            speaking = score >= (speaking ? 0.35 : 0.5)
            voiced = voiced || speaking
            offset += 512
        }
        samples.removeFirst(offset)
        return voiced
    }
}
