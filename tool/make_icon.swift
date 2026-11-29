// Генератор иконки приложения «Слово»: лист тетради с линовкой,
// красным полем и синей дугой-«С». Запуск: swift tool/make_icon.swift <out.png>
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { fatalError("no context") }

func rgba(_ hex: UInt32, _ alpha: CGFloat) -> CGColor {
    CGColor(
        colorSpace: colorSpace,
        components: [
            CGFloat((hex >> 16) & 0xFF) / 255,
            CGFloat((hex >> 8) & 0xFF) / 255,
            CGFloat(hex & 0xFF) / 255,
            alpha,
        ]
    )!
}

let inkBlue: UInt32 = 0x2743A6
let penRed: UInt32 = 0xC0303A

// Лист
ctx.setFillColor(rgba(0xFEFDFA, 1))
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

// Линовка
ctx.setStrokeColor(rgba(inkBlue, 0.10))
ctx.setLineWidth(4)
for y in stride(from: 130, through: size - 40, by: 96) {
    ctx.move(to: CGPoint(x: 70, y: CGFloat(y)))
    ctx.addLine(to: CGPoint(x: CGFloat(size - 50), y: CGFloat(y)))
    ctx.strokePath()
}

// Красное поле
ctx.setStrokeColor(rgba(penRed, 0.32))
ctx.setLineWidth(9)
ctx.move(to: CGPoint(x: 150, y: 0))
ctx.addLine(to: CGPoint(x: 150, y: CGFloat(size)))
ctx.strokePath()

// Синяя дуга-«С»
let center = CGPoint(x: 585, y: 512)
let radius: CGFloat = 235
let arc = CGMutablePath()
arc.addArc(center: center, radius: radius,
           startAngle: .pi * 0.28, endAngle: .pi * 1.72, clockwise: false)
ctx.addPath(arc)
ctx.setStrokeColor(rgba(inkBlue, 1))
ctx.setLineWidth(96)
ctx.setLineCap(.round)
ctx.strokePath()

let image = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(
    URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil
)!
CGImageDestinationAddImage(dest, image, nil)
CGImageDestinationFinalize(dest)
print("written: \(out)")
