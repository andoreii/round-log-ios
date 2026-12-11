import SwiftUI

struct CountUpText: View {
    let value: Int
    var active = true
    var duration: Double = 0.7
    @State private var shown: Int?

    var body: some View {
        Text("\(shown ?? value)")
            .contentTransition(.numericText(value: Double(shown ?? value)))
            .onAppear {
                guard active, value > 0 else { return }
                shown = 0
                let steps = min(value, 28)
                for i in 1...steps {
                    let f = Double(i) / Double(steps)
                    let at = duration * (1 - pow(1 - f, 2.2)) * 0.98 + 0.05
                    DispatchQueue.main.asyncAfter(deadline: .now() + at) {
                        withAnimation(.snappy(duration: 0.18)) { shown = Int((Double(value) * f).rounded()) }
                        if i == steps { Haptics.light() }
                    }
                }
            }
            .onChange(of: value) { _, _ in shown = nil }
    }
}
