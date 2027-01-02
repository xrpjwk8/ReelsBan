import SwiftUI

// Design space: a 640x440 crop of the reference video (toggle.mp4), scaled to `width`.
private enum Metric {
    static let canvas = CGSize(width: 640, height: 440)
    static let track = CGSize(width: 460, height: 175)
    static let knob = CGSize(width: 262, height: 320)
    static let travel: CGFloat = 148
}

/// Progress of `t` through the window a...b, eased.
private func phase(_ t: Double, _ a: Double, _ b: Double) -> Double {
    let x = min(max((t - a) / (b - a), 0), 1)
    return x * x * (3 - 2 * x)
}

private func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color {
    Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: a)
}

private let gold = rgb(255, 214, 140)

/// Light/dark switch drawn as a glass drop over a track. Tap it, or drag to scrub the eclipse.
struct ThemeToggle: View {
    @Binding var isDark: Bool
    let lightLabel: String
    let darkLabel: String
    var width: CGFloat = 220
    static let duration: Double = 1.2
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    /// What is drawn: follows the finger while dragging, otherwise animates to `isDark`.
    @State private var progress: Double
    @State private var dragStart: Double?
    /// 1 while a finger is down: the glass drop swells.
    @State private var press = 0.0

    init(isDark: Binding<Bool>, lightLabel: String, darkLabel: String) {
        _isDark = isDark
        self.lightLabel = lightLabel
        self.darkLabel = darkLabel
        _progress = State(initialValue: isDark.wrappedValue ? 1 : 0)
    }

    var body: some View {
        ToggleArt(progress: progress, press: press, lightLabel: lightLabel, darkLabel: darkLabel, width: width)
            // Only the toggle itself takes touches, not the whole card.
            .overlay {
                Color.clear
                    .frame(width: width, height: width * Metric.canvas.height / Metric.canvas.width)
                    .contentShape(Capsule())
                    .onTapGesture { settle(dark: !isDark) }
                    // Only tracks the touch for the swelling drop; a scroll cancels it.
                    .onLongPressGesture(minimumDuration: 60, perform: {}) { pressing in
                        guard dragStart == nil else { return }
                        withAnimation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.65)) { press = pressing ? 1 : 0 }
                    }
                    .gesture(HorizontalPan(changed: scrub, ended: release))
            }
            // The value can change from outside, e.g. when following the system setting.
            .onChange(of: isDark) { _, dark in
                if progress != (dark ? 1 : 0) { settle(dark: dark) }
            }
            .saturation(isEnabled ? 1 : 0)
            .opacity(isEnabled ? 1 : 0.45)
            .sensoryFeedback(.impact(weight: .light), trigger: isDark)
            .accessibilityRepresentation {
                Toggle(darkLabel, isOn: Binding(get: { isDark }, set: { settle(dark: $0) }))
            }
    }

    private func scrub(_ translation: CGFloat) {
        let start = dragStart ?? progress
        dragStart = start
        press = 1
        // One toggle width of travel scrubs the whole transition.
        progress = min(max(start + translation / width, 0), 1)
    }

    private func release() {
        dragStart = nil
        settle(dark: progress > 0.5)
    }

    private func settle(dark: Bool) {
        let target: Double = dark ? 1 : 0
        // The floor gives the drop time to shrink when there is nothing left to travel.
        withAnimation(reduceMotion ? nil : .linear(duration: max(Self.duration * abs(target - progress), 0.2))) {
            progress = target
            press = 0
        }
        isDark = dark
    }
}

/// A pan that only starts sideways, so a vertical swipe still scrolls the form.
/// A SwiftUI drag gesture would claim the touch in every direction.
private struct HorizontalPan: UIGestureRecognizerRepresentable {
    let changed: (CGFloat) -> Void
    let ended: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began, .changed: changed(pan.translation(in: pan.view).x)
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }
}

