import AppKit

func drawIcon(size: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let canvas = CGFloat(size)
    ctx.translateBy(x: 0, y: canvas)
    ctx.scaleBy(x: 1, y: -1)
    draw(in: ctx, size: canvas)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func draw(in ctx: CGContext, size: CGFloat) {
    let colors = [
        CGColor(srgbRed: 0x85 / 255, green: 0x59 / 255, blue: 0xA5 / 255, alpha: 1),
        CGColor(srgbRed: 0x59 / 255, green: 0xA5 / 255, blue: 0x9A / 255, alpha: 1)
    ] as CFArray
    let gradient = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        colors: colors,
        locations: [0.10, 0.90]
    )!
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: 0, y: size / 2),
        end: CGPoint(x: size, y: size / 2),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    ctx.setFillColor(CGColor(gray: 1, alpha: 1))
    let center = CGPoint(x: size / 2, y: size / 2)
    let radius = size * 0.36
    let outer = radius * 0.30
    ctx.addPath(hexagon(center: center, radius: radius, corner: outer))
    let inner = outer - radius * 0.173
    let pitch = radius * 0.67
    for row in 0..<2 {
        for column in 0..<2 {
            let point = CGPoint(
                x: center.x + (CGFloat(column) - 0.5) * pitch,
                y: center.y + (CGFloat(row) - 0.5) * pitch
            )
            ctx.addEllipse(in: CGRect(x: point.x - outer, y: point.y - outer, width: outer * 2, height: outer * 2))
            ctx.addEllipse(in: CGRect(x: point.x - inner, y: point.y - inner, width: inner * 2, height: inner * 2))
        }
    }
    ctx.fillPath(using: .evenOdd)
}

func hexagon(center: CGPoint, radius: CGFloat, corner: CGFloat) -> CGPath {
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
    let path = CGMutablePath()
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
            startAngle: start,
            endAngle: end,
            clockwise: turn < 0
        )
    }
    path.closeSubpath()
    return path
}

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let sizes = [16, 32, 64, 128, 256, 512, 1024]
for size in sizes {
    let rep = drawIcon(size: size)
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: root.appendingPathComponent("icon_\(size).png"))
}
print("wrote \(sizes.count) icons")
