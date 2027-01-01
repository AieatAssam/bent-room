#if canImport(Metal)

/// Why `MetalRenderer` could not draw. GPU work can fail at run time, so these are thrown
/// rather than trapped.
public enum MetalRendererError: Error, Equatable {
    /// The shader source did not compile, or a function it should contain is missing.
    case shaderCompilationFailed(String)
    /// A render pipeline state could not be created.
    case pipelineCreationFailed(String)
    /// A buffer, texture, command queue or encoder could not be created.
    case resourceCreationFailed(String)
    /// The GPU finished a command buffer with an error.
    case commandBufferFailed(String)
}

#endif
