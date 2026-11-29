import Foundation
import AppKit
import CoreGraphics

// MARK: - Data Models

struct Counts: Decodable {
    let input: Int
    let local: Int
    let instcombine: Int
    let o2: Int
    let batch: Int
    let batch_o2: Int
}

struct Savings: Decodable {
    let local: Int
    let instcombine: Int
    let o2: Int
    let batch: Int
}

struct FamilyItem: Decodable {
    let key: String
    let label: String
    let reused: Bool
    let counts: Counts
    let savings: Savings
}

struct ReuseCell: Decodable {
    let sample: Int
    let n: Int
    let local_gap: Int
    let ic_gap: Int
    let o2_gap: Int
    let comp: String
}

struct MixedAttrItem: Decodable {
    let total: Int
    let o2_missed: Int
    let o2_matched: Int
}

struct ScalePoint: Decodable {
    let n: Int
    let input: Double
    let o2: Double
    let instcombine: Double
    let batch: Double
    let pct_batch: Double
    let pct_o2: Double
    let pct_o2_vs_batch: Double
}

struct OracleCounts: Decodable {
    let no_reuse: Int
    let reuse: Int
    let subsets_no_reuse: Int
    let subsets_reuse: Int
}

struct OracleData: Decodable {
    let counts: OracleCounts
    let opt_dist: [String: [String: Int]]
    let gap_dist: [String: [String: Int]]
}

struct ChartData: Decodable {
    let totals: Counts
    let total_savings: Savings
    let families: [FamilyItem]
    let reuse_matrix: [String: [ReuseCell]]
    let mixed_attribution: [String: MixedAttrItem]
    let scaling: [String: [ScalePoint]]
    let oracle: OracleData
}

// MARK: - Restrained ACM Academic Palette

struct Palette {
    static let bg = NSColor.white
    static let grid = NSColor(srgbRed: 0.900, green: 0.910, blue: 0.925, alpha: 1.0)
    static let axis = NSColor(srgbRed: 0.160, green: 0.180, blue: 0.210, alpha: 1.0)
    static let text = NSColor(srgbRed: 0.100, green: 0.115, blue: 0.135, alpha: 1.0)
    static let muted = NSColor(srgbRed: 0.420, green: 0.450, blue: 0.495, alpha: 1.0)

    static let local = NSColor(srgbRed: 0.840, green: 0.860, blue: 0.885, alpha: 1.0)
    static let localStroke = NSColor(srgbRed: 0.560, green: 0.595, blue: 0.640, alpha: 1.0)
    static let instcombine = NSColor(srgbRed: 0.600, green: 0.640, blue: 0.695, alpha: 1.0)
    static let o2 = NSColor(srgbRed: 0.310, green: 0.360, blue: 0.430, alpha: 1.0)
    static let batch = NSColor(srgbRed: 0.115, green: 0.245, blue: 0.400, alpha: 1.0)

    static let accent = NSColor(srgbRed: 0.620, green: 0.185, blue: 0.185, alpha: 1.0)
    static let cellZero = NSColor(srgbRed: 0.975, green: 0.980, blue: 0.985, alpha: 1.0)
    static let cellBorder = NSColor(srgbRed: 0.835, green: 0.855, blue: 0.880, alpha: 1.0)
}

// MARK: - Canvas

class Canvas {
    let width: CGFloat
    let height: CGFloat
    let scale: CGFloat
    let rep: NSBitmapImageRep
    let nsCtx: NSGraphicsContext
    let cg: CGContext

    init(width: CGFloat, height: CGFloat, scale: CGFloat = 3.0) {
        self.width = width
        self.height = height
        self.scale = scale
        let pw = Int((width * scale).rounded())
        let ph = Int((height * scale).rounded())
        self.rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pw,
            pixelsHigh: ph,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        self.rep.size = NSSize(width: width, height: height)
        self.nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        self.cg = nsCtx.cgContext
        self.cg.setAllowsAntialiasing(true)
        self.cg.setShouldAntialias(true)
        self.cg.setShouldSmoothFonts(true)

        fillRect(x: 0, y: 0, w: width, h: height, color: Palette.bg)
    }

    func y(_ topY: CGFloat) -> CGFloat { height - topY }

    func rect(x: CGFloat, y topY: CGFloat, w: CGFloat, h: CGFloat) -> CGRect {
        CGRect(x: x, y: height - topY - h, width: w, height: h)
    }

    func fillRect(x: CGFloat, y topY: CGFloat, w: CGFloat, h: CGFloat, color: NSColor) {
        cg.setFillColor(color.cgColor)
        cg.fill(rect(x: x, y: topY, w: w, h: h))
    }

    func strokeRect(x: CGFloat, y topY: CGFloat, w: CGFloat, h: CGFloat, color: NSColor, lineWidth: CGFloat = 0.9) {
        cg.setStrokeColor(color.cgColor)
        cg.setLineWidth(lineWidth)
        cg.stroke(rect(x: x, y: topY, w: w, h: h))
    }

