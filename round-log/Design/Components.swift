import SwiftUI

struct GlassBackground<S: InsettableShape>: ViewModifier {
    var shape: S
    var dark = false

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(dark ? .regular.tint(Color(hex: 0x1A1A19, opacity: 0.92)).interactive() : .regular.interactive(), in: shape)
        } else {
            content.background { fallback }
        }
    }

    @ViewBuilder private var fallback: some View {
        if dark {
            shape
                .fill(LinearGradient(colors: [Color(hex: 0x3A3A38, opacity: 0.92), Color(hex: 0x121211, opacity: 0.9)], startPoint: .top, endPoint: .bottom))
                .overlay(shape.inset(by: 0.5).stroke(LinearGradient(colors: [.white.opacity(0.32), .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
                .overlay(shape.stroke(Color.black.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.18), radius: 12, y: 10)
        } else {
            shape
                .fill(.ultraThinMaterial)
                .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.78), .white.opacity(0.42)], startPoint: .top, endPoint: .bottom)))
                .overlay(shape.inset(by: 0.5).stroke(LinearGradient(colors: [.white, .white.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .overlay(shape.stroke(Color.black.opacity(0.07), lineWidth: 1))
                .background(shape.inset(by: -4).fill(Color.black.opacity(0.025)))
                .shadow(color: .black.opacity(0.08), radius: 11, y: 8)
        }
    }
}

extension View {
    func glass<S: InsettableShape>(_ shape: S, dark: Bool = false) -> some View {
        modifier(GlassBackground(shape: shape, dark: dark))
    }
}

struct PressScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(configuration.isPressed ? .easeOut(duration: 0.1) : .pressSpring, value: configuration.isPressed)
    }
}

private struct GlassButtonChrome<S: InsettableShape & Sendable>: ViewModifier {
    var shape: S
    var dark = false
    var circle = false

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            if dark {
                content.buttonStyle(.glassProminent).tint(Color(hex: 0x1A1A19))
                    .buttonBorderShape(circle ? .circle : .capsule)
            } else {
                content.buttonStyle(.glass)
                    .buttonBorderShape(circle ? .circle : .capsule)
            }
        } else {
            content.buttonStyle(FallbackGlassStyle(shape: shape, dark: dark))
        }
    }
}

private struct FallbackGlassStyle<S: InsettableShape>: ButtonStyle {
    var shape: S
    var dark: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .glass(shape, dark: dark)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(configuration.isPressed ? .easeOut(duration: 0.1) : .pressSpring, value: configuration.isPressed)
    }
}

extension View {
    func glassButton(dark: Bool = false) -> some View { modifier(GlassButtonChrome(shape: Capsule(), dark: dark)) }
    func glassCircleButton() -> some View { modifier(GlassButtonChrome(shape: Circle(), circle: true)) }
}

struct PrimaryGlassButton: View {
    let title: String
    var height: CGFloat = 58
    var enabled = true
    var dark = false
    var icon: AnyView? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let icon { icon }
                Text(title).font(.inter(17, .medium))
                    .contentTransition(.opacity)
            }
            .foregroundStyle(dark ? Color.white : Color.ink)
            .frame(maxWidth: .infinity)
            .frame(height: glassInset(height))
            .contentShape(Capsule())
        }
        .glassButton(dark: dark)
        .disabled(!enabled)
    }
}

func glassInset(_ h: CGFloat) -> CGFloat {
    if #available(iOS 26.0, *) { return max(0, h - 14) }
    return h
}

struct GlassCircleButton: View {
    let systemImage: String
    var size: CGFloat = 46
    var iconSize: CGFloat = 17
    var weight: Font.Weight = .semibold
    var label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: weight))
                .foregroundStyle(Color.ink)
                .frame(width: glassInset(size), height: glassInset(size))
                .contentShape(Circle())
        }
        .glassCircleButton()
        .accessibilityLabel(label)
    }
}

extension View {
    func cardBackground(_ radius: CGFloat = 30) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.card))
    }
}

struct MonoLabel: View {
    let text: String
    var size: CGFloat = 10
    var tracking: CGFloat = 1.3
    var color: Color = .label
    init(_ text: String, size: CGFloat = 10, tracking: CGFloat = 1.3, color: Color = .label) {
        self.text = text; self.size = size; self.tracking = tracking; self.color = color
    }
    var body: some View { Text(text).monoLabel(size, tracking: tracking, color: color) }
}

struct MonoButton: View {
    let title: String
    var color: Color = .ink
    var size: CGFloat = 12
    var tracking: CGFloat = 1.6
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.mono(size)).tracking(tracking).foregroundStyle(color)
                .padding(.horizontal, 8).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct Hairline: View {
    var color: Color = .hairline
    var vertical = false
    var body: some View {
        if vertical { color.frame(width: 1) } else { color.frame(height: 1) }
    }
}

