import SwiftUI

struct LogoMark: View, Animatable {
    var size: CGFloat = 28
    var color: Color = .ink
    var progress: Double = 1

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        ZStack {
            ForEach(0..<LogoGeometry.ticks.count, id: \.self) { i in
                let t = tickProgress(i)
                LogoTick(points: LogoGeometry.ticks[i])
                    .stroke(color, style: StrokeStyle(lineWidth: LogoGeometry.stroke * size / LogoGeometry.box,
                                                      lineCap: .butt, lineJoin: .miter, miterLimit: 10))
                    .opacity(t)
                    .scaleEffect(1 + (1 - t) * 0.08)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("round-log")
        .accessibilityAddTraits(.isImage)
    }

    private func tickProgress(_ i: Int) -> Double {
        guard progress < 1 else { return 1 }
        let n = Double(LogoGeometry.ticks.count)
        let start = Double(i) / n * 0.8
        return min(max((progress - start) / 0.2, 0), 1)
    }
}

private struct LogoTick: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        let s = rect.width / LogoGeometry.box
        var p = Path()
        p.addLines(points.map { CGPoint(x: ($0.x - LogoGeometry.origin) * s, y: ($0.y - LogoGeometry.origin) * s) })
        return p
    }
}

private enum LogoGeometry {
    static let origin: CGFloat = 21
    static let box: CGFloat = 158
    static let stroke: CGFloat = 8.5

    static let ticks: [[CGPoint]] = [
        [.init(x: 100.0, y: 50.0), .init(x: 100.0, y: 24.0)],
        [.init(x: 118.2, y: 28.3), .init(x: 119.2, y: 47.4), .init(x: 132.2, y: 33.4)],
        [.init(x: 132.1, y: 61.7), .init(x: 148.9, y: 41.8)],
        [.init(x: 160.0, y: 56.7), .init(x: 148.5, y: 72.0), .init(x: 167.5, y: 69.7)],
        [.init(x: 149.2, y: 91.3), .init(x: 174.8, y: 86.8)],
        [.init(x: 173.8, y: 105.4), .init(x: 155.1, y: 109.7), .init(x: 171.2, y: 120.1)],
        [.init(x: 143.3, y: 125.0), .init(x: 165.8, y: 138.0)],
        [.init(x: 153.1, y: 151.6), .init(x: 136.0, y: 142.9), .init(x: 141.6, y: 161.2)],
        [.init(x: 117.1, y: 147.0), .init(x: 126.0, y: 171.4)],
        [.init(x: 107.5, y: 173.6), .init(x: 100.0, y: 156.0), .init(x: 92.5, y: 173.6)],
        [.init(x: 82.9, y: 147.0), .init(x: 74.0, y: 171.4)],
        [.init(x: 58.4, y: 161.2), .init(x: 64.0, y: 142.9), .init(x: 46.9, y: 151.6)],
        [.init(x: 56.7, y: 125.0), .init(x: 34.2, y: 138.0)],
        [.init(x: 28.8, y: 120.1), .init(x: 44.9, y: 109.7), .init(x: 26.2, y: 105.4)],
        [.init(x: 50.8, y: 91.3), .init(x: 25.2, y: 86.8)],
        [.init(x: 32.5, y: 69.7), .init(x: 51.5, y: 72.0), .init(x: 40.0, y: 56.7)],
        [.init(x: 67.9, y: 61.7), .init(x: 51.1, y: 41.8)],
        [.init(x: 67.8, y: 33.4), .init(x: 80.8, y: 47.4), .init(x: 81.8, y: 28.3)],
    ]
}

extension View {
    func logoInNavBar() -> some View {
        toolbar {
            ToolbarItem(placement: .principal) {
                LogoMark(size: 28)
            }
        }
    }
}
