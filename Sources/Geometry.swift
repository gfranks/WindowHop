import CoreGraphics

/// All rects use Accessibility coordinates: origin at the primary display's top-left, y down.
enum Geometry {
    /// Maps a window onto another display, keeping its relative position and (if resizable) relative size.
    static func transfer(_ w: CGRect, from: CGRect, to: CGRect, resizable: Bool) -> CGRect {
        guard from.width > 0, from.height > 0 else { return to }
        if resizable {
            let sx = to.width / from.width, sy = to.height / from.height
            return clamp(CGRect(x: to.minX + (w.minX - from.minX) * sx,
                                y: to.minY + (w.minY - from.minY) * sy,
                                width: w.width * sx, height: w.height * sy), in: to)
        }
        // Fixed size: preserve the ratio of free space on either side.
        func place(_ pos: CGFloat, _ len: CGFloat, _ fMin: CGFloat, _ fLen: CGFloat, _ tMin: CGFloat, _ tLen: CGFloat) -> CGFloat {
            let free = fLen - len
            let ratio = free > 0 ? min(max((pos - fMin) / free, 0), 1) : 0
            return tMin + max(tLen - len, 0) * ratio
        }
        return CGRect(x: place(w.minX, w.width, from.minX, from.width, to.minX, to.width).rounded(),
                      y: place(w.minY, w.height, from.minY, from.height, to.minY, to.height).rounded(),
                      width: w.width, height: w.height)
    }

    /// `unit` is a fraction of the display, e.g. (0, 0, 0.5, 1) for the left half.
    static func fraction(_ unit: CGRect, of s: CGRect) -> CGRect {
        let x0 = (s.minX + unit.minX * s.width).rounded(), x1 = (s.minX + unit.maxX * s.width).rounded()
        let y0 = (s.minY + unit.minY * s.height).rounded(), y1 = (s.minY + unit.maxY * s.height).rounded()
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// The part of the display a window dropped at `p` should fill, or nil away from the edges.
    /// Corners give quarters, the top edge fills the screen and the other edges give halves.
    static func dragZone(at p: CGPoint, in s: CGRect, edge: CGFloat = 6, corner: CGFloat = 120) -> CGRect? {
        let left = p.x - s.minX, right = s.maxX - p.x, top = p.y - s.minY, bottom = s.maxY - p.y
        guard min(left, right, top, bottom) <= edge else { return nil }
        if min(left, right) <= corner, min(top, bottom) <= corner {
            return CGRect(x: left < right ? 0 : 0.5, y: top < bottom ? 0 : 0.5, width: 0.5, height: 0.5)
        }
        if left <= edge { return CGRect(x: 0, y: 0, width: 0.5, height: 1) }
        if right <= edge { return CGRect(x: 0.5, y: 0, width: 0.5, height: 1) }
        if top <= edge { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        return CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
    }

    static func center(_ size: CGSize, in r: CGRect) -> CGRect {
        CGRect(x: (r.midX - size.width / 2).rounded(), y: (r.midY - size.height / 2).rounded(),
               width: size.width, height: size.height)
    }

    /// Shrinks and shifts a rect to fit; keeps the top-left visible.
    static func clamp(_ r: CGRect, in s: CGRect) -> CGRect {
        let w = min(r.width, s.width).rounded(), h = min(r.height, s.height).rounded()
        return shift(CGRect(x: r.minX.rounded(), y: r.minY.rounded(), width: w, height: h), into: s)
    }

    static func shift(_ r: CGRect, into s: CGRect) -> CGRect {
        CGRect(x: max(min(r.minX, s.maxX - r.width), s.minX),
               y: max(min(r.minY, s.maxY - r.height), s.minY), width: r.width, height: r.height)
    }

    /// Index of the display showing most of the window, or the nearest one if it is fully off-screen.
    static func displayIndex(for w: CGRect, in displays: [CGRect]) -> Int? {
        func overlap(_ d: CGRect) -> CGFloat { let i = d.intersection(w); return i.isNull ? 0 : i.width * i.height }
        guard let best = displays.indices.max(by: { overlap(displays[$0]) < overlap(displays[$1]) }) else { return nil }
        if overlap(displays[best]) > 0 { return best }
        return displays.indices.min {
            hypot(displays[$0].midX - w.midX, displays[$0].midY - w.midY) <
                hypot(displays[$1].midX - w.midX, displays[$1].midY - w.midY)
        }
    }
}
