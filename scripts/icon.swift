import AppKit

// Draw at each icon size so a build uses only the macOS SDK.
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
for points in [16, 32, 128, 256, 512] {
    for multiplier in [1, 2] {
        let pixels = points * multiplier
        let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                            bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let scale = CGFloat(pixels) / 1024
        ctx.translateBy(x: 0, y: CGFloat(pixels))
        ctx.scaleBy(x: scale, y: -scale)
        let box = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                         cornerWidth: 188, cornerHeight: 188, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -8 * scale), blur: 25 * scale,
                      color: CGColor(gray: 0, alpha: 0.26))
        ctx.addPath(box)
        ctx.fillPath()
        ctx.restoreGState()
        ctx.addPath(box)
        ctx.clip()
        let colors = [CGColor(red: 0.03, green: 0.55, blue: 0.46, alpha: 1),
                      CGColor(red: 0.0, green: 0.25, blue: 0.25, alpha: 1)]
        ctx.drawLinearGradient(CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: [0, 1])!,
                               start: CGPoint(x: 160, y: 100), end: CGPoint(x: 760, y: 924), options: [])
        ctx.translateBy(x: 512, y: 515)
        ctx.rotate(by: -0.36)
        ctx.translateBy(x: -512, y: -515)
        ctx.setFillColor(CGColor(red: 1, green: 0.75, blue: 0.39, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: 373, y: 165, width: 122, height: 122))
        let hand = CGMutablePath()
        hand.move(to: CGPoint(x: 378, y: 550))
        hand.addLine(to: CGPoint(x: 378, y: 379))
        hand.addCurve(to: CGPoint(x: 490, y: 379), control1: CGPoint(x: 378, y: 300), control2: CGPoint(x: 490, y: 300))
        hand.addLine(to: CGPoint(x: 490, y: 464))
        hand.addCurve(to: CGPoint(x: 586, y: 484), control1: CGPoint(x: 517, y: 431), control2: CGPoint(x: 578, y: 438))
        hand.addCurve(to: CGPoint(x: 676, y: 522), control1: CGPoint(x: 622, y: 465), control2: CGPoint(x: 669, y: 480))
        hand.addCurve(to: CGPoint(x: 757, y: 589), control1: CGPoint(x: 722, y: 514), control2: CGPoint(x: 757, y: 544))
        hand.addCurve(to: CGPoint(x: 561, y: 831), control1: CGPoint(x: 763, y: 769), control2: CGPoint(x: 684, y: 831))
        hand.addCurve(to: CGPoint(x: 361, y: 749), control1: CGPoint(x: 475, y: 831), control2: CGPoint(x: 428, y: 812))
        hand.addLine(to: CGPoint(x: 255, y: 632))
        hand.addCurve(to: CGPoint(x: 328, y: 547), control1: CGPoint(x: 191, y: 558), control2: CGPoint(x: 268, y: 499))
        hand.addLine(to: CGPoint(x: 378, y: 590))
        hand.closeSubpath()
        ctx.addPath(hand)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fillPath()
        let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
        let suffix = multiplier == 2 ? "@2x" : ""
        let file = directory.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
        try rep.representation(using: .png, properties: [:])!.write(to: file)
    }
}
