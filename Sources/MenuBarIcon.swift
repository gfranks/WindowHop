import AppKit

/// The logo reduced to a one-color glyph: a window with rabbit ears.
func menuBarIcon() -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor.black.set()
        for (x, tilt) in [(6.2, 8.0), (11.8, -8.0)] {
            let ear = NSBezierPath(roundedRect: NSRect(x: -1.4, y: 0, width: 2.8, height: 7), xRadius: 1.4, yRadius: 1.4)
            var t = AffineTransform(translationByX: x, byY: 10)
            t.rotate(byDegrees: tilt)
            ear.transform(using: t)
            ear.fill()
        }
        let body = NSBezierPath(roundedRect: NSRect(x: 2, y: 1.5, width: 14, height: 10.5), xRadius: 2.5, yRadius: 2.5)
        body.fill()
        NSGraphicsContext.current?.compositingOperation = .clear
        NSBezierPath(roundedRect: NSRect(x: 3.5, y: 3, width: 11, height: 5.8), xRadius: 1.2, yRadius: 1.2).fill()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
        for x in [5.8, 10.4] { NSBezierPath(ovalIn: NSRect(x: x, y: 5, width: 1.8, height: 1.8)).fill() }
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "WindowHop"
    return image
}
