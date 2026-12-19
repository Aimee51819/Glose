import Foundation
import MLX

/// Glose hooks into the MLX runtime.
public enum CohereMLXRuntime {
    /// Bounds MLX's spare-buffer cache (the weights and live arrays are not affected).
    public static func limitCache(bytes: Int) { MLX.Memory.cacheLimit = bytes }

    /// Drops cached buffers (after unloading a model).
    public static func clearCache() { MLX.Memory.clearCache() }

    /// Bytes currently held by MLX arrays on the GPU.
    public static var activeMemory: Int { MLX.Memory.activeMemory }
}
