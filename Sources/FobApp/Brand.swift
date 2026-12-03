import AppKit
import SwiftUI

enum Brand {
    static let purple = Color(red: 0x85 / 255, green: 0x59 / 255, blue: 0xA5 / 255)
    static let teal = Color(red: 0x59 / 255, green: 0xA5 / 255, blue: 0x9A / 255)

    static var gradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: purple, location: 0.10),
                .init(color: teal, location: 0.90)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

/// White hexagon with a 2×2 grid of rings cut out. Used beside the window title and in the menu bar.
struct KeyFobMark: View {
    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)
            let center = CGPoint(x: origin.x + side / 2, y: origin.y + side / 2)
            var mark = Path()
            let radius = side * 0.44
            let outer = radius * 0.30
            mark.addPath(hexagon(center: center, radius: radius, corner: outer))
            let inner = outer - radius * 0.173
            let pitch = radius * 0.67
            for row in 0..<2 {
                for column in 0..<2 {
                    let point = CGPoint(
                        x: center.x + (CGFloat(column) - 0.5) * pitch,
                        y: center.y + (CGFloat(row) - 0.5) * pitch
                    )
                    mark.addEllipse(in: CGRect(x: point.x - outer, y: point.y - outer, width: outer * 2, height: outer * 2))
                    mark.addEllipse(in: CGRect(x: point.x - inner, y: point.y - inner, width: inner * 2, height: inner * 2))
                }
            }
            context.fill(mark, with: .foreground, style: FillStyle(eoFill: true))
        }
    }
}

private func hexagon(center: CGPoint, radius: CGFloat, corner: CGFloat) -> Path {
    let vertices = (0..<6).map { index in
        let angle = CGFloat(index) * .pi / 3
        return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }
    let tangent = corner / CGFloat(3).squareRoot()
    let inset = corner * 2 / CGFloat(3).squareRoot()
    func approach(_ from: CGPoint, _ toward: CGPoint) -> CGPoint {
        let dx = toward.x - from.x
        let dy = toward.y - from.y
        let length = hypot(dx, dy)
        return CGPoint(x: from.x + dx / length * tangent, y: from.y + dy / length * tangent)
    }
    var path = Path()
    for index in 0..<6 {
        let current = vertices[index]
        let previous = vertices[(index + 5) % 6]
        let next = vertices[(index + 1) % 6]
        let incoming = approach(current, previous)
        let outgoing = approach(current, next)
        let inwardX = center.x - current.x
        let inwardY = center.y - current.y
        let inward = hypot(inwardX, inwardY)
        let arcCenter = CGPoint(
            x: current.x + inwardX / inward * inset,
            y: current.y + inwardY / inward * inset
        )
        if index == 0 {
            path.move(to: incoming)
        } else {
            path.addLine(to: incoming)
        }
        let start = atan2(incoming.y - arcCenter.y, incoming.x - arcCenter.x)
        let end = atan2(outgoing.y - arcCenter.y, outgoing.x - arcCenter.x)
        var turn = end - start
        if turn > .pi { turn -= 2 * .pi }
        if turn < -.pi { turn += 2 * .pi }
        path.addArc(
            center: arcCenter,
            radius: corner,
            startAngle: Angle(radians: start),
            endAngle: Angle(radians: end),
            clockwise: turn < 0
        )
    }
    path.closeSubpath()
    return path
}

enum KeyFobArtwork {
    @MainActor
    static func menuBarImage() -> NSImage {
        // A hair under WakeBridge's 17pt circle, so the wider hexagon matches its size in the tray.
        let hexagonHeight = 0.44 * CGFloat(3).squareRoot()
        let side = 15.5 / hexagonHeight
        let renderer = ImageRenderer(
            content: KeyFobMark()
                .frame(width: side, height: side)
                .foregroundStyle(.black)
        )
        renderer.scale = 2
        let image = renderer.nsImage ?? NSImage(size: NSSize(width: side, height: side))
        image.isTemplate = true
        image.size = NSSize(width: side, height: side)
        return image
    }
}

struct IconTile: View {
    var icon: String
    var size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.38, style: .continuous)
                .fill(Brand.gradient.opacity(0.18))
            FobGlyph(icon: icon, size: size, fallback: .pc)
        }
    }
}

struct RemoveAutomaticTitle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.toolbar(removing: .title)
        } else {
            content
        }
    }
}

struct WindowTitleHider: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        TitleWindowView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let window = nsView.window else { return }
        window.titleVisibility = .hidden
        window.title = "Fob"
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
    }
}

private final class TitleWindowView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.titleVisibility = .hidden
        window?.title = "Fob"
        window?.titlebarAppearsTransparent = true
        window?.titlebarSeparatorStyle = .none
    }
}
