#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// =========================================================================
// 1. CLASSIC LAURIER PRIMARY PALETTE SHADERS (PURPLE #330072 & GOLD #F2A900)
// =========================================================================

// 1. Domain Warp Liquid Silk
[[ stitchable ]] half4 laurierLiquidFlow(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 0.7;
    
    float2 p = (uv - 0.5) * 4.0;
    for (float i = 1.0; i < 4.0; i += 1.0) {
        p.x += 0.35 / i * sin(i * 2.8 * p.y + t + 0.4 * i);
        p.y += 0.35 / i * cos(i * 2.8 * p.x + t + 0.4 * i);
    }
    
    float wave = (sin(p.x * 2.2 + p.y * 2.2) + 1.0) * 0.5;
    
    half3 deepPurple = half3(0.10h, 0.00h, 0.24h);
    half3 laurierPurple = half3(0.20h, 0.00h, 0.45h);
    half3 laurierGold = half3(0.95h, 0.66h, 0.00h);
    half3 brightGold = half3(1.00h, 0.90h, 0.45h);
    
    half3 col = mix(deepPurple, laurierPurple, half(smoothstep(0.0, 0.45, wave)));
    col = mix(col, laurierGold, half(smoothstep(0.40, 0.75, wave)));
    col = mix(col, brightGold, half(smoothstep(0.72, 1.0, wave)));
    return half4(col, 1.0h);
}

// 2. Gyroid Chrome Topography
[[ stitchable ]] half4 laurierGyroidTopography(float2 position, half4 color, float2 size, float time) {
    float2 uv = (position / size - 0.5) * 6.0;
    float t = time * 0.5;
    
    float g = sin(uv.x + t) * cos(uv.y - t * 0.6) +
              sin(uv.y + t * 0.8) * cos(t * 0.5) +
              sin(t * 0.4) * cos(uv.x * 0.8);
    
    float edge = 1.0 - abs(g);
    float glow = smoothstep(0.4, 0.98, edge);
    
    half3 deep = half3(0.08h, 0.00h, 0.18h);
    half3 purple = half3(0.25h, 0.02h, 0.52h);
    half3 gold = half3(0.96h, 0.70h, 0.05h);
    half3 highlight = half3(1.0h, 0.96h, 0.75h);
    
    half3 col = mix(deep, purple, half(smoothstep(-1.0, 0.5, g)));
    col = mix(col, gold, half(glow * 0.85));
    col = mix(col, highlight, half(pow(glow, 4.0)));
    return half4(col, 1.0h);
}

// 3. Iridescent Plasma Caustics
[[ stitchable ]] half4 laurierPlasmaRipples(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 1.0;
    
    float v1 = sin(uv.x * 9.0 + t);
    float v2 = sin(uv.y * 9.0 + t * 0.85);
    float v3 = sin((uv.x + uv.y) * 7.5 + t * 1.15);
    float v4 = sin(length(uv - 0.5) * 13.0 - t * 1.4);
    
    float plasma = (v1 + v2 + v3 + v4) * 0.25 + 0.5;
    
    half3 deep = half3(0.09h, 0.00h, 0.20h);
    half3 purple = half3(0.20h, 0.00h, 0.45h);
    half3 gold = half3(0.95h, 0.66h, 0.00h);
    half3 shine = half3(1.0h, 0.88h, 0.40h);
    
    half3 col = mix(deep, purple, half(smoothstep(0.1, 0.5, plasma)));
    col = mix(col, gold, half(smoothstep(0.5, 0.85, plasma)));
    col = mix(col, shine, half(smoothstep(0.85, 1.0, plasma)));
    return half4(col, 1.0h);
}

