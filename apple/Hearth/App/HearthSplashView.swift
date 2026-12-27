import SwiftUI
import UIKit

/// Picks up from the system launch screen, whose `LaunchBackground` and centred `LaunchMark` its first frame repeats, holds
/// until the home is `ready` (at most `longestHold`), then winds the mark in and bursts it open, its outline framing a
/// window onto the app. The app beneath stays still: animating its scale redraws every glass surface on each frame.
struct HearthSplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let ready: () -> Bool
    let onFinish: () -> Void
    @State private var bursting = false

    private static let longestHold = Duration.milliseconds(1500)

    var body: some View {
        LaunchRevealView(bursting: bursting, onFinish: onFinish)
            .ignoresSafeArea()
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            .task { await run() }
    }

    private func run() async {
        let deadline = ContinuousClock.now + Self.longestHold
        while !ready(), ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(16)) }
        if reduceMotion { withAnimation(.easeOut(duration: 0.25)) { onFinish() } } else { bursting = true }
    }
}

private struct LaunchRevealView: UIViewRepresentable {
    let bursting: Bool
    let onFinish: () -> Void

    func makeUIView(context: Context) -> LaunchReveal { LaunchReveal() }

    func updateUIView(_ view: LaunchReveal, context: Context) {
        if bursting { view.burst(then: onFinish) }
    }
}

/// The launch background and mark as Core Animation layers. The burst is one keyframed scale of the mark's layer, which
/// the render server runs by itself, so it keeps its frames however busy the main thread is drawing the first home.
final class LaunchReveal: UIView {
    private static let windUp: TimeInterval = 0.15
    private static let burst: TimeInterval = 0.35

    private let mark = CALayer()
    /// The background, with the mark's window cut out of it.
    private let cover = CAShapeLayer()
    /// Fills the window with the background until the burst, reaching under the outline so no seam shows at its edge.
    private let plug = CAShapeLayer()
    private let outline = CAGradientLayer()
    private var finish: (() -> Void)?
    private var started = false

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        mark.bounds = CGRect(origin: .zero, size: LaunchMarkPath.box)
        cover.fillRule = .evenOdd
        plug.path = LaunchMarkPath.outer
        let shape = CAShapeLayer()
        shape.path = LaunchMarkPath.outline
        shape.fillRule = .evenOdd
        outline.frame = mark.bounds
        outline.mask = shape
        outline.colors = LaunchMarkPath.gradient.map(\.color)
        outline.locations = LaunchMarkPath.gradient.map { NSNumber(value: $0.y / LaunchMarkPath.box.height) }
        for layer in [cover, plug, outline] { mark.addSublayer(layer) }
        layer.addSublayer(mark)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mark.position = CGPoint(x: bounds.midX, y: bounds.midY)
        let reach = max(bounds.width, bounds.height)
        let background = CGMutablePath()
        background.addRect(mark.bounds.insetBy(dx: -reach, dy: -reach))
        background.addPath(LaunchMarkPath.inner)
        cover.path = background
        let color = UIColor(named: "LaunchBackground")?.resolvedColor(with: traitCollection).cgColor
        cover.fillColor = color
        plug.fillColor = color
        CATransaction.commit()
        start()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        start()
    }

    /// Winds the mark in, then grows it until its window covers the screen, the window opening as the growth starts. Asked
    /// before the view is laid out, it starts once it is.
    func burst(then finish: @escaping () -> Void) {
        guard self.finish == nil else { return }
        self.finish = finish
        start()
    }

    private func start() {
        guard let finish, !started, window != nil, !bounds.isEmpty else { return }
        started = true
        let end = hypot(bounds.width, bounds.height) / 2 / LaunchMarkPath.windowRadius
        let total = Self.windUp + Self.burst
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock(finish)
        let scale = CAKeyframeAnimation(keyPath: "transform.scale")
        scale.values = [1, 0.88, end]
        scale.keyTimes = [0, NSNumber(value: Self.windUp / total), 1]
        scale.timingFunctions = [CAMediaTimingFunction(name: .easeInEaseOut),
                                 CAMediaTimingFunction(controlPoints: 0.7, 0, 0.84, 0)]
        scale.duration = total
        mark.transform = CATransform3DMakeScale(end, end, 1)
        mark.add(scale, forKey: "burst")
        let hold = CABasicAnimation(keyPath: "opacity")
        hold.fromValue = 1
        hold.toValue = 1
        hold.duration = Self.windUp
        plug.opacity = 0
        plug.add(hold, forKey: "hold")
        CATransaction.commit()
    }
}

/// `LaunchMark` traced as vectors in the points of its 96pt image: its outline is the outer house less the inner one, each a
/// rounded pentagon, filled with the image's vertical gradient. Redraw `LaunchMark` and these must be traced again.
@MainActor
enum LaunchMarkPath {
    nonisolated static let box = CGSize(width: 96, height: 96)
    /// The radius of the largest circle about the mark's centre inside the inner house, the window the burst opens.
    static let windowRadius: CGFloat = 21.5

    private struct House {
        var side: CGFloat
        var bottom: CGFloat
        var apex: CGFloat
        var eave: CGFloat
        var radii: (apex: CGFloat, eave: CGFloat, bottom: CGFloat)

        func add(to path: CGMutablePath) {
            let left = side, right = box.width - side, middle = box.width / 2
            path.move(to: CGPoint(x: middle, y: bottom))
            path.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right, y: eave), radius: radii.bottom)
            path.addArc(tangent1End: CGPoint(x: right, y: eave), tangent2End: CGPoint(x: middle, y: apex), radius: radii.eave)
            path.addArc(tangent1End: CGPoint(x: middle, y: apex), tangent2End: CGPoint(x: left, y: eave), radius: radii.apex)
            path.addArc(tangent1End: CGPoint(x: left, y: eave), tangent2End: CGPoint(x: left, y: bottom), radius: radii.eave)
            path.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: middle, y: bottom), radius: radii.bottom)
            path.closeSubpath()
        }
    }

    private static let outerHouse = House(side: 11.342, bottom: 85.034, apex: 7.229, eave: 38.764, radii: (14.1, 9.8, 11.3))
    private static let innerHouse = House(side: 20.212, bottom: 75.685, apex: 18.58, eave: 43.925, radii: (10.567, 8.333, 6.4))

    static let outer = path(outerHouse)
    static let inner = path(innerHouse)
    static let outline = path(outerHouse, innerHouse)

    static let gradient: [(y: CGFloat, color: CGColor)] = [
        (11.723, CGColor(srgbRed: 249.14 / 255, green: 251.28 / 255, blue: 252.68 / 255, alpha: 1)),
        (49.833, CGColor(srgbRed: 230.05 / 255, green: 239.05 / 255, blue: 245.04 / 255, alpha: 1)),
        (85.033, CGColor(srgbRed: 194.79 / 255, green: 208.37 / 255, blue: 217.45 / 255, alpha: 1)),
    ]

    private static func path(_ houses: House...) -> CGPath {
        let path = CGMutablePath()
        for house in houses { house.add(to: path) }
        return path
    }
}