/// Every visual is a pure function of `progress` (0 light, 1 dark), so reversing plays it backwards.
struct ToggleArt: View, Animatable {
    var progress: Double
    var press: Double = 0
    let lightLabel: String
    let darkLabel: String
    let width: CGFloat
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(progress, press) }
        set { (progress, press) = (newValue.first, newValue.second) }
    }

    /// The drop is small at rest, full size while touched or in transit.
    private var lift: CGFloat {
        CGFloat(max(press, phase(progress, 0, 0.06) * (1 - phase(progress, 0.94, 1))))
    }

    private var night: Double { phase(progress, 0, 0.36) }
    private var knobX: CGFloat {
        CGFloat(phase(progress, 0, 0.22) + phase(progress, 0.78, 0.96) - 1) * Metric.travel
    }
    /// How far the knob is from rest: drives the squash while it travels.
    private var stretch: CGFloat {
        CGFloat(sin(.pi * phase(progress, 0, 0.22)) + sin(.pi * phase(progress, 0.78, 0.96)))
    }
    private var corona: Double { phase(progress, 0.3, 0.42) * (1 - phase(progress, 0.7, 0.8)) }

    var body: some View {
        ZStack {
            track
            labels
            knob.offset(x: knobX)
            CelestialIcon(progress: progress, corona: corona).offset(x: knobX)
        }
        .frame(width: Metric.canvas.width, height: Metric.canvas.height)
        .scaleEffect(width / Metric.canvas.width)
        .frame(width: width, height: width * Metric.canvas.height / Metric.canvas.width)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        // The white glass needs a darker surface than a form row. Drawn here so it turns to night with the toggle.
        .background(rgb(184, 178, 176).mix(with: rgb(8, 8, 8), by: night))
    }

    private var track: some View {
        Capsule(style: .circular)
            .fill(rgb(168, 166, 172).mix(with: rgb(14, 14, 17), by: night))
            .overlay {
                Capsule(style: .circular).strokeBorder(.white.opacity(0.75 - 0.69 * night), lineWidth: 2.5)
            }
            .overlay {
                // Soft inner light along the rim.
                Capsule(style: .circular).strokeBorder(.white.opacity(0.55 - 0.52 * night), lineWidth: 10)
                    .blur(radius: 7).clipShape(Capsule(style: .circular))
            }
            .frame(width: Metric.track.width, height: Metric.track.height)
            .shadow(color: .white.opacity(0.45 * (1 - night)), radius: 12)
            .shadow(color: .black.opacity(0.25 + 0.25 * night), radius: 28, y: 30)
    }

    private var labels: some View {
        ZStack {
            Text(lightLabel)
                .foregroundStyle(.white.opacity(0.92))
                .opacity(1 - phase(progress, 0.05, 0.18))
                .offset(x: 102)
            Text(darkLabel)
                .foregroundStyle(rgb(112, 112, 116))
                .opacity(phase(progress, 0.82, 0.98))
                .offset(x: -104)
        }
        .font(.custom("AvenirNext-Regular", size: 64))
    }

    private var knob: some View {
        let scale = 0.82 + 0.18 * lift
        let size = CGSize(width: Metric.knob.width * scale - 14 * stretch, height: Metric.knob.height * scale + 8 * stretch)
        let shape = RoundedRectangle(cornerRadius: size.width / 2, style: .continuous)
        return ZStack {
            shape.fill(LinearGradient(
                colors: [.white.opacity(0.34 - 0.30 * night), .white.opacity(0.06 - 0.05 * night), .white.opacity(0.24 - 0.22 * night)],
                startPoint: .top, endPoint: .bottom))
            cap(size: size, top: true)
            cap(size: size, top: false)
            // Specular spot on the upper left, light only.
            Ellipse().fill(.white)
                .frame(width: 44, height: 24)
                .blur(radius: 9)
                .offset(x: -8, y: -size.height / 2 + 34)
                .opacity(1 - night)
            shape.strokeBorder(.white.opacity(0.85 - 0.70 * night), lineWidth: 2.5)
            shape.strokeBorder(.white.opacity(0.45 - 0.42 * night), lineWidth: 12)
                .blur(radius: 8).clipShape(shape)
            // The corona catches the lower right rim.
            shape.strokeBorder(
                LinearGradient(colors: [.clear, .clear, gold], startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 3)
                .opacity(corona)
        }
        .frame(width: size.width, height: size.height)
        .background {
            shape.fill(.black.opacity(0.001))
                .shadow(color: .black.opacity(0.28 + 0.3 * night), radius: 30, y: 28)
        }
    }

    /// The bulge of glass above and below the track.
    private func cap(size: CGSize, top: Bool) -> some View {
        let bounds = CGRect(origin: .zero, size: size)
        let outline = Path(roundedRect: bounds.insetBy(dx: 11, dy: 11), cornerRadius: size.width / 2 - 11, style: .continuous)
        let edge = (size.height - Metric.track.height) / 2
        let band = CGRect(x: 26, y: top ? -40 : size.height - edge, width: size.width - 52, height: edge + 40)
        let path = outline.intersection(Path(roundedRect: band, cornerRadius: 28, style: .continuous))
        return ZStack {
            path.fill(.white.opacity(0.16 - 0.14 * night))
            path.stroke(.white.opacity(0.7 - 0.6 * night), lineWidth: 2)
            path.stroke(.white.opacity(0.4 - 0.36 * night), lineWidth: 8).blur(radius: 5)
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Sun, then eclipse, then crescent moon.
private struct CelestialIcon: View {
    let progress: Double
    let corona: Double

    var body: some View {
        let rays = 1 - phase(progress, 0.16, 0.25)
        let cover = phase(progress, 0.22, 0.36)
        let moon = phase(progress, 0.7, 0.82)
        ZStack {
            // Sun rays.
            ForEach(0..<8, id: \.self) { i in
                Capsule().fill(.white)
                    .frame(width: 8, height: 16)
                    .offset(y: -28 - 11 * rays)
                    .rotationEffect(.degrees(Double(i) * 45))
                    .opacity(rays > 0.02 ? 1 : 0)
                    .scaleEffect(0.7 + 0.3 * rays)
            }
            // Corona.
            ZStack {
                Circle().stroke(gold, lineWidth: 16).blur(radius: 16)
                Circle().stroke(gold, lineWidth: 6).blur(radius: 4)
                Circle().stroke(rgb(255, 244, 220), lineWidth: 2.5)
            }
            .frame(width: 76, height: 76)
            .opacity(corona)
            // The shadowed part of the disc stays black inside the glow.
            Circle().fill(.black)
                .frame(width: 73, height: 73)
                .opacity(phase(progress, 0.3, 0.38) * (1 - phase(progress, 0.74, 0.82)))
            // Diamond-ring flare.
            Circle().fill(.white).frame(width: 16, height: 16)
                .shadow(color: .white, radius: 10).shadow(color: gold, radius: 18)
                .offset(x: 27, y: -27)
                .opacity(phase(progress, 0.4, 0.48) * (1 - phase(progress, 0.54, 0.64)))
            disc(cover: cover, moon: moon)
        }
        .frame(width: 180, height: 180)
    }

    /// One disc with a bite: the bite slides in (eclipse), then slides partly out (crescent).
    private func disc(cover: Double, moon: Double) -> some View {
        // Radius grows from sun core to eclipse disc.
        let radius = 24 + 13 * cover
        let bite = radius * (0.94 + 0.06 * cover * (1 - moon) - 0.06 * moon)
        let start = CGSize(width: -64, height: 46)
        let end = CGSize(width: 19, height: -14)
        let x = start.width * (1 - cover) + end.width * moon
        let y = start.height * (1 - cover) + end.height * moon
        return Circle().fill(.white)
            .overlay {
                Circle().frame(width: bite * 2, height: bite * 2)
                    .offset(x: x, y: y)
                    .blendMode(.destinationOut)
            }
            .compositingGroup()
            .frame(width: radius * 2, height: radius * 2)
            .shadow(color: .white.opacity(0.8 * (1 - cover) + 0.35 * moon), radius: 10)
    }
}
