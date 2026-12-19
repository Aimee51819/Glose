// Vendored from soniqo/speech-swift (Apache-2.0, see LICENSE-speech-swift.txt), commit e2fbb6d,
// Sources/CohereTranscribeASR. Trimmed for Glose: no downloader / resampler / AudioCommon dependency.

import Foundation

public struct CohereMLXQuantization: Codable, Sendable, Equatable {
    public let bits: Int
    public let groupSize: Int
    public let mode: String?

    enum CodingKeys: String, CodingKey {
        case bits
        case groupSize = "group_size"
        case mode
    }

    public init(bits: Int, groupSize: Int, mode: String? = "affine") {
        self.bits = bits
        self.groupSize = groupSize
        self.mode = mode
    }
}

public enum CohereTranscribeError: Error, LocalizedError {
    case invalidQuantization(bits: Int, groupSize: Int)
    case missingTokenizerPrompt(String)
    case noWeights(URL)
    case incompatibleCheckpoint(String)

    public var errorDescription: String? {
        switch self {
        case .invalidQuantization(let bits, let groupSize):
            return "Unsupported Cohere MLX quantization: bits=\(bits), group_size=\(groupSize)."
        case .missingTokenizerPrompt(let language):
            return "Cohere tokenizer is missing prompt tokens for language \(language)."
        case .noWeights(let directory):
            return "No Cohere safetensors found in \(directory.path)."
        case .incompatibleCheckpoint(let reason):
            return "Incompatible Cohere checkpoint: \(reason)"
        }
    }
}

/// Helpers the V2 model shared with speech-swift's V1 model and tokenizer.
enum CohereMLXSupport {
    static let supportedQuantizationBits = Set([2, 3, 4, 5, 6, 8])

    static func validateQuantization(_ quantization: CohereMLXQuantization?) throws {
        guard let quantization else { return }
        guard supportedQuantizationBits.contains(quantization.bits), quantization.groupSize > 0 else {
            throw CohereTranscribeError.invalidQuantization(bits: quantization.bits, groupSize: quantization.groupSize)
        }
    }

    static func energyChunkRanges(
        audio: [Float],
        sampleRate: Int,
        maximumDuration: Double,
        boundaryContext: Double,
        energyWindowSamples: Int
    ) -> [Range<Int>] {
        let totalSamples = audio.count
        guard totalSamples > 0 else { return [0..<0] }
        let chunkSize = max(1, Int((maximumDuration * Double(sampleRate)).rounded()))
        let boundarySamples = max(1, Int((boundaryContext * Double(sampleRate)).rounded()))
        let energyWindow = max(1, energyWindowSamples)
        guard totalSamples > chunkSize else { return [0..<totalSamples] }

        var ranges: [Range<Int>] = []
        var start = 0
        while start < totalSamples {
            if start + chunkSize >= totalSamples {
                ranges.append(start..<totalSamples)
                break
            }
            let searchStart = max(start, start + chunkSize - boundarySamples)
            let searchEnd = min(start + chunkSize, totalSamples)
            let searchLength = searchEnd - searchStart
            var splitPoint = (searchStart + searchEnd) / 2
            if searchLength > energyWindow {
                let usableSamples = (searchLength / energyWindow) * energyWindow
                if usableSamples > 0 {
                    var quietestIndex = 0
                    var quietestEnergy = Float.greatestFiniteMagnitude
                    for windowIndex in 0..<(usableSamples / energyWindow) {
                        let windowStart = searchStart + windowIndex * energyWindow
                        var energy: Float = 0
                        for sample in audio[windowStart..<(windowStart + energyWindow)] {
                            energy += sample * sample
                        }
                        energy /= Float(energyWindow)
                        if energy < quietestEnergy {
                            quietestEnergy = energy
                            quietestIndex = windowIndex
                        }
                    }
                    splitPoint = searchStart + quietestIndex * energyWindow
                }
            }
            splitPoint = max(start + 1, min(splitPoint, totalSamples))
            ranges.append(start..<splitPoint)
            start = splitPoint
        }
        return ranges
    }

    static func languageCode(for language: String) -> String {
        let code = language.lowercased().split(separator: "-").first.map(String.init) ?? ""
        let aliases: [String: String] = [
            "english": "en", "french": "fr", "german": "de", "spanish": "es",
            "italian": "it", "portuguese": "pt", "dutch": "nl", "polish": "pl",
            "greek": "el", "arabic": "ar", "japanese": "ja", "chinese": "zh",
            "vietnamese": "vi", "korean": "ko",
        ]
        return aliases[code] ?? code
    }
}
