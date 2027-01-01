#if canImport(Metal)

/// The shader source for `MetalRenderer`. It is compiled at run time with `makeLibrary(source:)`,
/// because `swift build` does not compile .metal files, so one source serves the app and the tests.
enum MetalShaders {
    /// Vertex and fragment functions. Colours leave the fragment shader linear: the render target
    /// is an sRGB format, so the hardware encodes them, as the reference caster does by hand.
    static let source = #"""
    #include <metal_stdlib>
    using namespace metal;

    struct FrameUniforms {
        float4x4 view;
        float4x4 projection;
        float4 eye;        // xyz, scene coordinates
        float4 fogColour;  // xyz, linear
        float4 fogRange;   // x: fog starts, y: fog is solid
    };

    struct ItemUniforms {
        float4x4 model;
        float4 clipA;      // xyz: inward normal of the first wedge plane, w: its offset
        float4 clipB;      // the same for the second plane
    };

    struct PaletteUniforms {
        float4 colours[14];   // one per Material, linear RGB in xyz
    };

    struct VertexIn {
        float4 positionAndLight [[attribute(0)]];
        uint material [[attribute(1)]];
    };

    struct VertexOut {
        float4 position [[position]];
        float3 world [[user(world)]];
        float light [[user(light)]];
        uint material [[user(material), flat]];
        float clip [[clip_distance]] [2];
    };

    // Centroid interpolation keeps the values inside the triangle at a card edge, where the pixel
    // centre can lie outside it. At 1x the centroid is the pixel centre, so nothing changes there.
    struct FragmentIn {
        float4 position [[position]];
        float3 world [[user(world), centroid_perspective]];
        float light [[user(light), centroid_perspective]];
        uint material [[user(material), flat]];
    };

    vertex VertexOut vertexMain(VertexIn in [[stage_in]],
                                constant FrameUniforms &frame [[buffer(1)]],
                                constant ItemUniforms &item [[buffer(2)]]) {
        float4 world = item.model * float4(in.positionAndLight.xyz, 1.0);
        VertexOut out;
        out.position = frame.projection * frame.view * world;
        out.world = world.xyz;
        out.light = in.positionAndLight.w;
        out.material = in.material;
        // A wedge plane keeps the points where dot(normal, world - eye) >= 0.
        float3 fromEye = world.xyz - frame.eye.xyz;
        out.clip[0] = dot(item.clipA.xyz, fromEye) + item.clipA.w;
        out.clip[1] = dot(item.clipB.xyz, fromEye) + item.clipB.w;
        return out;
    }

    fragment float4 fragmentMain(FragmentIn in [[stage_in]],
                                 constant FrameUniforms &frame [[buffer(0)]],
                                 constant PaletteUniforms &palette [[buffer(1)]]) {
        float3 lit = palette.colours[in.material].xyz * in.light;
        // Fog is by horizontal distance from the eye, as in Fog.amount.
        float planDistance = length(in.world.xz - frame.eye.xz);
        float amount = clamp((planDistance - frame.fogRange.x) / (frame.fogRange.y - frame.fogRange.x), 0.0, 1.0);
        return float4(mix(lit, frame.fogColour.xyz, amount), 1.0);
    }
    """#
}

#endif