    func line(x1: CGFloat, y1: CGFloat, x2: CGFloat, y2: CGFloat, color: NSColor, width: CGFloat = 0.9, dash: [CGFloat] = []) {
        cg.saveGState()
        cg.setStrokeColor(color.cgColor)
        cg.setLineWidth(width)
        if !dash.isEmpty { cg.setLineDash(phase: 0, lengths: dash) }
        cg.move(to: CGPoint(x: x1, y: y(y1)))
        cg.addLine(to: CGPoint(x: x2, y: y(y2)))
        cg.strokePath()
        cg.restoreGState()
    }

    func polyline(points: [(CGFloat, CGFloat)], color: NSColor, width: CGFloat = 2.0, dash: [CGFloat] = []) {
        guard points.count >= 2 else { return }
        cg.saveGState()
        cg.setStrokeColor(color.cgColor)
        cg.setLineWidth(width)
        cg.setLineJoin(.round)
        cg.setLineCap(.round)
        if !dash.isEmpty { cg.setLineDash(phase: 0, lengths: dash) }
        cg.move(to: CGPoint(x: points[0].0, y: y(points[0].1)))
        for p in points.dropFirst() {
            cg.addLine(to: CGPoint(x: p.0, y: y(p.1)))
        }
        cg.strokePath()
        cg.restoreGState()
    }

    func fillPolygon(points: [(CGFloat, CGFloat)], color: NSColor) {
        guard points.count >= 3 else { return }
        cg.saveGState()
        cg.setFillColor(color.cgColor)
        cg.move(to: CGPoint(x: points[0].0, y: y(points[0].1)))
        for p in points.dropFirst() {
            cg.addLine(to: CGPoint(x: p.0, y: y(p.1)))
        }
        cg.closePath()
        cg.fillPath()
        cg.restoreGState()
    }

    func circle(cx: CGFloat, cy: CGFloat, r: CGFloat, fill: NSColor, stroke: NSColor? = nil, strokeWidth: CGFloat = 1.4) {
        let box = CGRect(x: cx - r, y: y(cy) - r, width: 2 * r, height: 2 * r)
        cg.setFillColor(fill.cgColor)
        cg.fillEllipse(in: box)
        if let st = stroke {
            cg.setStrokeColor(st.cgColor)
            cg.setLineWidth(strokeWidth)
            cg.strokeEllipse(in: box)
        }
    }

    func diamond(cx: CGFloat, cy: CGFloat, r: CGFloat, fill: NSColor, stroke: NSColor? = nil) {
        let pts = [(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)]
        fillPolygon(points: pts, color: fill)
        if let st = stroke {
            polyline(points: pts + [pts[0]], color: st, width: 1.2)
        }
    }

    func makeFont(size: CGFloat, bold: Bool = false) -> NSFont {
        let name = bold ? "PingFangSC-Medium" : "PingFangSC-Regular"
        return NSFont(name: name, size: size) ?? NSFont.systemFont(ofSize: size, weight: bold ? .medium : .regular)
    }

    enum HAlign { case left, center, right }
    enum VAlign { case top, middle, bottom }

    func text(_ str: String, x: CGFloat, y topY: CGFloat, size: CGFloat, bold: Bool = false, color: NSColor = Palette.text, hAlign: HAlign = .left, vAlign: VAlign = .middle) {
        let font = makeFont(size: size, bold: bold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let nsStr = str as NSString
        let sz = nsStr.size(withAttributes: attrs)
        var drawX = x
        switch hAlign {
        case .left: drawX = x
        case .center: drawX = x - sz.width / 2.0
        case .right: drawX = x - sz.width
        }
        var drawY = y(topY)
        switch vAlign {
        case .top: drawY = y(topY) - sz.height
        case .middle: drawY = y(topY) - sz.height / 2.0
        case .bottom: drawY = y(topY)
        }
        nsStr.draw(at: NSPoint(x: drawX, y: drawY), withAttributes: attrs)
    }

    func rotatedText(_ str: String, x: CGFloat, y topY: CGFloat, angleDeg: CGFloat, size: CGFloat, bold: Bool = false, color: NSColor = Palette.text) {
        let font = makeFont(size: size, bold: bold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let nsStr = str as NSString
        let sz = nsStr.size(withAttributes: attrs)
        cg.saveGState()
        cg.translateBy(x: x, y: y(topY))
        cg.rotate(by: angleDeg * CGFloat.pi / 180.0)
        nsStr.draw(at: NSPoint(x: -sz.width / 2.0, y: -sz.height / 2.0), withAttributes: attrs)
        cg.restoreGState()
    }

    func save(to path: String) throws {
        NSGraphicsContext.restoreGraphicsState()
        let png = rep.representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: path))
    }
}

// MARK: - Figure 2: Total Instruction Savings (240 Functions)

