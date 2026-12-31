// Regenerates both apps' icons: swift icon.swift
import AppKit
import ImageIO

typealias P = CGPoint
let ink = NSColor(white: 0.06, alpha: 1)

func half(_ start: P, _ curves: [(P, P, P)], mirrored: Bool) -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: start)
    for c in curves { path.curve(to: c.2, controlPoint1: c.0, controlPoint2: c.1) }
    if mirrored {
        path.transform(using: AffineTransform(translationByX: 1024, byY: 0).scaledX(-1))
    }
    return path
}

extension AffineTransform {
    func scaledX(_ x: CGFloat) -> AffineTransform { var t = self; t.scale(x: x, y: 1); return t }
}

func symmetric(_ start: P, _ curves: [(P, P, P)], _ draw: (NSBezierPath) -> Void) {
    for m in [false, true] { draw(half(start, curves, mirrored: m)) }
}

func scroll(center: P, radius: CGFloat, turns: CGFloat, from: CGFloat, clockwise: Bool) -> [P] {
    (0...80).map { i in
        let t = CGFloat(i) / 80, a = from + (clockwise ? -1 : 1) * t * turns * 2 * .pi, r = radius * (1 - 0.88 * t)
        return P(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
    }
}

func strokeBoth(_ points: [P], width: CGFloat) {
    for m in [false, true] {
        let path = NSBezierPath()
        for (i, p) in points.enumerated() {
            let q = P(x: m ? 1024 - p.x : p.x, y: p.y)
            if i == 0 { path.move(to: q) } else { path.line(to: q) }
        }
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }
}

func line(_ a: P, _ c1: P, _ c2: P, _ b: P, width: CGFloat) {
    symmetric(a, [(c1, c2, b)]) { $0.lineWidth = width; $0.lineCapStyle = .round; $0.stroke() }
}

func skull(detailed: Bool) {
    let outline = NSBezierPath()
    let right: [(P, P, P)] = [
        (P(x: 640, y: 872), P(x: 738, y: 790), P(x: 736, y: 668)),
        (P(x: 735, y: 626), P(x: 712, y: 606), P(x: 710, y: 578)),
        (P(x: 709, y: 556), P(x: 732, y: 540), P(x: 722, y: 508)),
        (P(x: 712, y: 478), P(x: 664, y: 484), P(x: 640, y: 446)),
        (P(x: 624, y: 420), P(x: 628, y: 384), P(x: 608, y: 354)),
        (P(x: 590, y: 328), P(x: 552, y: 322), P(x: 512, y: 322)),
    ]
    let starts = [P(x: 512, y: 872)] + right.map(\.2)
    outline.move(to: starts[0])
    for c in right { outline.curve(to: c.2, controlPoint1: c.0, controlPoint2: c.1) }
    for (i, c) in right.enumerated().reversed() {
        outline.curve(to: P(x: 1024 - starts[i].x, y: starts[i].y),
                      controlPoint1: P(x: 1024 - c.1.x, y: c.1.y), controlPoint2: P(x: 1024 - c.0.x, y: c.0.y))
    }
    outline.close()
    NSGradient(colors: [NSColor(red: 0.99, green: 0.98, blue: 0.95, alpha: 1), NSColor(red: 0.78, green: 0.75, blue: 0.69, alpha: 1)])!
        .draw(in: outline, angle: -90)

    ink.setFill()
    ink.setStroke()
    // Sockets: heavy brow, tilted down and outwards.
    symmetric(P(x: 542, y: 598), [
        (P(x: 552, y: 634), P(x: 590, y: 652), P(x: 628, y: 644)),
        (P(x: 670, y: 636), P(x: 694, y: 606), P(x: 688, y: 566)),
        (P(x: 682, y: 524), P(x: 640, y: 508), P(x: 604, y: 516)),
        (P(x: 562, y: 526), P(x: 534, y: 560), P(x: 542, y: 598)),
    ]) { $0.fill() }
    // Nose.
    symmetric(P(x: 512, y: 560), [
        (P(x: 522, y: 536), P(x: 554, y: 494), P(x: 550, y: 464)),
        (P(x: 546, y: 444), P(x: 522, y: 456), P(x: 512, y: 482)),
    ]) { $0.fill() }

    if !detailed {
        for x: CGFloat in [0, 44, 80] { strokeBoth([P(x: 512 + x, y: 420), P(x: 512 + x, y: 352)], width: 14) }
        return
    }

    // Hollow cheeks.
    symmetric(P(x: 700, y: 500), [
        (P(x: 668, y: 496), P(x: 636, y: 478), P(x: 622, y: 432)),
        (P(x: 632, y: 446), P(x: 668, y: 476), P(x: 700, y: 500)),
    ]) { $0.fill() }

    // Teeth: rounded crowns either side of the bite.
    let bite = { (x: CGFloat) in 390 + x * x * 0.0011 }
    let edges: [CGFloat] = [0, 29, 55, 78, 97]
    strokeBoth((0...24).map { let x = CGFloat($0) * 4.2; return P(x: 512 + x, y: bite(x)) }, width: 6)
    for (l, r) in zip(edges, edges.dropFirst()) {
        let mid = (l + r) / 2, w = r - l, tall = 34 - l * 0.12
        line(P(x: 512 + r, y: bite(r)), P(x: 512 + r, y: bite(r) + tall), P(x: 512 + r - 2, y: bite(r) + tall), P(x: 512 + mid, y: bite(mid) + tall + w * 0.2), width: 4.5)
        line(P(x: 512 + l, y: bite(l)), P(x: 512 + l, y: bite(l) + tall), P(x: 512 + l + 2, y: bite(l) + tall), P(x: 512 + mid, y: bite(mid) + tall + w * 0.2), width: 4.5)
        line(P(x: 512 + r, y: bite(r)), P(x: 512 + r, y: bite(r) - tall), P(x: 512 + r - 2, y: bite(r) - tall), P(x: 512 + mid, y: bite(mid) - tall - w * 0.1), width: 4.5)
        line(P(x: 512 + l, y: bite(l)), P(x: 512 + l, y: bite(l) - tall), P(x: 512 + l + 2, y: bite(l) - tall), P(x: 512 + mid, y: bite(mid) - tall - w * 0.1), width: 4.5)
    }

    // Engraved shading at the temples and brow.
    for i in 0..<5 {
        let t = CGFloat(i)
        line(P(x: 730 - t * 1.5, y: 700 - t * 13), P(x: 716 - t, y: 700 - t * 13), P(x: 704, y: 694 - t * 12), P(x: 690 + t * 2, y: 682 - t * 9), width: 3.5)
    }
    line(P(x: 534, y: 618), P(x: 552, y: 660), P(x: 610, y: 676), P(x: 664, y: 652), width: 4)
    line(P(x: 526, y: 600), P(x: 520, y: 640), P(x: 520, y: 656), P(x: 530, y: 676), width: 4)

    // Baroque scrollwork climbing from the brow to the crown.
    line(P(x: 512, y: 684), P(x: 556, y: 690), P(x: 610, y: 690), P(x: 640, y: 724), width: 7)
    strokeBoth(scroll(center: P(x: 612, y: 738), radius: 31, turns: 1.5, from: -.pi * 0.15, clockwise: false), width: 6)
    line(P(x: 640, y: 724), P(x: 672, y: 716), P(x: 690, y: 726), P(x: 696, y: 752), width: 5)
    strokeBoth(scroll(center: P(x: 680, y: 752), radius: 16, turns: 1.2, from: 0, clockwise: false), width: 4.5)
    line(P(x: 512, y: 700), P(x: 536, y: 724), P(x: 566, y: 744), P(x: 562, y: 782), width: 6)
    strokeBoth(scroll(center: P(x: 541, y: 782), radius: 21, turns: 1.4, from: 0, clockwise: false), width: 5)
    line(P(x: 562, y: 768), P(x: 590, y: 784), P(x: 610, y: 796), P(x: 636, y: 788), width: 4.5)
    strokeBoth(scroll(center: P(x: 632, y: 802), radius: 14, turns: 1.1, from: -.pi * 0.4, clockwise: false), width: 4)
    symmetric(P(x: 512, y: 756), [(P(x: 524, y: 738), P(x: 524, y: 722), P(x: 512, y: 702))]) { $0.fill() }
    symmetric(P(x: 512, y: 846), [(P(x: 526, y: 830), P(x: 526, y: 818), P(x: 512, y: 802))]) { $0.fill() }
}

func drawArt() {
    skull(detailed: true)
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    let text = NSAttributedString(string: "Tweak Q", attributes: [
        .font: NSFont(name: "Didot-Bold", size: 132)!, .paragraphStyle: style, .kern: 4,
        .foregroundColor: NSColor(red: 0.96, green: 0.94, blue: 0.90, alpha: 1),
    ])
    text.draw(in: NSRect(x: 100, y: 142, width: 824, height: 175))
}

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let base = NSAffineTransform()
    base.scale(by: CGFloat(px) / 1024)
    base.concat()
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(white: 0.17, alpha: 1), ending: NSColor(white: 0.03, alpha: 1))!.draw(in: tile, angle: -90)

    // Lettering and filigree turn to mush below 64 px, so small sizes get a larger, plain skull.
    if px < 64 {
        let t = NSAffineTransform()
        t.translateX(by: 512, yBy: 512)
        t.scale(by: 1.25)
        t.translateX(by: -512, yBy: -597)
        t.concat()
        skull(detailed: false)
    } else {
        drawArt()
    }
    return rep.representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("TweakQ.iconset")
try? FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try! render(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try! render(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let tool = try! Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", set.path, "-o", "AppIcon.icns"])
tool.waitUntilExit()

// iPhone icons fill the whole square and can't be transparent; iOS rounds the corners.
let phone = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
NSGraphicsContext.current = NSGraphicsContext(cgContext: phone, flipped: false)
NSGradient(starting: NSColor(white: 0.17, alpha: 1), ending: NSColor(white: 0.03, alpha: 1))!.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024), angle: -90)
let art = NSAffineTransform()
art.translateX(by: 512, yBy: 512)
art.scale(by: 1.2)
art.translateX(by: -512, yBy: -512)
art.concat()
drawArt()
let file = URL(fileURLWithPath: "ios/TweakQRemote/Assets.xcassets/AppIcon.appiconset/icon.png") as CFURL
let image = CGImageDestinationCreateWithURL(file, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(image, phone.makeImage()!, nil)
exit(CGImageDestinationFinalize(image) ? tool.terminationStatus : 1)
