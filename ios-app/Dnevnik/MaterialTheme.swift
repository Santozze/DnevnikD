import SwiftUI

enum DiaryPalette {
    static let background = Color(white: 0.065)
    static let surface = Color(white: 0.13)
    static let container = Color(white: 0.16)
    static let highest = Color(white: 0.21)
    static let outline = Color.white.opacity(0.21)
    static let primary = Color.white
    static let secondary = Color(white: 0.796)
    static let signal = Color(white: 0.794)
    static let warning = Color(white: 0.864)
    static let error = Color(white: 0.720)
}

enum DiaryMotion {
    static let select = Animation.spring(response: 0.34, dampingFraction: 0.84)
    static let press = Animation.easeOut(duration: 0.13)

    static func change(_ reduceMotion: Bool, _ change: () -> Void) {
        withAnimation(reduceMotion ? nil : select, change)
    }
}

struct DiaryPress: ButtonStyle {
    @Environment(\.diaryQuietMotion) private var reduceMotion
    @EnvironmentObject private var theme: DiaryAppearance
    var radius: CGFloat = 16
    var scale: CGFloat = 0.975

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: radius)
                    .fill(.white.opacity(configuration.isPressed ? 0.10 : 0))
                    .allowsHitTesting(false)
            }
            .scaleEffect(x: configuration.isPressed && !reduceMotion && theme.settings.jelly ? scale : 1,
                         y: configuration.isPressed && !reduceMotion && theme.settings.jelly ? scale * 0.97 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.62), value: configuration.isPressed)
    }
}

struct MaterialAction: ButtonStyle {
    @EnvironmentObject private var theme: DiaryAppearance
    @Environment(\.diaryQuietMotion) private var quiet
    var filled = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let foreground = configuration.role == .destructive ? DiaryPalette.error : DiaryPalette.primary
        return configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(filled ? Color.black : foreground)
            .padding(.horizontal, 17)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background {
                Capsule().fill(filled ? theme.accent : theme.raised)
            }
            .overlay {
                Capsule().strokeBorder(DiaryPalette.outline, lineWidth: 1)
            }
            .scaleEffect(configuration.isPressed && theme.settings.jelly && !quiet ? 0.955 : 1)
            .animation(quiet ? nil : .spring(response: 0.32, dampingFraction: 0.68), value: configuration.isPressed)
            .opacity(enabled ? (configuration.isPressed ? 0.74 : 1) : 0.45)
    }
}

struct DiarySegments<Value: Hashable>: View {
    @EnvironmentObject private var theme: DiaryAppearance
    @Binding var selection: Value
    let values: [(Value, String)]
    let label: String
    @Environment(\.diaryQuietMotion) private var reduceMotion
    @Namespace private var indicator