func renderFig2(_ data: ChartData, outPath: String) throws {
    let c = Canvas(width: 600, height: 350, scale: 3.0)
    let x0: CGFloat = 92, x1: CGFloat = 568
    let y0: CGFloat = 34, y1: CGFloat = 290
    let yMax: CGFloat = 430

    for v in stride(from: 0, through: 400, by: 80) {
        let py = y1 - (CGFloat(v) / yMax) * (y1 - y0)
        c.line(x1: x0, y1: py, x2: x1, y2: py, color: Palette.grid, width: 0.7)
        c.text("\(v)", x: x0 - 10, y: py, size: 14.5, color: Palette.muted, hAlign: .right)
    }

    let optY = y1 - (360.0 / yMax) * (y1 - y0)
    c.line(x1: x0, y1: optY, x2: x1, y2: optY, color: Palette.batch, width: 1.0, dash: [5, 4])
    c.text("理论最优 360", x: x0 + 8, y: optY - 14, size: 13.5, color: Palette.batch, hAlign: .left)

    let items: [(String, String, Int, NSColor, NSColor?)] = [
        ("严格局部", "56.1%", data.total_savings.local, Palette.local, Palette.localStroke),
        ("InstCombine", "80.0%", data.total_savings.instcombine, Palette.instcombine, nil),
        ("标量 O2", "92.2%", data.total_savings.o2, Palette.o2, nil),
        ("批量 / +O2", "100%", data.total_savings.batch, Palette.batch, nil)
    ]
    let slotW = (x1 - x0) / CGFloat(items.count)
    let bw: CGFloat = 62

    for (idx, item) in items.enumerated() {
        let cx = x0 + slotW * (CGFloat(idx) + 0.5)
        let bh = (CGFloat(item.2) / yMax) * (y1 - y0)
        let topY = y1 - bh
        c.fillRect(x: cx - bw / 2, y: topY, w: bw, h: bh, color: item.3)
        if let st = item.4 {
            c.strokeRect(x: cx - bw / 2, y: topY, w: bw, h: bh, color: st, lineWidth: 0.9)
        }
        if idx == 2 {
            c.text("\(item.2)", x: cx, y: topY + 17, size: 15.5, bold: true, color: .white, hAlign: .center)
            c.text(item.1, x: cx, y: topY + 36, size: 13.0, color: NSColor(white: 1.0, alpha: 0.92), hAlign: .center)
        } else {
            c.text("\(item.2)", x: cx, y: topY - 26, size: 15.5, bold: true, color: idx == 3 ? Palette.batch : Palette.text, hAlign: .center)
            c.text(item.1, x: cx, y: topY - 10, size: 13.0, color: Palette.muted, hAlign: .center)
        }
        c.text(item.0, x: cx, y: y1 + 22, size: 14.5, bold: idx == 3, color: Palette.text, hAlign: .center)
    }

    // Minimal +28 gap bracket
    let o2Cx = x0 + slotW * 2.5
    let o2Top = y1 - (CGFloat(data.total_savings.o2) / yMax) * (y1 - y0)
    c.line(x1: o2Cx, y1: optY + 1, x2: o2Cx, y2: o2Top - 1, color: Palette.accent, width: 1.4)
    c.line(x1: o2Cx - 6, y1: optY + 1, x2: o2Cx + 6, y2: optY + 1, color: Palette.accent, width: 1.2)
    c.line(x1: o2Cx - 6, y1: o2Top - 1, x2: o2Cx + 6, y2: o2Top - 1, color: Palette.accent, width: 1.2)
    c.text("+28 条", x: o2Cx, y: optY - 15, size: 14.5, bold: true, color: Palette.accent, hAlign: .center)

    c.line(x1: x0, y1: y0, x2: x0, y2: y1, color: Palette.axis, width: 1.1)
    c.line(x1: x0, y1: y1, x2: x1, y2: y1, color: Palette.axis, width: 1.1)
    c.rotatedText("净节省算术指令数（条）", x: 26, y: (y0 + y1) / 2, angleDeg: 90, size: 15.5, bold: true)

    try c.save(to: outPath)
}

// MARK: - Figure 3: Per-Family Savings Across 9 Shared Topologies

