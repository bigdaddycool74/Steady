import SwiftUI

/// Glowing segmented circular progress ring matching Steady's simulator & app icon.
struct SegmentedRingView: View {
    let percentage: Int?
    let segments: Int
    let lineWidth: CGFloat
    let primaryColor: Color
    let secondaryColor: Color
    let trackColor: Color
    var glowRadius: CGFloat = 6

    private var gapDegrees: Double {
        segments > 4 ? 5.0 : 10.0
    }

    private var segmentSpanDegrees: Double {
        (360.0 / Double(segments)) - gapDegrees
    }

    private var clampedFillDegrees: Double {
        guard let percentage else { return 0 }
        let clamped = max(0, min(100, percentage))
        return (Double(clamped) / 100.0) * 360.0
    }

    var body: some View {
        ZStack {
            // Background segmented track
            ForEach(0..<segments, id: \.self) { index in
                let startDeg = Double(index) * (360.0 / Double(segments)) + gapDegrees / 2.0
                let endDeg = startDeg + segmentSpanDegrees
                RingArcShape(startAngle: .degrees(startDeg - 90), endAngle: .degrees(endDeg - 90))
                    .stroke(trackColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            }

            // Active glowing segmented fill
            if percentage != nil, clampedFillDegrees > 0 {
                ForEach(0..<segments, id: \.self) { index in
                    let startDeg = Double(index) * (360.0 / Double(segments)) + gapDegrees / 2.0
                    let endDeg = startDeg + segmentSpanDegrees
                    let fillEnd = min(endDeg, clampedFillDegrees)

                    if fillEnd > startDeg + 1.0 {
                        RingArcShape(startAngle: .degrees(startDeg - 90), endAngle: .degrees(fillEnd - 90))
                            .stroke(
                                LinearGradient(
                                    colors: [primaryColor, secondaryColor],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                            )
                            .shadow(color: primaryColor.opacity(0.45), radius: glowRadius, x: 0, y: 0)
                    }
                }
            }
        }
        .padding(lineWidth / 2)
        .animation(.easeInOut(duration: 0.35), value: percentage)
    }
}

private struct RingArcShape: Shape {
    let startAngle: Angle
    let endAngle: Angle

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2.0
        path.addArc(
            center: center,
            radius: radius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: false
        )
        return path
    }
}

/// Crisp lightning bolt icon matching Steady's hero gauge and app icon.
struct SteadyBoltIcon: View {
    let primaryColor: Color
    let secondaryColor: Color
    var size: CGFloat = 24
    var glowRadius: CGFloat = 6

    var body: some View {
        Image(systemName: "bolt.fill")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(
                LinearGradient(
                    colors: [secondaryColor, primaryColor],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .shadow(color: primaryColor.opacity(0.5), radius: glowRadius, x: 0, y: 0)
    }
}

#if DEBUG
#Preview {
    ZStack {
        Color.black.ignoresSafeArea()
        SegmentedRingView(
            percentage: 78,
            segments: 4,
            lineWidth: 14,
            primaryColor: AccentTheme.teal.primary,
            secondaryColor: AccentTheme.teal.secondary,
            trackColor: Color.white.opacity(0.09)
        )
        .frame(width: 196, height: 196)
    }
}
#endif
