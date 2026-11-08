import SwiftUI

/// A SwiftUI view that applies live Metal shader animation to event covers.
public struct AnimatedShaderPosterView: View {
    let startDate = Date()
    @State private var speed: Double = 1.0
    @State private var amplitude: Double = 14.0
    
    public init(speed: Double = 1.0, amplitude: Double = 14.0) {
        self.speed = speed
        self.amplitude = amplitude
    }
    
    public var body: some View {
        TimelineView(.animation) { timeline in
            let elapsedTime = startDate.distance(to: timeline.date)
            
            ZStack {
                // Background Image with Metal Wavy Distortion Shader (iOS 17+)
                if #available(iOS 17.0, *) {
                    Image("poster_bg_checker")
                        .resizable()
                        .aspectRatio(1, contentMode: .fill)
                        .distortionEffect(
                            Shader(
                                function: ShaderFunction(
                                    library: .default,
                                    name: "wavyDistortion"
                                ),
                                arguments: [.float(Float(elapsedTime)), .float(Float(speed))]
                            ),
                            maxSampleOffset: CGSize(width: amplitude, height: amplitude),
                            isEnabled: true
                        )
                } else {
                    Image("poster_bg_checker")
                        .resizable()
                        .aspectRatio(1, contentMode: .fill)
                }
                
                // Cut-Paper "YOU ARE INVITED" Collage Slips with Wide Margins
                VStack(spacing: 12) {
                    HStack(spacing: 14) {
                        PaperSlipView(text: "YOU", font: .serif, rotation: -2.5)
                        PaperSlipView(text: "A", font: .monospaced, rotation: 2.0)
                        PaperSlipView(text: "RE", font: .sansSerif, rotation: -1.0, isBoxed: true)
                    }
                    HStack(spacing: 14) {
                        PaperSlipView(text: "IN", font: .sansSerif, rotation: 1.8)
                        PaperSlipView(text: "VI", font: .serif, rotation: -2.0)
                        PaperSlipView(text: "TED", font: .monospaced, rotation: 2.2)
                    }
                }
            }
        }
    }
}

public struct PaperSlipView: View {
    public enum SlipFont { case serif, sansSerif, monospaced }
    
    let text: String
    let font: SlipFont
    let rotation: Double
    var isBoxed: Bool = false
    
    public var body: some View {
        Text(text)
            .font(resolvedFont)
            .fontWeight(.bold)
            .foregroundColor(Color(red: 22/255, green: 18/255, blue: 25/255))
            .padding(.horizontal, 22) // Generous margins so text never touches edge
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(red: 252/255, green: 250/255, blue: 245/255))
                    .overlay(
                        Group {
                            if isBoxed {
                                RoundedRectangle(cornerRadius: 3)
                                    .stroke(Color(red: 22/255, green: 18/255, blue: 25/255), lineWidth: 3)
                                    .padding(4)
                            }
                        }
                    )
                    .shadow(color: Color(red: 15/255, green: 6/255, blue: 22/255).opacity(0.35), radius: 6, x: 2, y: 4)
                    .shadow(color: Color(red: 20/255, green: 8/255, blue: 30/255).opacity(0.25), radius: 14, x: 4, y: 10)
            )
            .rotationEffect(.degrees(rotation))
    }
    
    private var resolvedFont: Font {
        switch font {
        case .serif: return .system(size: 28, weight: .bold, design: .serif)
        case .sansSerif: return .system(size: 28, weight: .black, design: .default)
        case .monospaced: return .system(size: 28, weight: .bold, design: .monospaced)
        }
    }
}
