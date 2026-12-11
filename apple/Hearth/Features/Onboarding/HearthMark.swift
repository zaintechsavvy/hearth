import SwiftUI

/// The web's `LogoMark`: the house outline from `MARK.house`, drawn in the 17.2 by 18 box of `MARK.bounds`. Stroke it at
/// a ninth of its width to match the web's 1.9 on its 17.2.
struct HearthMark: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / 17.2, rect.height / 18)
        let origin = CGPoint(x: rect.midX - 8.6 * scale, y: rect.midY - 9 * scale)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + (x - 7.4) * scale, y: origin.y + (y - 7.2) * scale) }
        let corner = 1.3 * scale
        var path = Path()
        path.move(to: at(8.6, 14.6))
        path.addLine(to: at(16, 8.4))
        path.addLine(to: at(23.4, 14.6))
        path.addLine(to: at(23.4, 22.7))
        path.addArc(center: at(22.1, 22.7), radius: corner, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        path.addLine(to: at(9.9, 24))
        path.addArc(center: at(9.9, 22.7), radius: corner, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        path.closeSubpath()
        return path
    }
}
