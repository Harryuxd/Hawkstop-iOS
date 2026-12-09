import SwiftUI
import HawkstopKit

public struct CampusBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        ZStack(alignment: .topLeading) {
            if colorScheme == .dark {
                HawkstopColors.backgroundDark
                RadialGradient(
                    colors: [HawkstopColors.laurierPurple.opacity(0.35), .clear],
                    center: .topLeading,
                    startRadius: 0,
                    endRadius: 550
                )
            } else {
                Color.white
                RadialGradient(
                    colors: [HawkstopColors.laurierPurple.opacity(0.06), .clear],
                    center: .topLeading,
                    startRadius: 0,
                    endRadius: 400
                )
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    public func glassCard(cornerRadius: CGFloat = 20) -> some View {
        background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).stroke(HawkstopColors.cardStroke))
    }
}

/// Native button styles own their interaction and glass rendering on iOS 26+.
private struct HawkstopGlassButtonModifier: ViewModifier {
    let tint: Color
    let prominent: Bool
    let shape: ButtonBorderShape
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            if prominent {
                content.buttonStyle(.glassProminent).tint(tint)
                    .foregroundStyle(tint == HawkstopColors.laurierGold ? Color.black : Color.white)
            } else {
                content.buttonStyle(.glass(.regular.tint(tint.opacity(colorScheme == .dark ? 0.16 : 0.08))))
                    .tint(tint)
            }
        } else {
            if prominent {
                content.buttonStyle(.borderedProminent).tint(tint)
                    .foregroundStyle(tint == HawkstopColors.laurierGold ? Color.black : Color.white)
            } else {
                content.buttonStyle(MaterialGlassFallbackStyle(tint: tint, shape: shape))
            }
        }
    }
}

/// Before iOS 26: a blurred material capsule or circle sized like the glass buttons, instead of the flat grey
/// `.bordered` style (which also pads more, so the same buttons came out bigger). Colored tints keep a faint wash.
private struct MaterialGlassFallbackStyle: ButtonStyle {
    let tint: Color
    let shape: ButtonBorderShape
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isNeutral: Bool { tint == .primary || tint == .white }

    func makeBody(configuration: Configuration) -> some View {
        let circle = shape == .circle
        configuration.label
            .foregroundStyle(isNeutral ? Color.primary : tint)
            .padding(.horizontal, circle ? 6 : 12)
            .padding(.vertical, circle ? 6 : 5)
            .background(.ultraThinMaterial, in: shape)
            .background(isNeutral ? Color.clear : tint.opacity(0.14), in: shape)
            .overlay(shape.stroke(.white.opacity(0.18), lineWidth: 0.5))
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

extension View {
    public func hawkstopGlassButton(tint: Color = .primary, prominent: Bool = false, shape: ButtonBorderShape = .capsule) -> some View {
        modifier(HawkstopGlassButtonModifier(tint: tint, prominent: prominent, shape: shape))
            .buttonBorderShape(shape)
    }

    public func detailPanel() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .detailSurface(cornerRadius: 22)
    }

    /// The event-detail panel's translucent fill and hairline, for any shape size.
    public func detailSurface(cornerRadius: CGFloat) -> some View {
        background(
            LinearGradient(
                colors: [.white.opacity(0.08), .white.opacity(0.03)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: cornerRadius)
        )
        .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }
}

public struct HawkstopGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder var content: () -> Content
    public init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }
    public var body: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
    }
}

public struct SizedGlassButtonStyle: ButtonStyle {
    let height: CGFloat
    let cornerRadius: CGFloat
    let tint: Color
    var prominent = false
    var neutral = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    public init(height: CGFloat, cornerRadius: CGFloat, tint: Color, prominent: Bool = false, neutral: Bool = false) {
        self.height = height
        self.cornerRadius = cornerRadius
        self.tint = tint
        self.prominent = prominent
        self.neutral = neutral
    }

    public func makeBody(configuration: Configuration) -> some View {
        surface(configuration.label.frame(height: height))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
    }

    @ViewBuilder private func surface<Label: View>(_ label: Label) -> some View {
        if #available(iOS 26, *) {
            if neutral {
                label.foregroundStyle(.white)
                    .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            } else {
                label.foregroundStyle(prominent ? Color.black : tint)
                    .glassEffect(.regular.tint(tint.opacity(prominent ? 1 : 0.18)), in: .rect(cornerRadius: cornerRadius))
            }
        } else {
            if neutral {
                label.foregroundStyle(.white)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
            } else {
                label.foregroundStyle(prominent ? Color.black : tint)
                    .background(tint.opacity(prominent ? 1 : 0.16), in: RoundedRectangle(cornerRadius: cornerRadius))
            }
        }
    }
}

/// Follow is a filled tint; Following keeps only the tinted outline. Gold by default, Students’ Union blue for its clubs.
struct FollowButtonStyle: ButtonStyle {
    var selected: Bool
    var tint: Color = HawkstopColors.laurierGold
    private var fillText: Color { tint == HawkstopColors.laurierGold ? .black : .white }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12).padding(.vertical, 8)
            .foregroundStyle(selected ? HawkstopColors.textPrimary : fillText)
            .background(selected ? Color.clear : tint, in: Capsule())
            .overlay(Capsule().stroke(tint, lineWidth: 1.5))
            .opacity(configuration.isPressed ? 0.65 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

/// Follow control on event and organizer details: a quiet wash in both states; the label carries the state.
struct DetailFollowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 18).padding(.vertical, 10)
            .foregroundStyle(HawkstopColors.textPrimary)
            .background(HawkstopColors.textPrimary.opacity(0.1), in: Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.65 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

/// Outlined link control, used for the branch's official calendar.
struct OutlineButtonStyle: ButtonStyle {
    var tint: Color = HawkstopColors.textPrimary
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 14).padding(.vertical, 8)
            .foregroundStyle(tint)
            .overlay(Capsule().stroke(tint.opacity(0.6), lineWidth: 1))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.65 : 1)
    }
}