func renderFig3(_ data: ChartData, outPath: String) throws {
    let c = Canvas(width: 680, height: 465, scale: 3.0)

    // Clean top legend
    let legendItems: [(String, NSColor, NSColor?)] = [
        ("严格局部", Palette.local, Palette.localStroke),
        ("InstCombine", Palette.instcombine, nil),
        ("标量 O2", Palette.o2, nil),
        ("批量 / +O2", Palette.batch, nil)
    ]
    var lx: CGFloat = 112
    for (label, col, st) in legendItems {
        c.fillRect(x: lx, y: 14, w: 14, h: 14, color: col)
        if let s = st { c.strokeRect(x: lx, y: 14, w: 14, h: 14, color: s, lineWidth: 0.9) }
        c.text(label, x: lx + 20, y: 21, size: 14.2, color: Palette.text, hAlign: .left)
        lx += label == "InstCombine" ? 136 : 118
    }

    let x0: CGFloat = 172, x1: CGFloat = 636
    let y0: CGFloat = 48, y1: CGFloat = 408
    let xMax: CGFloat = 54

    for v in [0, 12, 24, 36, 48] {
        let px = x0 + (CGFloat(v) / xMax) * (x1 - x0)
        c.line(x1: px, y1: y0, x2: px, y2: y1, color: Palette.grid, width: 0.7)
        c.text("\(v)", x: px, y: y1 + 16, size: 14.0, color: Palette.muted, hAlign: .center)
    }

    let order = ["path", "star", "tree", "mixed", "cycle", "pinned", "reuse_cycle", "reuse_pinned", "reuse_mixed"]
    let famByKey = Dictionary(uniqueKeysWithValues: data.families.map { ($0.key, $0) })

    let groupGap: CGFloat = 24
    let usableH = (y1 - y0) - groupGap
    let rowH = usableH / CGFloat(order.count)
    let divY = y0 + rowH * 6 + groupGap / 2

    c.line(x1: 28, y1: divY, x2: x1, y2: divY, color: Palette.muted, width: 0.9, dash: [5, 3])
    c.text("无复用组", x: x1, y: divY - 12, size: 12.8, color: Palette.muted, hAlign: .right)
    c.text("含可复用边组", x: x1, y: divY + 13, size: 12.8, bold: true, color: Palette.batch, hAlign: .right)

    let subH: CGFloat = 6.2
    let subGap: CGFloat = 1.6

    for (idx, key) in order.enumerated() {
        guard let fam = famByKey[key] else { continue }
        let extraY: CGFloat = idx >= 6 ? groupGap : 0
        let rowMid = y0 + CGFloat(idx) * rowH + extraY + rowH / 2.0

        c.text(fam.label, x: x0 - 12, y: rowMid, size: 14.2, bold: idx >= 6, color: idx >= 6 ? Palette.text : Palette.axis, hAlign: .right)

        let vals: [(Int, NSColor, NSColor?)] = [
            (fam.savings.local, Palette.local, Palette.localStroke),
            (fam.savings.instcombine, Palette.instcombine, nil),
            (fam.savings.o2, Palette.o2, nil),
            (fam.savings.batch, Palette.batch, nil)
        ]
        let totalH = 4 * subH + 3 * subGap
        let barStart = rowMid - totalH / 2.0

        for (bIdx, (val, col, st)) in vals.enumerated() {
            let yPos = barStart + CGFloat(bIdx) * (subH + subGap)
            let w = (CGFloat(val) / xMax) * (x1 - x0)
            if val > 0 {
                c.fillRect(x: x0, y: yPos, w: w, h: subH, color: col)
                if let s = st { c.strokeRect(x: x0, y: yPos, w: w, h: subH, color: s, lineWidth: 0.7) }
            }
        }

        // Low-density minimal value labels only
        if key == "cycle" || key == "pinned" {
            c.text("0", x: x0 + 8, y: rowMid, size: 13.0, color: Palette.muted, hAlign: .left)
        } else if key == "path" || key == "star" || key == "tree" || key == "mixed" {
            let x24 = x0 + (24.0 / xMax) * (x1 - x0)
            c.text("24", x: x24 + 8, y: rowMid + 3, size: 13.0, color: Palette.muted, hAlign: .left)
        } else if key == "reuse_cycle" {
            let x24 = x0 + (24.0 / xMax) * (x1 - x0)
            c.text("仅批量 24", x: x24 + 8, y: barStart + 3 * (subH + subGap) + subH / 2, size: 13.2, bold: true, color: Palette.accent, hAlign: .left)
        } else if key == "reuse_pinned" {
            let x18 = x0 + (18.0 / xMax) * (x1 - x0)
            let x24 = x0 + (24.0 / xMax) * (x1 - x0)
            c.text("18", x: x18 + 6, y: barStart + subH / 2, size: 12.2, color: Palette.muted, hAlign: .left)
            c.text("24", x: x24 + 8, y: barStart + 2.5 * (subH + subGap) + subH / 2, size: 13.0, bold: true, color: Palette.batch, hAlign: .left)
        } else if key == "reuse_mixed" {
            let yOffsets: [CGFloat] = [-2.5, -0.5, -2.5, 2.5]
            for (bIdx, val) in [16, 24, 44, 48].enumerated() {
                let vx = x0 + (CGFloat(val) / xMax) * (x1 - x0)
                let vy = barStart + CGFloat(bIdx) * (subH + subGap) + subH / 2 + yOffsets[bIdx]
                c.text("\(val)", x: vx + 6, y: vy, size: 11.8, bold: bIdx == 3, color: bIdx == 3 ? Palette.batch : Palette.muted, hAlign: .left)
            }
        }
    }

    c.line(x1: x0, y1: y0, x2: x0, y2: y1, color: Palette.axis, width: 1.1)
    c.line(x1: x0, y1: y1, x2: x1, y2: y1, color: Palette.axis, width: 1.1)
    c.text("净节省算术指令数（条）", x: (x0 + x1) / 2, y: y1 + 42, size: 15.0, bold: true, hAlign: .center)

    try c.save(to: outPath)
}

