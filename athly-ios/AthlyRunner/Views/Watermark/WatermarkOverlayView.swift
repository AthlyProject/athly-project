import SwiftUI

/// The watermark laid over the photo. The same view serves the live preview and the
/// full-resolution composition (`WatermarkRenderer` + `ImageRenderer`): everything is sized by
/// `scale`, relative to a reference width, so the layout is identical at any size.
///
/// It draws its own shade so the composed photo reads the same as the preview.
struct WatermarkOverlayView: View {
    let style: WatermarkStyle
    let data: WatermarkData

    /// Reference width (the photo frame on an iPhone). `scale = actual width / reference`.
    private let referenceWidth: CGFloat = 361

    var body: some View {
        GeometryReader { geo in
            let scale = max(geo.size.width / referenceWidth, 0.1)
            ZStack {
                shade
                content(scale: scale, size: geo.size)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    /// Dark at the top for the wordmark, clear through the middle, dark under the numbers.
    private var shade: some View {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0.45), location: 0),
                .init(color: .black.opacity(0), location: 0.28),
                .init(color: .black.opacity(0), location: 0.46),
                .init(color: .black.opacity(style == .route ? 0.35 : 0.72), location: 1)
            ],
            startPoint: .top, endPoint: .bottom
        )
    }

    private var showsRoute: Bool { style != .minimal && data.hasRoute }
    /// "Só rota" without a route would be an empty photo; fall back to the numbers.
    private var showsStats: Bool { style != .route || !data.hasRoute }

    private func content(scale: CGFloat, size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            brand(scale: scale)

            Spacer(minLength: 0)
            if showsRoute {
                RouteTraceShape(coordinates: data.routeCoordinates)
                    .stroke(.white, style: StrokeStyle(lineWidth: 5 * scale, lineCap: .round, lineJoin: .round))
                    .overlay { routeEnds(scale: scale) }
                    .aspectRatio(360.0 / 230.0, contentMode: .fit)
                    .frame(width: size.width * (style == .route ? 0.86 : 0.72) - 40 * scale)
                    .frame(maxWidth: .infinity)
                    .shadow(color: .black.opacity(0.35), radius: 6 * scale)
            }
            Spacer(minLength: 0)

            if showsStats {
                stats(scale: scale)
            }
        }
        .padding(20 * scale)
        .foregroundStyle(.white)
    }

    private func brand(scale: CGFloat) -> some View {
        HStack(spacing: 6 * scale) {
            Image("AthlyLogo")
                .resizable()
                .scaledToFit()
                .frame(height: 18 * scale)
            Text("ATHLY")
                .font(.custom("SpaceGrotesk-Bold", size: 15 * scale))
                .tracking(4.2 * scale)
        }
        .shadow(color: .black.opacity(0.35), radius: 4 * scale)
    }

    /// Start and finish marked as small white dots on the trace.
    private func routeEnds(scale: CGFloat) -> some View {
        GeometryReader { proxy in
            let points = RouteTraceShape.endpoints(of: data.routeCoordinates, in: CGRect(origin: .zero, size: proxy.size))
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                Circle()
                    .fill(.white)
                    .frame(width: 10 * scale, height: 10 * scale)
                    .position(point)
            }
        }
    }

    private func stats(scale: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 4 * scale) {
                Text(data.formattedDistance)
                    .font(.custom("JetBrainsMono-Bold", size: (style == .minimal ? 40 : 56) * scale))
                Text("km")
                    .font(.custom("JetBrainsMono-Bold", size: 22 * scale))
            }
            .lineLimit(1)
            Text("\(data.formattedDuration)  ·  \(data.formattedPace) /km")
                .font(.custom("JetBrainsMono-SemiBold", size: 16 * scale))
                .padding(.top, 8 * scale)
            if style == .full {
                Text("Athly · \(data.formattedDate)")
                    .font(.custom("SpaceGrotesk-Regular", size: 13 * scale))
                    .foregroundStyle(.white.opacity(0.82))
                    .padding(.top, 2 * scale)
            }
        }
        .shadow(color: .black.opacity(0.3), radius: 4 * scale)
    }
}
