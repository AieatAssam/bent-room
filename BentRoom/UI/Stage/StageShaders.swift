#if canImport(Metal)

/// The shader source for `StageRenderer`, compiled at run time as `MetalShaders` is.
///
/// Every colour leaves a fragment shader linear, because the stage's targets are sRGB formats
/// and the hardware encodes them on write. Blending is therefore linear too.
enum StageShaders {
    static let source = #"""
    #include <metal_stdlib>
    using namespace metal;

    /// One triangle that covers the whole target: (-1,-1), (3,-1) and (-1,3) in clip space.
    vertex float4 fullscreenVertex(uint vertexID [[vertex_id]]) {
        float2 corner = float2((vertexID << 1) & 2, vertexID & 2);
        return float4(corner * 2.0 - 1.0, 0.0, 1.0);
    }

    struct BackdropUniforms {
        float4 size;     // xy: target size in pixels, z: 1 when the image is mirrored
        float4 linear;   // image = (x: a * v.x + y * v.y, z: ...); see StageRenderer for the packing
        float4 offset;   // xy: translation of the inverse display transform
    };

    /// ARKit's bi-planar full-range YCbCr (BT.601) to sRGB, then to linear light.
    fragment float4 cameraBackdrop(float4 position [[position]],
                                   constant BackdropUniforms &u [[buffer(0)]],
                                   texture2d<float> luma [[texture(0)]],
                                   texture2d<float> chroma [[texture(1)]],
                                   sampler imageSampler [[sampler(0)]]) {
        float2 view = position.xy / u.size.xy;
        if (u.size.z > 0.5) {
            view.x = 1.0 - view.x;
        }
        // The inverse of the display transform, which maps image coordinates to view coordinates.
        float2 image = float2(u.linear.x * view.x + u.linear.y * view.y + u.offset.x,
                              u.linear.z * view.x + u.linear.w * view.y + u.offset.y);
        float y = luma.sample(imageSampler, image).r;
        float2 cbcr = chroma.sample(imageSampler, image).rg - 0.5;
        float3 srgb = clamp(float3(y + 1.402 * cbcr.y,
                                   y - 0.344136 * cbcr.x - 0.714136 * cbcr.y,
                                   y + 1.772 * cbcr.x), 0.0, 1.0);
        float3 linear = select(srgb / 12.92, pow((srgb + 0.055) / 1.055, 2.4), srgb > 0.04045);
        return float4(linear, 1.0);
    }

    fragment float4 plainBackdrop(constant float3 &colour [[buffer(0)]]) {
        return float4(colour, 1.0);
    }

    /// Floor grid strips: world points on the floor, drawn with the camera's view and projection.
    vertex float4 gridVertex(uint vertexID [[vertex_id]],
                             constant float4 *points [[buffer(0)]],
                             constant float4x4 &viewProjection [[buffer(1)]]) {
        return viewProjection * float4(points[vertexID].xyz, 1.0);
    }

    fragment float4 gridFragment(constant float4 &colour [[buffer(0)]]) {
        return colour;
    }

    struct OverlayUniforms {
        float4 rect;     // x, y, width, height of the overlay, in target pixels
        float4 shape;    // x: corner radius in pixels, y: opacity
    };

    /// A texture drawn inside a rounded rectangle, at the given opacity. The texture spans the rectangle.
    fragment float4 overlayFragment(float4 position [[position]],
                                    constant OverlayUniforms &u [[buffer(0)]],
                                    texture2d<float> source [[texture(0)]],
                                    sampler sourceSampler [[sampler(0)]]) {
        float2 p = position.xy;
        float2 halfSize = u.rect.zw * 0.5;
        float2 q = abs(p - (u.rect.xy + halfSize)) - (halfSize - u.shape.x);
        float distance = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - u.shape.x;
        float coverage = clamp(0.5 - distance, 0.0, 1.0);
        float4 colour = source.sample(sourceSampler, (p - u.rect.xy) / u.rect.zw);
        return float4(colour.rgb, coverage * u.shape.y);
    }
    """#
}

#endif