// MARK: - Figure 4: 72 Reuse Samples Matrix (Standalone, Larger Text)

func renderFig4(_ data: ChartData, outPath: String) throws {
    let c = Canvas(width: 760, height: 350, scale: 3.0)

    // Clean legend centered at top
    let legY: CGFloat = 20
    var lx: CGFloat = 178
    let legDefs: [(String, NSColor, NSColor?)] = [
        ("0（达优）", Palette.cellZero, Palette.cellBorder),
        ("+1 条", Palette.instcombine, nil),
        ("+2 条", Palette.o2, nil),
        ("标量 O2 遗漏 (+1)", Palette.accent, nil)
    ]
    for (label, col, st) in legDefs {
        c.fillRect(x: lx, y: legY - 7, w: 14, h: 14, color: col)
        if let s = st { c.strokeRect(x: lx, y: legY - 7, w: 14, h: 14, color: s, lineWidth: 0.9) }
        c.text(label, x: lx + 19, y: legY, size: 13.5, bold: col == Palette.accent, color: col == Palette.accent ? Palette.accent : Palette.text, hAlign: .left)
        lx += label.contains("达优") ? 105 : (label.contains("遗漏") ? 150 : 82)
    }

    let groups: [(String, [String])] = [
        ("reuse_cycle", ["可复用环"]),
        ("reuse_pinned", ["可复用", "保留点树"]),
        ("reuse_mixed", ["可复用", "混合图"])
    ]
    let gridX: CGFloat = 202
    let cellW: CGFloat = 19.8
    let cellH: CGFloat = 21.5
    let cellGapX: CGFloat = 1.6
    let cellGapY: CGFloat = 2.5
    let groupSpacing: CGFloat = 18.0
    let startY: CGFloat = 54.0

    let sumX = gridX + 24 * (cellW + cellGapX) + 24
    c.text("合计", x: sumX, y: startY - 14, size: 13.0, color: Palette.muted, hAlign: .center)

    for (gIdx, (gKey, gLines)) in groups.enumerated() {
        let cells = data.reuse_matrix[gKey] ?? []
        let gTop = startY + CGFloat(gIdx) * (3 * (cellH + cellGapY) + groupSpacing)
        let gH = 3 * cellH + 2 * cellGapY
        let gMid = gTop + gH / 2.0

        c.line(x1: 20, y1: gTop + 2, x2: 20, y2: gTop + gH - 2, color: Palette.axis, width: 1.5)
        if gLines.count == 1 {
            c.text(gLines[0], x: 30, y: gMid, size: 13.8, bold: true, color: Palette.text, hAlign: .left)
        } else {
            c.text(gLines[0], x: 30, y: gMid - 10, size: 13.4, bold: true, color: Palette.text, hAlign: .left)
            c.text(gLines[1], x: 30, y: gMid + 10, size: 13.4, bold: true, color: Palette.text, hAlign: .left)
        }

        let rowDefs: [(String, (ReuseCell) -> Int, Bool)] = [
            ("严格局部", { $0.local_gap }, false),
            ("InstCombine", { $0.ic_gap }, false),
            ("标量 O2", { $0.o2_gap }, true)
        ]

        for (rIdx, (rLabel, getter, isO2)) in rowDefs.enumerated() {
            let ry = gTop + CGFloat(rIdx) * (cellH + cellGapY)
            c.text(rLabel, x: gridX - 9, y: ry + cellH / 2.0, size: 13.0, bold: isO2, color: isO2 ? Palette.text : Palette.muted, hAlign: .right)

            var rowSum = 0
            for (sIdx, item) in cells.enumerated() {
                let v = getter(item)
                rowSum += v
                let cx = gridX + CGFloat(sIdx) * (cellW + cellGapX)
                let fill: NSColor
                if v == 0 {
                    fill = Palette.cellZero
                } else if isO2 {
                    fill = Palette.accent
                } else if v == 1 {
                    fill = Palette.instcombine
                } else {
                    fill = Palette.o2
                }
                c.fillRect(x: cx, y: ry, w: cellW, h: cellH, color: fill)
                c.strokeRect(x: cx, y: ry, w: cellW, h: cellH, color: v == 0 ? Palette.cellBorder : fill, lineWidth: 0.65)
                if v > 0 {
                    c.text("\(v)", x: cx + cellW / 2.0, y: ry + cellH / 2.0, size: 11.2, bold: isO2, color: .white, hAlign: .center)
                }
            }

            let sumStr = rowSum == 0 ? "0" : "+\(rowSum)"
            let sumCol = (isO2 && rowSum > 0) ? Palette.accent : (rowSum == 0 ? Palette.batch : Palette.muted)
            c.text(sumStr, x: sumX, y: ry + cellH / 2.0, size: 13.4, bold: isO2, color: sumCol, hAlign: .center)
        }
    }

    let lastBottom = startY + 2 * (3 * (cellH + cellGapY) + groupSpacing) + 3 * cellH + 2 * cellGapY
    for s in 0..<24 {
        let cx = gridX + CGFloat(s) * (cellW + cellGapX) + cellW / 2.0
        let isHit = [10, 11, 21, 22].contains(s)
        c.text("\(s)", x: cx, y: lastBottom + 14, size: 11.8, bold: isHit, color: isHit ? Palette.accent : Palette.muted, hAlign: .center)
    }
    c.text("样例编号 s", x: gridX + 12 * (cellW + cellGapX), y: lastBottom + 36, size: 14.5, bold: true, hAlign: .center)

    try c.save(to: outPath)
}