struct GlassSegmented<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T

    var body: some View {
        Picker("", selection: $selection) {
            ForEach(options, id: \.0) { value, label in Text(label).tag(value) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.large)
        .onChange(of: selection) { _, _ in Haptics.tick() }
    }

    static func styleAppearance() {
        let normal = UIFont(name: "Inter-Regular", size: 14) ?? .systemFont(ofSize: 14)
        let bold = UIFont(name: "Inter-SemiBold", size: 14) ?? .systemFont(ofSize: 14, weight: .semibold)
        let a = UISegmentedControl.appearance()
        a.setTitleTextAttributes([.font: normal, .foregroundColor: UIColor(red: 0x6F / 255, green: 0x6F / 255, blue: 0x6B / 255, alpha: 1)], for: .normal)
        a.setTitleTextAttributes([.font: bold, .foregroundColor: UIColor(red: 0x11 / 255, green: 0x11 / 255, blue: 0x11 / 255, alpha: 1)], for: .selected)
    }
}

struct BigStepper: View {
    let value: Int
    var size: CGFloat = 120
    var unset = false
    var label: String
    let dec: () -> Void
    let inc: () -> Void
    var scrub: (ClosedRange<Int>, (Int) -> Void)? = nil
    @State private var scrubStart: Int?
    @State private var scrubVertical: Bool?

    var body: some View {
        HStack(spacing: 22) {
            stepButton("minus", "One less", dec)
            number
            stepButton("plus", "One more", inc)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: inc()
            case .decrement: dec()
            @unknown default: break
            }
        }
    }

    private var number: some View {
        Text("\(value)")
            .font(.inter(size, .semibold))
            .tracking(-size * 0.04)
            .monospacedDigit()
            .foregroundStyle(unset ? Color.unsetNum : Color(hex: 0x1A1A1A))
            .frame(minWidth: size * 0.7)
            .contentTransition(.numericText(value: Double(value)))
            .animation(.logSpring, value: value)
            .lineLimit(1).minimumScaleFactor(0.5)
            .scaleEffect(scrubStart != nil && scrubVertical == true ? 1.04 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: scrubStart != nil && scrubVertical == true)
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    guard let (range, set) = scrub else { return }
                    if scrubStart == nil { scrubStart = value }
                    let dx = abs(v.translation.width), dy = abs(v.translation.height)
                    if scrubVertical == nil, max(dx, dy) > 8 { scrubVertical = dy > dx }
                    guard scrubVertical == true, let s = scrubStart else { return }
                    let n = min(range.upperBound, max(range.lowerBound, s + Int((-v.translation.height / 44).rounded())))
                    if n != value || unset { set(n); Haptics.tick() }
                }
                .onEnded { _ in scrubStart = nil; scrubVertical = nil })
    }

    private func stepButton(_ icon: String, _ a11y: String, _ action: @escaping () -> Void) -> some View {
        Button {
            action(); Haptics.tick()
        } label: {
            Image(systemName: icon).font(.system(size: 22, weight: .light))
                .foregroundStyle(Color(hex: 0x2A2A28))
                .frame(width: 56, height: 56).contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.88))
        .accessibilityLabel(a11y)
    }
}

struct SheetChrome<Content: View>: View {
    let title: String
    var trailing: AnyView? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.inter(19, .medium)).tracking(-0.2).foregroundStyle(Color.ink)
                Spacer()
                if let trailing { trailing }
            }
            .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 16)
            content()
        }
    }
}

private struct FittedSheet<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var height: CGFloat = 320
    @State private var bottomInset: CGFloat = 0

    var body: some View {
        content()
            .padding(.top, 14)
            .fixedSize(horizontal: false, vertical: true)
            .background {
                GeometryReader { g in
                    Color.clear
                        .onAppear { height = g.size.height; bottomInset = g.safeAreaInsets.bottom }
                        .onChange(of: g.size.height) { _, h in height = h }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .presentationDetents([.height(max(160, height - bottomInset))])
            .presentationCornerRadius(34)
            .presentationBackground(.white)
            .presentationDragIndicator(.visible)
            .tint(Color.ink)
    }
}

extension View {
    func bottomSheet<Item: Identifiable, Sheet: View>(item: Binding<Item?>, @ViewBuilder sheet: @escaping (Item) -> Sheet) -> some View {
        self.sheet(item: item) { it in FittedSheet { sheet(it) } }
    }
}

enum Haptics {
    private static var enabled: Bool { UserDefaults.standard.object(forKey: SettingsKey.haptics) as? Bool ?? true }
    private static let selection = UISelectionFeedbackGenerator()
    private static let notify = UINotificationFeedbackGenerator()
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)

    static func prepare() { selection.prepare(); soft.prepare() }
    static func tick() { guard enabled else { return }; selection.selectionChanged(); selection.prepare() }
    static func success() { guard enabled else { return }; notify.notificationOccurred(.success) }
    static func light() { guard enabled else { return }; soft.impactOccurred(); soft.prepare() }
    static func detent() { guard enabled else { return }; rigid.impactOccurred(intensity: 0.55); rigid.prepare() }
    static func pop() { guard enabled else { return }; rigid.impactOccurred(intensity: 1); rigid.prepare() }
}