// 4. Topographic Contour Isolines
[[ stitchable ]] half4 laurierContourIsolines(float2 position, half4 color, float2 size, float time) {
    float2 uv = (position / size - 0.5) * 4.5;
    float t = time * 0.4;
    
    float elevation = sin(uv.x * 1.5 + t) * cos(uv.y * 1.5 - t * 0.7) +
                      sin(length(uv) * 2.2 - t * 0.8) * 0.8;
                      
    float lines = fract(elevation * 4.0);
    float isoline = smoothstep(0.82, 0.95, lines) + (1.0 - smoothstep(0.0, 0.12, lines));
    
    half3 deepPurple = half3(0.10h, 0.00h, 0.22h);
    half3 richPurple = half3(0.24h, 0.02h, 0.48h);
    half3 gold = half3(0.98h, 0.72h, 0.02h);
    
    half3 col = mix(deepPurple, richPurple, half(elevation * 0.5 + 0.5));
    col = mix(col, gold, half(isoline * 0.9));
    return half4(col, 1.0h);
}

// 5. Volumetric Aurora Mist
[[ stitchable ]] half4 laurierAuroraMist(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 0.6;
    
    float wave1 = sin(uv.x * 5.5 + sin(uv.y * 3.0 + t) * 2.0);
    float wave2 = cos(uv.x * 7.5 - sin(uv.y * 3.8 - t * 1.1) * 2.2);
    float aurora = smoothstep(0.2, 0.8, (wave1 + wave2) * 0.5 + 0.5);
    
    half3 bg = mix(half3(0.07h, 0.00h, 0.18h), half3(0.19h, 0.00h, 0.43h), half(uv.y));
    half3 gold = half3(0.96h, 0.68h, 0.02h);
    half3 violet = half3(0.55h, 0.20h, 0.70h);
    
    half3 result = mix(bg, violet, half(aurora * 0.65));
    result = mix(result, gold, half(smoothstep(0.58, 0.95, aurora)));
    return half4(result, 1.0h);
}

// 6. Moire Interference Matrix
[[ stitchable ]] half4 laurierMoireMatrix(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 0.5;
    
    float2 c1 = float2(0.35 + 0.1 * sin(t), 0.5 + 0.1 * cos(t));
    float2 c2 = float2(0.65 - 0.1 * sin(t * 0.8), 0.5 - 0.1 * cos(t * 0.8));
    
    float r1 = sin(length(uv - c1) * 45.0);
    float r2 = sin(length(uv - c2) * 45.0);
    float moire = (r1 * r2 + 1.0) * 0.5;
    
    half3 dark = half3(0.08h, 0.00h, 0.20h);
    half3 purple = half3(0.22h, 0.01h, 0.46h);
    half3 gold = half3(0.96h, 0.70h, 0.06h);
    
    half3 col = mix(dark, purple, half(smoothstep(0.1, 0.6, moire)));
    col = mix(col, gold, half(smoothstep(0.65, 0.95, moire)));
    return half4(col, 1.0h);
}

// 7. Crystalline Voronoi Facets
[[ stitchable ]] half4 laurierVoronoiFacets(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size * 5.0;
    float t = time * 0.45;
    
    float2 g = floor(uv);
    float2 f = fract(uv);
    
    float minDist = 8.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            float2 neighbor = float2(float(x), float(y));
            float2 p = 0.5 + 0.35 * sin(float2(sin(dot(g + neighbor, float2(127.1, 311.7))),
                                               cos(dot(g + neighbor, float2(269.5, 183.3)))) * 43758.5453 + t);
            float dist = length(neighbor + p - f);
            minDist = min(minDist, dist);
        }
    }
    
    float facet = smoothstep(0.05, 0.75, minDist);
    float edge = 1.0 - smoothstep(0.0, 0.08, minDist);
    
    half3 deep = half3(0.12h, 0.01h, 0.26h);
    half3 purple = half3(0.28h, 0.04h, 0.56h);
    half3 gold = half3(0.98h, 0.74h, 0.08h);
    
    half3 col = mix(purple, deep, half(facet));
    col = mix(col, gold, half(edge * 0.95));
    return half4(col, 1.0h);
}