// MARK: - Figure 5: Component Attribution of All 72 Reuse Functions (Standalone)

func renderFig5(_ data: ChartData, outPath: String) throws {
    let c = Canvas(width: 660, height: 320, scale: 3.0)

    // Clean 2-item legend at top
    c.fillRect(x: 205, y: 14, w: 14, h: 14, color: Palette.batch)
    c.text("标量 O2 达优（44 例）", x: 225, y: 21, size: 14.2, color: Palette.text, hAlign: .left)
    c.fillRect(x: 405, y: 14, w: 14, h: 14, color: Palette.accent)
    c.text("标量 O2 遗漏（28 例）", x: 425, y: 21, size: 14.2, bold: true, color: Palette.accent, hAlign: .left)

    let x0: CGFloat = 198, x1: CGFloat = 588
    let y0: CGFloat = 52, y1: CGFloat = 258
    let xMax: CGFloat = 28

    for v in stride(from: 0, through: 24, by: 6) {
        let px = x0 + (CGFloat(v) / xMax) * (x1 - x0)
        c.line(x1: px, y1: y0, x2: px, y2: y1, color: Palette.grid, width: 0.7)
        c.text("\(v)", x: px, y: y1 + 16, size: 14.0, color: Palette.muted, hAlign: .center)
    }

    let mTree = data.mixed_attribution["tree"]?.total ?? 19
    let mPin = data.mixed_attribution["pinned_path"]?.total ?? 1
    let mTri = data.mixed_attribution["triangle"]?.total ?? 4

    let rows: [(String, Int, Bool)] = [
        ("可复用带保留点树", 24, false),
        ("混合图 · 随机树分量", mTree, false),
        ("混合图 · 保留点路径", mPin, false),
        ("混合图 · 三角形环", mTri, true),
        ("可复用的环", 24, true)
    ]

    let groupGap: CGFloat = 14
    let rowH = ((y1 - y0) - groupGap) / CGFloat(rows.count)
    let divY = y0 + rowH * 3 + groupGap / 2

    c.line(x1: 30, y1: divY, x2: x1, y2: divY, color: Palette.muted, width: 0.9, dash: [5, 3])
    c.text("非环分量", x: x1, y: divY - 11, size: 12.5, color: Palette.muted, hAlign: .right)
    c.text("环分量", x: x1, y: divY + 12, size: 12.5, bold: true, color: Palette.accent, hAlign: .right)

    for (idx, (label, val, missed)) in rows.enumerated() {
        let extraY: CGFloat = idx >= 3 ? groupGap : 0
        let yMid = y0 + CGFloat(idx) * rowH + extraY + rowH / 2.0
        c.text(label, x: x0 - 12, y: yMid, size: 14.2, bold: missed, color: missed ? Palette.accent : Palette.text, hAlign: .right)

        let bw = (CGFloat(val) / xMax) * (x1 - x0)
        let bh: CGFloat = 20
        c.fillRect(x: x0, y: yMid - bh / 2, w: bw, h: bh, color: missed ? Palette.accent : Palette.batch)
        c.text("\(val) 例", x: x0 + bw + 9, y: yMid, size: 14.0, bold: missed, color: missed ? Palette.accent : Palette.text, hAlign: .left)
    }

    c.line(x1: x0, y1: y0, x2: x0, y2: y1, color: Palette.axis, width: 1.1)
    c.line(x1: x0, y1: y1, x2: x1, y2: y1, color: Palette.axis, width: 1.1)
    c.text("函数数量（个）", x: (x0 + x1) / 2, y: y1 + 42, size: 15.0, bold: true, hAlign: .center)

    try c.save(to: outPath)
}

// MARK: - Figure 6: Relative Savings Rate Scaling (n = 3..12)