    var body: some View {
        HStack(spacing: 0) {
            ForEach(values, id: \.0) { value, title in
                let selected = value == selection
                Button {
                    guard !selected else { return }
                    DiaryMotion.change(reduceMotion) { selection = value }
                } label: {
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 3)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity, minHeight: 37)
                        .foregroundStyle(selected ? Color.black : Color.white)
                        .background {
                            if selected {
                                Capsule().fill(theme.accent)
                                    .matchedGeometryEffect(id: "selection", in: indicator)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(3)
        .background(theme.raised, in: Capsule())
        .overlay { Capsule().strokeBorder(DiaryPalette.outline, lineWidth: 1).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

extension View {
    func diaryCard(radius: CGFloat = 23, fill: Color? = nil) -> some View {
        modifier(DiaryCard(radius: radius, fill: fill))
    }
    @ViewBuilder func listSectionSpacingIfAvailable() -> some View {
        if #available(iOS 17.0, *) { self.listSectionSpacing(.compact) }
        else { self }
    }
    func diaryForm() -> some View { modifier(DiaryFormBackground()) }
}

private struct DiaryFormBackground: ViewModifier {
    @EnvironmentObject private var theme: DiaryAppearance
    func body(content: Content) -> some View {
        content.scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .listSectionSpacingIfAvailable()
            .background(theme.background.ignoresSafeArea())
            .toolbarBackground(theme.surface, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}

struct DiaryPanel<S: Shape>: View {
    @EnvironmentObject private var theme: DiaryAppearance
    @Environment(\.accessibilityReduceTransparency) private var opaque
    let shape: S
    var body: some View {
        if theme.settings.surface != .glass || opaque || theme.settings.economy {
            shape.fill(theme.surface)
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                Color.clear.glassEffect(.regular, in: shape)
            } else {
                frost
            }
            #else
            frost
            #endif
        }
    }
    private var frost: some View {
        shape.fill(.ultraThinMaterial)
            .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.12), .clear, theme.accent.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)))
    }
}

private struct DiaryCard: ViewModifier {
    @EnvironmentObject private var theme: DiaryAppearance
    let radius: CGFloat
    let fill: Color?
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.frame(maxWidth: .infinity, alignment: .leading).padding(13)
            .background {
                if let fill { shape.fill(fill) }
                else { DiaryPanel(shape: shape) }
            }
            .overlay { GlassRim(radius: radius, inverted: fill == .white) }
    }
}

struct GlassRim: View {
    @EnvironmentObject private var theme: DiaryAppearance
    var radius: CGFloat
    var inverted = false

    var body: some View {
        Canvas { ctx, size in
            let ink = inverted ? Color.black : Color.white
            let w = size.width, h = size.height
            let r = min(radius, min(w, h) / 2)
            guard r > 3 else { return }
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 0.6, dy: 0.6)
            if theme.settings.surface != .glass {
                let outline = Path(roundedRect: rect, cornerRadius: r, style: .continuous)
                if theme.settings.surface == .matrix {
                    ctx.stroke(outline, with: .color(theme.accent.opacity(0.46)), style: StrokeStyle(lineWidth: 1, dash: [1, 3]))
                } else {
                    ctx.stroke(outline, with: .color(ink.opacity(0.085)), lineWidth: 0.8)
                }
                return
            }
            ctx.stroke(Path(roundedRect: rect, cornerRadius: r), with: .linearGradient(
                Gradient(colors: [ink.opacity(0.94), ink.opacity(0.40), ink.opacity(0.72)]),
                startPoint: .zero, endPoint: CGPoint(x: w, y: h)), lineWidth: 0.9)
            var glints = Path()
            let inset: CGFloat = 3.5
            glints.addArc(center: CGPoint(x: r, y: r), radius: r - inset,
                          startAngle: .degrees(202), endAngle: .degrees(244), clockwise: false)
            glints.move(to: CGPoint(x: w-r+(r-inset)*cos(.pi/9), y: h-r+(r-inset)*sin(.pi/9)))
            glints.addArc(center: CGPoint(x: w-r, y: h-r), radius: r-inset,
                          startAngle: .degrees(20), endAngle: .degrees(58), clockwise: false)
            ctx.stroke(glints, with: .color(ink.opacity(0.9)), style: StrokeStyle(lineWidth: 1.35, lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: r + 1, y: 3, width: 2, height: 2)), with: .color(ink.opacity(0.8)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct PanelCaption: View {
    let title: String
    var detail = ""
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "circle.grid.2x2.fill").font(.system(size: 9))
            Text(title)
            Spacer(minLength: 3)
            if !detail.isEmpty { Text(detail) }
        }
        .font(.caption2.weight(.medium))
        .tracking(1.35)
        .textCase(.uppercase)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct DiaryArrival: ViewModifier {
    let index: Int
    @State private var visible = false
    @Environment(\.diaryQuietMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .opacity(visible || reduceMotion ? 1 : 0)
            .offset(y: visible || reduceMotion ? 0 : 13)
            .onAppear {
                let delay = 0.027 * Double(min(7, max(0, index)))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.26).delay(delay)) { visible = true }
            }
    }
}
extension View {
    func diaryArrival(_ index: Int) -> some View { modifier(DiaryArrival(index: index)) }
}
