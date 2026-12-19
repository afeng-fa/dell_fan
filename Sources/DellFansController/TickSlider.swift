import SwiftUI

/// A compact track bar with visible tick marks, matching the original
/// TrackBar's 10–100 range, 5% steps and tick frequency.
struct TickSlider: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    private var tickCount: Int {
        max(Int(round(Double(range.upperBound - range.lowerBound) / Double(step))), 1)
    }

    var body: some View {
        GeometryReader { geometry in
            let inset: CGFloat = 8
            let width = max(geometry.size.width - inset * 2, 1)
            let span = max(range.upperBound - range.lowerBound, 1)
            let fraction = min(max(CGFloat(value - range.lowerBound) / CGFloat(span), 0), 1)
            let thumbX = inset + width * fraction

            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    let grooveY: CGFloat = 11
                    let groove = CGRect(x: inset, y: grooveY - 2, width: width, height: 4)
                    context.fill(
                        Path(roundedRect: groove, cornerRadius: 2),
                        with: .color(Color(nsColor: .quaternaryLabelColor))
                    )

                    let filled = CGRect(
                        x: inset,
                        y: grooveY - 2,
                        width: max(thumbX - inset, 0),
                        height: 4
                    )
                    context.fill(
                        Path(roundedRect: filled, cornerRadius: 2),
                        with: .color(Color.accentColor.opacity(0.85))
                    )

                    for index in 0...tickCount {
                        let x = inset + width * CGFloat(index) / CGFloat(tickCount)
                        let tick = CGRect(x: x - 0.5, y: 19, width: 1, height: 3)
                        context.fill(
                            Path(tick),
                            with: .color(Color(nsColor: .tertiaryLabelColor).opacity(0.75))
                        )
                    }
                }

                Circle()
                    .fill(Color.white)
                    .overlay(Circle().strokeBorder(Color.black.opacity(0.18), lineWidth: 1))
                    .shadow(color: .black.opacity(0.28), radius: 2, x: 0, y: 1)
                    .frame(width: 16, height: 16)
                    .position(x: thumbX, y: 11)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let clampedX = min(max(gesture.location.x, inset), inset + width)
                        let ratio = (clampedX - inset) / width
                        let raw = Double(range.lowerBound) + ratio * Double(span)
                        let stepped = (raw / Double(step)).rounded() * Double(step)
                        let newValue = min(max(Int(stepped), range.lowerBound), range.upperBound)
                        if newValue != value {
                            value = newValue
                        }
                    }
            )
        }
        .frame(height: 27)
        .accessibilityElement()
        .accessibilityLabel("风扇转速")
        .accessibilityValue("\(value)%")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                value = min(value + step, range.upperBound)
            case .decrement:
                value = max(value - step, range.lowerBound)
            @unknown default:
                break
            }
        }
    }
}