func renderFig6(_ data: ChartData, outPath: String) throws {
    let c = Canvas(width: 640, height: 375, scale: 3.0)
    let x0: CGFloat = 86, x1: CGFloat = 606
    let y0: CGFloat = 28, y1: CGFloat = 308
    let yMax: CGFloat = 38.0

    func mapX(_ n: Int) -> CGFloat { x0 + 18 + CGFloat(n - 3) / 9.0 * (x1 - x0 - 36) }
    func mapY(_ v: Double) -> CGFloat { y1 - CGFloat(v / Double(yMax)) * (y1 - y0) }

    for v in stride(from: 0, through: 35, by: 5) {
        let py = mapY(Double(v))
        c.line(x1: x0, y1: py, x2: x1, y2: py, color: Palette.grid, width: 0.7)
        c.text("\(v)%", x: x0 - 10, y: py, size: 14.0, color: Palette.muted, hAlign: .right)
    }
    for n in 3...12 {
        let px = mapX(n)
        c.line(x1: px, y1: y1, x2: px, y2: y1 + 5, color: Palette.axis, width: 0.9)
        c.text("\(n)", x: px, y: y1 + 18, size: 14.0, color: Palette.muted, hAlign: .center)
    }

    let curves: [(String, String, NSColor, [CGFloat], String)] = [
        ("edge", "独立边（33.3%）", Palette.instcombine, [7, 4], "none"),
        ("path", "路径 / 星形 / 随机树", Palette.o2, [], "circle"),
        ("reuse_cycle", "可复用环", Palette.batch, [], "square"),
        ("reuse_mixed", "可复用混合图", Palette.accent, [6, 3, 1.8, 3], "diamond"),
        ("cycle", "无复用环 / 保留点树（0%）", Palette.local, [3, 3], "none")
    ]

    for (key, _, col, dash, marker) in curves {
        let pts = data.scaling[key] ?? []
        let poly = pts.map { (mapX($0.n), mapY($0.pct_batch)) }
        c.polyline(points: poly, color: col, width: key == "cycle" ? 1.6 : 2.2, dash: dash)
        for pt in pts {
            let px = mapX(pt.n), py = mapY(pt.pct_batch)
            if marker == "diamond" {
                c.diamond(cx: px, cy: py, r: 4.2, fill: col, stroke: .white)
            } else if marker == "square" {
                c.fillRect(x: px - 3.4, y: py - 3.4, w: 6.8, h: 6.8, color: col)
            } else if marker == "circle" {
                c.circle(cx: px, cy: py, r: 3.8, fill: .white, stroke: col, strokeWidth: 1.5)
            }
        }
    }

    // Minimal endpoint labels
    c.text("20.0%", x: mapX(3) + 6, y: mapY(20.0) - 15, size: 13.0, color: Palette.o2, hAlign: .left)
    c.text("14.3%", x: mapX(3) - 12, y: mapY(14.3) - 14, size: 12.8, bold: true, color: Palette.batch, hAlign: .left)
    c.text("11.8%", x: mapX(3) + 4, y: mapY(11.8) + 18, size: 13.0, color: Palette.accent, hAlign: .left)

    c.text("5.7%", x: mapX(12), y: mapY(5.7) - 15, size: 13.0, bold: true, color: Palette.accent, hAlign: .right)
    c.text("4.3% / 4.0%", x: mapX(12), y: mapY(4.0) + 17, size: 12.6, color: Palette.muted, hAlign: .right)

    // Spacious frameless legend
    let legX: CGFloat = 335, legY: CGFloat = 94
    for (idx, (_, label, col, dash, marker)) in curves.enumerated() {
        let ly = legY + CGFloat(idx) * 23.0
        c.line(x1: legX, y1: ly, x2: legX + 32, y2: ly, color: col, width: 2.2, dash: dash)
        if marker == "circle" {
            c.circle(cx: legX + 16, cy: ly, r: 3.4, fill: .white, stroke: col, strokeWidth: 1.4)
        } else if marker == "square" {
            c.fillRect(x: legX + 12.8, y: ly - 3.2, w: 6.4, h: 6.4, color: col)
        } else if marker == "diamond" {
            c.diamond(cx: legX + 16, cy: ly, r: 3.8, fill: col)
        }
        c.text(label, x: legX + 40, y: ly, size: 13.8, color: Palette.text, hAlign: .left)
    }

    c.line(x1: x0, y1: y0, x2: x0, y2: y1, color: Palette.axis, width: 1.1)
    c.line(x1: x0, y1: y1, x2: x1, y2: y1, color: Palette.axis, width: 1.1)
    c.text("规模参数 n", x: (x0 + x1) / 2, y: y1 + 45, size: 15.2, bold: true, hAlign: .center)
    c.rotatedText("批量法相对指令节省率（%）", x: 24, y: (y0 + y1) / 2, angleDeg: 90, size: 15.2, bold: true)

    try c.save(to: outPath)
}

// MARK: - Shared Oracle Distribution Renderer (Figure 7 & Figure 8)

