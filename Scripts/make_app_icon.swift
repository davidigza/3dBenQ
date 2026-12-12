import AppKit

let icon = NSImage(size: NSSize(width: 1024, height: 1024), flipped: false) { _ in
    let body = NSBezierPath(roundedRect: NSRect(x: 80, y: 80, width: 864, height: 864),
                            xRadius: 190, yRadius: 190)
    NSGradient(starting: NSColor(srgbRed: 0.18, green: 0.24, blue: 0.35, alpha: 1),
               ending: NSColor(srgbRed: 0.07, green: 0.10, blue: 0.17, alpha: 1))?
        .draw(in: body, angle: -90)
    for (x, color) in [
        (210.0, NSColor(srgbRed: 0.21, green: 0.85, blue: 0.77, alpha: 1)),
        (453.0, NSColor(srgbRed: 0.98, green: 0.61, blue: 0.23, alpha: 1))
    ] {
        let lens = NSBezierPath(roundedRect: NSRect(x: x, y: 346, width: 360, height: 332),
                                xRadius: 58, yRadius: 58)
        color.withAlphaComponent(0.20).setFill()
        lens.fill()
        color.setStroke()
        lens.lineWidth = 28
        lens.stroke()
    }
    return true
}
let output = URL(fileURLWithPath: CommandLine.arguments[1])
guard let tiff = icon.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("No se pudo generar el icono")
}
try png.write(to: output)