// 8. Reaction Diffusion Marble
[[ stitchable ]] half4 laurierReactionDiffusion(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 0.5;
    
    float n1 = sin(uv.x * 12.0 + t) + cos(uv.y * 12.0 - t);
    float n2 = sin((uv.x * 8.0 - uv.y * 8.0) + sin(t + uv.x * 4.0) * 2.0);
    float pattern = sin((n1 + n2) * 3.14159);
    
    float marble = smoothstep(-0.2, 0.6, pattern);
    
    half3 dark = half3(0.07h, 0.00h, 0.16h);
    half3 purple = half3(0.20h, 0.00h, 0.45h);
    half3 gold = half3(0.95h, 0.66h, 0.00h);
    half3 lightGold = half3(1.0h, 0.88h, 0.42h);
    
    half3 col = mix(dark, purple, half(smoothstep(0.0, 0.5, marble)));
    col = mix(col, gold, half(smoothstep(0.5, 0.88, marble)));
    col = mix(col, lightGold, half(smoothstep(0.88, 1.0, marble)));
    return half4(col, 1.0h);
}

// 9. Vortex Singularity Hypnotic
[[ stitchable ]] half4 laurierVortexSingularity(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 0.9;
    
    float2 center = float2(0.5, 0.5);
    float2 delta = uv - center;
    float dist = length(delta);
    float angle = atan2(delta.y, delta.x);
    
    float spiral = sin(dist * 18.0 - t * 3.0 + angle * 4.0);
    float ring = (spiral + 1.0) * 0.5;
    float core = 1.0 - smoothstep(0.0, 0.25, dist);
    
    half3 deep = half3(0.05h, 0.00h, 0.12h);
    half3 purple = half3(0.24h, 0.02h, 0.49h);
    half3 gold = half3(0.98h, 0.70h, 0.00h);
    half3 coreGold = half3(1.00h, 0.92h, 0.60h);
    
    half3 col = mix(deep, purple, half(ring));
    col = mix(col, gold, half(smoothstep(0.6, 0.95, ring)));
    col = mix(col, coreGold, half(core));
    return half4(col, 1.0h);
}

// 10. Halftone Quantum Wavefield
[[ stitchable ]] half4 laurierHalftoneQuantum(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 0.8;
    
    float2 gridUV = uv * 32.0;
    float2 cellUV = fract(gridUV) - 0.5;
    
    float wave = (sin(uv.x * 8.0 + t) * cos(uv.y * 8.0 - t * 0.7) + 1.0) * 0.5;
    float radius = wave * 0.42;
    float dot = 1.0 - smoothstep(radius - 0.06, radius + 0.06, length(cellUV));
    
    half3 deepPurple = half3(0.12h, 0.01h, 0.26h);
    half3 gold = half3(0.96h, 0.68h, 0.00h);
    half3 brightGold = half3(1.00h, 0.90h, 0.45h);
    
    half3 col = mix(deepPurple, gold, half(dot * wave));
    col = mix(col, brightGold, half(dot * smoothstep(0.7, 1.0, wave)));
    return half4(col, 1.0h);
}

// =========================================================================
// 2. LAURIER SECONDARY COLOR SHADERS (TEAL #00857C, SKY BLUE #00A3E0, BURGUNDY #7A1C3C)
// =========================================================================