func renderOracleChart(
    data: ChartData,
    dist: [String: [String: Int]],
    xAxisLabel: String,
    outPath: String
) throws {
    let c = Canvas(width: 620, height: 360, scale: 3.0)

    // Clean top legend
    c.fillRect(x: 155, y: 14, w: 14, h: 14, color: Palette.local)
    c.strokeRect(x: 155, y: 14, w: 14, h: 14, color: Palette.localStroke, lineWidth: 0.9)
    c.text("无复用（656 例）", x: 175, y: 21, size: 14.2, color: Palette.text, hAlign: .left)

    c.fillRect(x: 345, y: 14, w: 14, h: 14, color: Palette.batch)
    c.text("含复用（9,520 例）", x: 365, y: 21, size: 14.2, color: Palette.text, hAlign: .left)

    let x0: CGFloat = 86, x1: CGFloat = 588
    let y0: CGFloat = 50, y1: CGFloat = 294
    let yMax: CGFloat = 108.0

    for v in stride(from: 0, through: 100, by: 20) {
        let py = y1 - (CGFloat(v) / yMax) * (y1 - y0)
        c.line(x1: x0, y1: py, x2: x1, y2: py, color: Palette.grid, width: 0.7)
        c.text("\(v)%", x: x0 - 10, y: py, size: 14.0, color: Palette.muted, hAlign: .right)
    }

    let nNo = Double(data.oracle.counts.no_reuse)
    let nRe = Double(data.oracle.counts.reuse)
    let slotW = (x1 - x0) / 5.0
    let bw: CGFloat = 32.0
    let gap: CGFloat = 5.0

    for d in 0...4 {
        let cx = x0 + slotW * (CGFloat(d) + 0.5)
        let cnt0 = dist["no_reuse"]?["\(d)"] ?? 0
        let cnt1 = dist["reuse"]?["\(d)"] ?? 0
        let pct0 = Double(cnt0) / nNo * 100.0
        let pct1 = Double(cnt1) / nRe * 100.0

        let h0 = CGFloat(pct0 / Double(yMax)) * (y1 - y0)
        let h1 = CGFloat(pct1 / Double(yMax)) * (y1 - y0)

        let bxLeft = cx - bw - gap / 2.0
        let bxRight = cx + gap / 2.0

        if cnt0 > 0 {
            let bh = max(h0, 2.5)
            c.fillRect(x: bxLeft, y: y1 - bh, w: bw, h: bh, color: Palette.local)
            c.strokeRect(x: bxLeft, y: y1 - bh, w: bw, h: bh, color: Palette.localStroke, lineWidth: 0.85)
            c.text(String(format: "%.1f%%", pct0), x: bxLeft + bw / 2.0, y: y1 - bh - 12, size: 12.6, color: Palette.o2, hAlign: .center)
        }
        if cnt1 > 0 {
            let bh = max(h1, 2.5)
            c.fillRect(x: bxRight, y: y1 - bh, w: bw, h: bh, color: Palette.batch)
            c.text(String(format: "%.1f%%", pct1), x: bxRight + bw / 2.0, y: y1 - bh - 12, size: 12.6, bold: true, color: Palette.batch, hAlign: .center)
        }

        c.text("\(d) 条", x: cx, y: y1 + 19, size: 14.2, bold: true, color: Palette.text, hAlign: .center)
    }

    c.line(x1: x0, y1: y0, x2: x0, y2: y1, color: Palette.axis, width: 1.1)
    c.line(x1: x0, y1: y1, x2: x1, y2: y1, color: Palette.axis, width: 1.1)
    c.text(xAxisLabel, x: (x0 + x1) / 2.0, y: y1 + 46, size: 15.0, bold: true, hAlign: .center)
    c.rotatedText("占该组总实例数比例（%）", x: 24, y: (y0 + y1) / 2.0, angleDeg: 90, size: 15.0, bold: true)

    try c.save(to: outPath)
}

// MARK: - Main

let args = CommandLine.arguments
let rootDir = args.count > 1 ? args[1] : "."
let jsonPath = "\(rootDir)/visualization/chart_data.json"
let figuresDir = "\(rootDir)/paper/figures"
let raw = try Data(contentsOf: URL(fileURLWithPath: jsonPath))
let data = try JSONDecoder().decode(ChartData.self, from: raw)

try renderFig2(data, outPath: "\(figuresDir)/fig2_total_savings.png")
try renderFig3(data, outPath: "\(figuresDir)/fig3_family_savings.png")
try renderFig4(data, outPath: "\(figuresDir)/fig4_reuse_matrix.png")
try renderFig5(data, outPath: "\(figuresDir)/fig5_o2_attribution.png")
try renderFig6(data, outPath: "\(figuresDir)/fig6_scaling_rate.png")
try renderOracleChart(data: data, dist: data.oracle.opt_dist, xAxisLabel: "最优净节省指令数 Δ*", outPath: "\(figuresDir)/fig7_oracle_opt.png")
try renderOracleChart(data: data, dist: data.oracle.gap_dist, xAxisLabel: "严格局部法相对最优解的遗漏指令数", outPath: "\(figuresDir)/fig8_oracle_local_gap.png")
print("Rendered all 7 standalone minimalist figures successfully!")
