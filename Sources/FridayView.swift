import SwiftUI

/// Full-screen FRIDAY HUD. Rings breathe with the mic, amber while thinking, teal while
/// the glasses speak. One big centre target starts and stops the conversation.
struct FridayView: View {
    @StateObject private var friday = Friday()
    @Environment(\.dismiss) private var dismiss
    @State private var appeared = false

    private let teal = Color(red: 0.37, green: 0.92, blue: 0.83)
    private let amber = Color(red: 1.0, green: 0.72, blue: 0.29)

    private var hue: Color {
        switch friday.phase {
        case .thinking: return amber
        case .speaking: return teal
        default: return teal
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            reactor
                .allowsHitTesting(false)
            VStack(spacing: 0) {
                header
                Spacer(minLength: 0)
                transcript
                    .frame(maxHeight: 220)
                Spacer(minLength: 0)
                target
                    .padding(.bottom, 34)
                footer
                    .padding(.bottom, 18)
            }
            .padding(.horizontal, 20)
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            appeared = true
            friday.primeSession()
        }
        .onDisappear { friday.cancel() }
        .gesture(
            DragGesture(minimumDistance: 30)
                .onEnded { if $0.translation.height > 90 { friday.cancel(); dismiss() } }
        )
    }

    private var header: some View {
        HStack {
            Button { friday.cancel(); dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 38, height: 38)
                    .background(.ultraThinMaterial, in: Circle())
            }
            Spacer()
            VStack(spacing: 3) {
                Text("JARVIS")
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(4)
                    .foregroundStyle(.white.opacity(0.85))
                Text(statusLine)
                    .font(.system(size: 11, weight: .medium))
                    .tracking(0.6)
                    .foregroundStyle(hue.opacity(0.8))
            }
            Spacer()
            Button {
                friday.handsFree.toggle()
                Haptics.tap()
            } label: {
                Image(systemName: friday.handsFree ? "infinity" : "hand.tap")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(friday.handsFree ? hue : .white.opacity(0.6))
                    .frame(width: 38, height: 38)
                    .background(.ultraThinMaterial, in: Circle())
            }
        }
        .padding(.top, 10)
    }

    private var statusLine: String {
        if let fault = friday.fault { return fault.uppercased() }
        switch friday.phase {
        case .idle: return friday.handsFree ? "TAP THE CORE" : "HANDS FREE OFF"
        case .listening: return "LISTENING"
        case .thinking: return "WORKING"
        case .speaking: return "SPEAKING"
        }
    }

    @ViewBuilder private var transcript: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !friday.heard.isEmpty {
                Text(friday.heard)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(3)
            }
            if !friday.said.isEmpty {
                ScrollView {
                    Text(friday.said)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(.white.opacity(0.95))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let fault = friday.fault {
                Text(fault)
                    .font(.system(size: 13))
                    .foregroundStyle(amber.opacity(0.9))
            }
        }
        .animation(.easeOut(duration: 0.2), value: friday.said)
        .animation(.easeOut(duration: 0.2), value: friday.heard)
    }

    private var target: some View {
        Button {
            switch friday.phase {
            case .idle: friday.start()
            case .listening: friday.finishListening()
            case .thinking: break
            case .speaking: friday.stopSpeaking()
            }
        } label: {
            ZStack {
                Circle()
                    .fill(hue.opacity(0.10))
                    .frame(width: coreSize, height: coreSize)
                    .blur(radius: 18)
                Circle()
                    .strokeBorder(hue.opacity(0.55), lineWidth: 1.5)
                    .frame(width: 96, height: 96)
                Circle()
                    .trim(from: 0, to: friday.phase == .thinking ? 0.72 : 1)
                    .stroke(hue.opacity(0.9), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .frame(width: 74, height: 74)
                    .rotationEffect(.degrees(friday.phase == .thinking ? 180 : 0))
                Image(systemName: glyph)
                    .font(.system(size: 27, weight: .light))
                    .foregroundStyle(hue)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: 170, height: 170)
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: friday.level)
        .animation(.easeInOut(duration: 0.25), value: friday.phase)
    }

    private var coreSize: CGFloat {
        let base: CGFloat = 104
        return base + friday.level * 60
    }

    private var glyph: String {
        switch friday.phase {
        case .idle: return "waveform"
        case .listening: return "stop.fill"
        case .thinking: return "ellipsis"
        case .speaking: return "speaker.wave.2.fill"
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Image(systemName: friday.route.lowercased().contains("phone") ? "iphone" : "eyeglasses")
                .font(.system(size: 11))
            Text(friday.route.isEmpty ? "GLASSES" : friday.route.uppercased())
                .font(.system(size: 10, weight: .medium))
                .tracking(1.6)
        }
        .foregroundStyle(.white.opacity(0.35))
    }

    // MARK: HUD

    private var reactor: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !appeared)) { context in
            Canvas { ctx, size in
                draw(&ctx, size: size, t: context.date.timeIntervalSinceReferenceDate)
            }
        }
        .opacity(appeared ? 1 : 0)
        .ignoresSafeArea()
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, t: Double) {
        let mid = CGPoint(x: size.width / 2, y: size.height * 0.52)
        let pulse: Double = friday.phase == .idle ? 0.5 + 0.5 * sin(t * 0.9) : 1
        let level = Double(friday.level)

        for i in 0..<4 {
            let r: Double = 128 + Double(i) * 46 + level * 40
            let rect = CGRect(x: mid.x - r, y: mid.y - r, width: r * 2, height: r * 2)
            var ring = Path()
            ring.addEllipse(in: rect)
            let alpha: Double = (0.16 - Double(i) * 0.03) * pulse
            let dash: CGFloat = i % 2 == 0 ? 9 : 5
            ctx.stroke(ring,
                       with: .color(hue.opacity(alpha)),
                       style: StrokeStyle(lineWidth: 1, dash: [2, dash]))
        }

        let ir: Double = 176
        var inner = Path()
        inner.addEllipse(in: CGRect(x: mid.x - ir, y: mid.y - ir, width: ir * 2, height: ir * 2))
        ctx.stroke(inner, with: .color(hue.opacity(0.05)), lineWidth: 0.6)

        let sweep = Angle.degrees(t * 26)
        var arc = Path()
        arc.addArc(center: mid, radius: 152,
                   startAngle: sweep, endAngle: sweep + .degrees(52), clockwise: false)
        ctx.stroke(arc, with: .color(hue.opacity(0.28)), lineWidth: 2)

        let band = t.truncatingRemainder(dividingBy: 5) / 5
        var scan = Path()
        scan.addEllipse(in: CGRect(x: mid.x - 210, y: mid.y - 210, width: 420, height: 420))
        ctx.stroke(scan, with: .color(hue.opacity(0.05 * (1 - band))), lineWidth: 1)

        for i in 0..<5 {
            let a = t * 0.5 + Double(i) * (.pi * 2 / 5)
            let rr = 232 + 4 * sin(t * 1.7 + Double(i))
            let px = mid.x + cos(a) * rr
            let py = mid.y + sin(a) * rr
            var dot = Path()
            dot.addEllipse(in: CGRect(x: px - 2, y: py - 2, width: 4, height: 4))
            ctx.fill(dot, with: .color(hue.opacity(0.3)))
        }
    }
}
