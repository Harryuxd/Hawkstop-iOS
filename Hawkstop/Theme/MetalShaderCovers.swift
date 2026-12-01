import SwiftUI

public enum MetalShaderEffect: String, CaseIterable, Identifiable, Sendable {
    // Laurier Primary Palette
    case liquidSilk = "Liquid Silk"
    case gyroidChrome = "Gyroid Topography"
    case plasmaCaustics = "Plasma Caustics"
    case contourIsolines = "Contour Isolines"
    case auroraMist = "Aurora Mist"
    case moireMatrix = "Moire Matrix"
    case voronoiFacets = "Voronoi Facets"
    case reactionDiffusion = "Reaction Diffusion"
    case vortexSingularity = "Vortex Singularity"
    case halftoneQuantum = "Halftone Quantum"
    
    // Laurier Secondary Colors
    case tealGoldCaustics = "Teal & Gold Caustics"
    case royalBurgundy = "Royal Burgundy Velvet"
    case skyBlueTwilight = "Hawk Sky Blue Twilight"
    
    // Single-Color Luxury Monochromes
    case singlePurple = "Single Color: Pure Purple"
    case singleGold = "Single Color: Pure Gold"
    case singleNavy = "Single Color: Pure Hawk Navy"

    public var id: String { rawValue }

    public static func from(coverID: String) -> MetalShaderEffect? {
        if coverID.contains("shader_01") { return .liquidSilk }
        if coverID.contains("shader_02") { return .gyroidChrome }
        if coverID.contains("shader_03") { return .plasmaCaustics }
        if coverID.contains("shader_04") { return .contourIsolines }
        if coverID.contains("shader_05") { return .auroraMist }
        if coverID.contains("shader_06") { return .moireMatrix }
        if coverID.contains("shader_07") { return .voronoiFacets }
        if coverID.contains("shader_08") { return .reactionDiffusion }
        if coverID.contains("shader_09") { return .vortexSingularity }
        if coverID.contains("shader_10") { return .halftoneQuantum }
        if coverID.contains("shader_11") { return .tealGoldCaustics }
        if coverID.contains("shader_12") { return .royalBurgundy }
        if coverID.contains("shader_13") { return .skyBlueTwilight }
        if coverID.contains("shader_14") { return .singlePurple }
        if coverID.contains("shader_15") { return .singleGold }
        if coverID.contains("shader_16") { return .singleNavy }
        return nil
    }
}

/// A SwiftUI view that renders moving Apple Metal shaders in real-time at 60/120 FPS on Apple Silicon GPUs.
public struct MetalLiveShaderView: View {
    let effect: MetalShaderEffect
    let startDate = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(effect: MetalShaderEffect = .liquidSilk) {
        self.effect = effect
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: reduceMotion)) { timeline in
            let elapsedTime = Float(startDate.distance(to: timeline.date))

            GeometryReader { geo in
                let size = geo.size

                if #available(iOS 17.0, *) {
                    switch effect {
                    case .liquidSilk:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierLiquidFlow(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .gyroidChrome:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierGyroidTopography(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .plasmaCaustics:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierPlasmaRipples(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .contourIsolines:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierContourIsolines(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .auroraMist:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierAuroraMist(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .moireMatrix:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierMoireMatrix(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .voronoiFacets:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierVoronoiFacets(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .reactionDiffusion:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierReactionDiffusion(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .vortexSingularity:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierVortexSingularity(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .halftoneQuantum:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierHalftoneQuantum(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .tealGoldCaustics:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierTealGoldCaustics(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .royalBurgundy:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierRoyalBurgundy(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .skyBlueTwilight:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierSkyBlueTwilight(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .singlePurple:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierSinglePurple(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .singleGold:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierSingleGold(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    case .singleNavy:
                        Rectangle()
                            .colorEffect(ShaderLibrary.laurierSingleNavy(.float2(Float(size.width), Float(size.height)), .float(elapsedTime)))
                    }
                } else {
                    LinearGradient(
                        colors: [Color(hex: 0x330072), Color(hex: 0xF2A900)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        }
    }
}
