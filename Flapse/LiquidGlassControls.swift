import SwiftUI

struct FlapseSegmentedControl<Value: Hashable>: View {
    let label: LocalizedStringKey
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> Text

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(label: LocalizedStringKey, options: [Value], selection: Binding<Value>, title: @escaping (Value) -> Text) {
        self.label = label
        self.options = options
        _selection = selection
        self.title = title
    }

    var body: some View {
        if #available(iOS 26.0, *), !reduceTransparency, dynamicTypeSize <= .xxLarge {
            LiquidGlassSegments(options: options, selection: $selection, title: title)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(label))
                .accessibilityIdentifier("liquidGlassSegments")
        } else {
            Picker(selection: $selection) {
                ForEach(options, id: \.self) { option in
                    title(option).tag(option)
                }
            } label: {
                Text(label)
            }
            .pickerStyle(.segmented)
        }
    }
}

private struct AdaptiveGlassSurface<S: Shape>: ViewModifier {
    let shape: S
    let fallback: Color
    let tint: Color?
    let interactive: Bool

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(shape: S, fallback: Color, tint: Color?, interactive: Bool) {
        self.shape = shape
        self.fallback = fallback
        self.tint = tint
        self.interactive = interactive
    }

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), !reduceTransparency {
            content.background {
                Color.clear
                    .glassEffect(.regular.tint(tint ?? theme.surface.opacity(0.28)).interactive(interactive), in: shape)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        } else {
            content.background(fallback, in: shape)
        }
    }
}

extension View {
    func adaptiveGlassSurface(
        in shape: some Shape,
        fallback: Color,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(AdaptiveGlassSurface(shape: shape, fallback: fallback, tint: tint, interactive: interactive))
    }
}

@available(iOS 26.0, *)
private struct LiquidGlassSegments<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> Text

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                Button {
                    selection = option
                } label: {
                    title(option)
                        .font(.subheadline.weight(selection == option ? .semibold : .medium))
                        .foregroundStyle(selection == option ? theme.ink : theme.inkMuted)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
        .padding(4)
        .background {
            GlassEffectContainer(spacing: 0) {
                Color.clear.glassEffect(.regular, in: Capsule())
                    .overlay {
                        GeometryReader { geometry in
                            if let index = options.firstIndex(of: selection) {
                                let width = max(0, geometry.size.width - 8) / CGFloat(options.count)
                                HStack(spacing: 0) {
                                    Color.clear.frame(width: width * CGFloat(index))
                                    Color.clear
                                        .frame(width: width, height: max(0, geometry.size.height - 8))
                                        .glassEffect(.clear.tint(theme.accent.opacity(0.14)), in: Capsule())
                                    Spacer(minLength: 0)
                                }
                                .padding(4)
                                .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: selection)
                            }
                        }
                    }
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
    }
}