// 11. Laurier Teal & Gold Caustics (Secondary Teal #00857C)
[[ stitchable ]] half4 laurierTealGoldCaustics(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 0.85;
    
    float2 p = uv * 3.5;
    float w1 = sin(p.x * 2.5 + t) + cos(p.y * 2.5 - t * 0.8);
    float w2 = sin((p.x + p.y) * 2.0 + sin(t + p.x * 1.5) * 1.5);
    float ripple = (w1 + w2) * 0.25 + 0.5;
    
    half3 deepTeal = half3(0.00h, 0.22h, 0.20h);      // Dark Teal
    half3 laurierTeal = half3(0.00h, 0.52h, 0.48h);   // Laurier Brand Teal #00857C
    half3 laurierGold = half3(0.95h, 0.66h, 0.00h);   // Laurier Gold
    half3 goldGlint = half3(1.00h, 0.92h, 0.55h);     // Sunlit Glint
    
    half3 col = mix(deepTeal, laurierTeal, half(smoothstep(0.1, 0.6, ripple)));
    col = mix(col, laurierGold, half(smoothstep(0.62, 0.92, ripple)));
    col = mix(col, goldGlint, half(smoothstep(0.90, 1.0, ripple)));
    return half4(col, 1.0h);
}

// 12. Laurier Royal Burgundy & Gold (Secondary Burgundy #7A1C3C)
[[ stitchable ]] half4 laurierRoyalBurgundy(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 0.7;
    
    float2 center = float2(0.5, 0.5);
    float dist = length(uv - center);
    float wave = sin(dist * 12.0 - t * 1.8 + sin(uv.x * 6.0) * 1.5);
    float flow = (wave + 1.0) * 0.5;
    
    half3 midnightBurgundy = half3(0.20h, 0.02h, 0.08h);
    half3 laurierBurgundy = half3(0.48h, 0.11h, 0.24h); // #7A1C3C
    half3 laurierPurple = half3(0.20h, 0.00h, 0.45h);   // Laurier Purple
    half3 warmGold = half3(0.95h, 0.66h, 0.00h);        // Laurier Gold
    
    half3 col = mix(midnightBurgundy, laurierBurgundy, half(smoothstep(0.0, 0.5, flow)));
    col = mix(col, laurierPurple, half(smoothstep(0.35, 0.75, flow) * 0.6));
    col = mix(col, warmGold, half(smoothstep(0.70, 0.98, flow)));
    return half4(col, 1.0h);
}

// 13. Hawk Sky Blue & Violet Twilight (Secondary Sky Blue #00A3E0)
[[ stitchable ]] half4 laurierSkyBlueTwilight(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 0.65;
    
    float drift = sin(uv.x * 4.0 + t) * cos(uv.y * 3.5 - t * 0.7);
    float glow = smoothstep(0.2, 0.85, drift * 0.5 + 0.5);
    
    half3 deepNavy = half3(0.00h, 0.10h, 0.24h);      // Hawk Navy #002D62
    half3 skyBlue = half3(0.00h, 0.64h, 0.88h);       // Hawk Sky Blue #00A3E0
    half3 softLilac = half3(0.65h, 0.35h, 0.85h);     // Twilight Lilac
    half3 warmGold = half3(0.96h, 0.72h, 0.05h);      // Golden Edge
    
    half3 col = mix(deepNavy, skyBlue, half(glow));
    col = mix(col, softLilac, half(smoothstep(0.55, 0.85, glow)));
    col = mix(col, warmGold, half(smoothstep(0.85, 1.0, glow)));
    return half4(col, 1.0h);
}

// =========================================================================
// 3. SINGLE-COLOR SHADERS (MONOCHROME LUXURY SHADERS)
// =========================================================================

// 14. Single-Color Pure Laurier Purple (Velvet monochrome violet ripples)
[[ stitchable ]] half4 laurierSinglePurple(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 0.75;
    
    float2 p = (uv - 0.5) * 5.0;
    for (float i = 1.0; i < 4.0; i += 1.0) {
        p.x += 0.4 / i * sin(i * 2.2 * p.y + t + 0.5 * i);
        p.y += 0.4 / i * cos(i * 2.2 * p.x + t + 0.5 * i);
    }
    
    float wave = (sin(p.x * 2.0 + p.y * 2.0) + 1.0) * 0.5;
    
    half3 blackViolet = half3(0.08h, 0.00h, 0.18h);   // #14002E
    half3 laurierPurple = half3(0.20h, 0.00h, 0.45h); // #330072 Pure Laurier
    half3 royalAmethyst = half3(0.45h, 0.12h, 0.78h); // #731EC7 Luminous Amethyst
    half3 lavenderMist = half3(0.72h, 0.45h, 0.95h);  // #B873F2 Glint
    
    half3 col = mix(blackViolet, laurierPurple, half(smoothstep(0.0, 0.45, wave)));
    col = mix(col, royalAmethyst, half(smoothstep(0.40, 0.80, wave)));
    col = mix(col, lavenderMist, half(smoothstep(0.80, 1.0, wave)));
    return half4(col, 1.0h);
}

