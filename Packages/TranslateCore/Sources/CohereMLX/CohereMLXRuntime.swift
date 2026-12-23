import Foundation
import MLX

public enum CohereMLXRuntime {
    public static func limitCache(bytes: Int) { MLX.Memory.cacheLimit = bytes }

    public static func clearCache() { MLX.Memory.clearCache() }

    public static var activeMemory: Int { MLX.Memory.activeMemory }
}