// 15. Single-Color Pure Laurier Gold (Molten liquid gold flow)
[[ stitchable ]] half4 laurierSingleGold(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 0.8;
    
    float2 p = (uv - 0.5) * 4.5;
    for (float i = 1.0; i < 4.0; i += 1.0) {
        p.x += 0.35 / i * sin(i * 2.5 * p.y + t);
        p.y += 0.35 / i * cos(i * 2.5 * p.x + t);
    }
    
    float wave = (sin(p.x * 2.2 + p.y * 2.2) + 1.0) * 0.5;
    
    half3 deepAmber = half3(0.45h, 0.25h, 0.00h);     // #734000 Dark molten gold
    half3 laurierGold = half3(0.95h, 0.66h, 0.00h);   // #F2A900 Official Gold
    half3 sunbeamGold = half3(1.00h, 0.82h, 0.25h);   // #FFD140 Bright Gold
    half3 champagneWhite = half3(1.00h, 0.96h, 0.75h);// #FFF5BF Metallic shine
    
    half3 col = mix(deepAmber, laurierGold, half(smoothstep(0.0, 0.45, wave)));
    col = mix(col, sunbeamGold, half(smoothstep(0.42, 0.82, wave)));
    col = mix(col, champagneWhite, half(smoothstep(0.82, 1.0, wave)));
    return half4(col, 1.0h);
}

// 16. Single-Color Pure Hawk Navy (Deep midnight sapphire ocean currents)
[[ stitchable ]] half4 laurierSingleNavy(float2 position, half4 color, float2 size, float time) {
    float2 uv = position / size;
    float t = time * 0.7;
    
    float2 p = (uv - 0.5) * 4.5;
    for (float i = 1.0; i < 4.0; i += 1.0) {
        p.x += 0.35 / i * sin(i * 2.4 * p.y + t);
        p.y += 0.35 / i * cos(i * 2.4 * p.x + t);
    }
    
    float wave = (sin(p.x * 2.0 + p.y * 2.0) + 1.0) * 0.5;
    
    half3 abyss = half3(0.00h, 0.05h, 0.14h);         // #000D24
    half3 hawkNavy = half3(0.00h, 0.18h, 0.38h);      // #002D62 Pure Hawk Navy
    half3 royalSapphire = half3(0.05h, 0.38h, 0.72h); // #0D61B8 Royal Blue
    half3 iceBlue = half3(0.45h, 0.75h, 0.98h);       // #73C0FA Specular Glint
    
    half3 col = mix(abyss, hawkNavy, half(smoothstep(0.0, 0.45, wave)));
    col = mix(col, royalSapphire, half(smoothstep(0.40, 0.80, wave)));
    col = mix(col, iceBlue, half(smoothstep(0.80, 1.0, wave)));
    return half4(col, 1.0h);
}

// Wavy Distortion (Stitchable distortion effect for images or gradients)
[[ stitchable ]] float2 wavyDistortion(float2 position, float time, float speed, float frequency, float amplitude) {
    float angle = time * speed;
    float offsetX = sin(position.y * frequency + angle) * amplitude;
    float offsetY = cos(position.x * frequency + angle) * amplitude;
    return position + float2(offsetX, offsetY);
}
