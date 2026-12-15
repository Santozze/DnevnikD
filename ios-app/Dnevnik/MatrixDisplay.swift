import SwiftUI

// Five-column glyphs used by the Android clock. The colon occupies a single column.
struct MatrixDisplay: View, Animatable {
    let text: String
    var formation: CGFloat = 1

    var animatableData: CGFloat {
        get { formation }
        set { formation = newValue }
    }

    private static let digits: [[Int]] = [
        [14,17,19,21,25,17,14], [4,12,4,4,4,4,14], [14,17,1,2,4,8,31],
        [31,2,4,2,1,17,14], [2,6,10,18,31,2,2], [31,16,30,1,1,17,14],
        [6,8,16,30,17,17,14], [31,1,2,4,8,8,8], [14,17,17,14,17,17,14],
        [14,17,17,15,1,2,12]
    ]

    var body: some View {
        let glyphs: [(bits: [Int], width: Int)] = text.compactMap { ch in
            if ch == ":" { return ([0,0,1,0,1,0,0], 1) }
            guard let digit = ch.wholeNumberValue, Self.digits.indices.contains(digit) else { return nil }
            return (Self.digits[digit], 5)
        }
        let columns = max(1, glyphs.reduce(-1) { $0 + $1.width + 1 })
        Canvas { ctx, size in
            let step = min(size.width / CGFloat(columns), size.height / 7)
            let x0 = (size.width - step * CGFloat(columns)) / 2
            let y0 = (size.height - step * 7) / 2
            var lit = Path(), dim = Path(), column = 0
            let remaining = 1 - max(0, min(1, formation))
            for glyph in glyphs {
                for (y, row) in glyph.bits.enumerated() {
                    for x in 0..<glyph.width {
                        let on = row & (1 << (glyph.width - x - 1)) != 0
                        var center = CGPoint(x: x0 + (CGFloat(column + x) + 0.5) * step,
                                             y: y0 + (CGFloat(y) + 0.5) * step)
                        let seed = CGFloat((column + x) * 31 + y * 17)
                        if on {
                            center.x += remaining * sin(seed * 1.7) * step * 3.8
                            center.y += remaining * cos(seed * 2.3) * step * 2.6
                        }
                        let r = step * (on ? 0.405 : 0.095)
                        let rect = CGRect(x: center.x-r, y: center.y-r, width: 2*r, height: 2*r)
                        if on { lit.addEllipse(in: rect) } else { dim.addEllipse(in: rect) }
                    }
                }
                column += glyph.width + 1
            }
            ctx.fill(dim, with: .color(.white.opacity(0.42)))
            ctx.fill(lit, with: .color(.white.opacity(1 - 0.5 * Double(remaining))))
        }
        .aspectRatio(CGFloat(columns) / 7, contentMode: .fit)
        .accessibilityLabel(Text(verbatim: text))
    }
}


// Twelve streams share a square envelope. The particle destination is sampled
// from the same curve as the final strokes, so the two layers meet precisely.
private enum SpiralFlow {
    static func point(_ arm: Int, _ t: CGFloat, _ morph: CGFloat, _ side: CGFloat) -> CGPoint {
        let a = CGFloat(arm) * .pi / 6 + (1 - t) * (1.42 + 2 * (1 - morph))
        let c = cos(a), s = sin(a)
        let envelope = pow(c*c*c*c*c*c + s*s*s*s*s*s, CGFloat(1.0/6.0))
        let r = side * 0.44 * t / (1 + morph * (envelope - 1))
        return CGPoint(x: side / 2 + c*r, y: side / 2 + s*r)
    }
}

private enum FlowParticles {
    static func draw(_ ctx: inout GraphicsContext, _ side: CGFloat, _ t: CGFloat) {
        for i in 0..<120 {
            let f = CGFloat(i / 12 + 1) / 10
            let u = min(1, max(0, t * 1.8 - f * 0.33))
            let dest = SpiralFlow.point(i % 12, f, u, side)
            let angle = CGFloat(i) * 2.4 + u * 4
            let d = side * (1-u) * (0.65 + f * 0.4)
            let p = CGPoint(x: dest.x + cos(angle)*d, y: dest.y + sin(angle)*d)
            let radius = 0.6 + f * 1.6
            let dot = CGRect(x:p.x-radius, y:p.y-radius, width:2*radius, height:2*radius)
            ctx.fill(Path(ellipseIn: dot), with: .color(.white.opacity(Double(min(1,t*8)*(1-u*u)))))
        }
    }
}

struct MorphingSymbol: View {
    var progress: CGFloat = 1
    var body: some View {
        Canvas { ctx, size in
            let side = min(size.width, size.height)
            ctx.translateBy(x:(size.width-side)/2, y:(size.height-side)/2)
            let t = progress
            let morph = min(1,max(0,(t-0.18)*1.5))
            if t < 0.8 { FlowParticles.draw(&ctx,side,t) }
            for arm in 0..<12 {
                var path = Path()
                path.move(to: CGPoint(x: side/2,y: side/2))
                for i in 1...48 {
                    path.addLine(to: SpiralFlow.point(arm, CGFloat(i)/48 * morph, morph, side))
                }
                ctx.stroke(path, with:.color(.white.opacity(Double(morph))),
                           style: StrokeStyle(lineWidth: side * (arm % 3 == 0 ? 0.046 : 0.024), lineCap:.round, lineJoin:.round))
            }
        }.accessibilityHidden(true)
    }
}

struct DiaryLaunch: View {
    @State private var start = Date()
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TimelineView(.animation) { frame in
                let t = CGFloat(min(1,max(0,frame.date.timeIntervalSince(start)/1.16)))
                VStack(spacing: 24) {
                    MorphingSymbol(progress:t).frame(width:124,height:124)
                    Text("EsyD").font(.title2.bold()).tracking(4).foregroundStyle(.white)
                        .opacity(Double(max(0,(t-0.7)/0.3)))
                }
            }
        }
    }
}

private enum RadialCore {
    static func draw(_ ctx: inout GraphicsContext, _ center: CGPoint, _ radius: CGFloat) {
        let rect = CGRect(x:center.x-radius,y:center.y-radius,width:radius*2,height:radius*2)
        ctx.fill(Path(ellipseIn:rect),with:.radialGradient(Gradient(colors:[.white,.white.opacity(0.18),.clear]),center:center,startRadius:0,endRadius:radius))
        var star = Path()
        for i in 0..<8 {
            let a = CGFloat(i) * .pi / 4
            let r = radius * (i % 2 == 0 ? 0.7 : 0.08)
            let p = CGPoint(x:center.x+cos(a)*r,y:center.y+sin(a)*r)
            if i == 0 { star.move(to:p) } else { star.addLine(to:p) }
        }
        ctx.fill(star,with:.color(.white))
    }
}

struct RadialFlow: View {
    let phase: CGFloat
    var body: some View {
        Canvas { ctx,size in
            let w = size.width, h = size.height
            let c = CGPoint(x:w*0.79,y:h*0.42)
            for i in 0..<54 {
                let a = CGFloat(i/6) * .pi * 2/9 + CGFloat(i%6)*0.036 + 0.08*sin(phase)
                let end = CGPoint(x:c.x+cos(a)*w,y:c.y+sin(a)*w)
                let p = CGPoint(x:c.x+cos(a+0.9)*h*0.5,y:c.y+sin(a+0.9)*h*0.5)
                let q = CGPoint(x:c.x+cos(a-0.4)*w*0.48,y:c.y+sin(a-0.4)*w*0.48)
                var path = Path()
                path.move(to:c)
                path.addCurve(to:end,control1:p,control2:q)
                ctx.stroke(path,with:.color(.white.opacity(i%6 == 0 ? 0.55 : 0.22)),lineWidth:i%6 == 0 ? 1 : 0.45)
                if i%6 == 0 {
                    let t = (phase / (2 * .pi) + CGFloat(i)/54).truncatingRemainder(dividingBy:1)
                    let u = 1-t
                    let x = u*u*u*c.x + 3*u*u*t*p.x + 3*u*t*t*q.x + t*t*t*end.x
                    let y = u*u*u*c.y + 3*u*u*t*p.y + 3*u*t*t*q.y + t*t*t*end.y
                    ctx.fill(Path(ellipseIn:CGRect(x:x-1,y:y-1,width:2,height:2)),with:.color(.white))
                }
            }
            RadialCore.draw(&ctx,c,min(42,h*0.32))
        }
    }
}

struct FlowBackground: View {
    @Environment(\.diaryQuietMotion) private var quiet
    @Environment(\.scenePhase) private var scene
    @EnvironmentObject private var theme: DiaryAppearance
    var busy = false
    var body: some View {
        TimelineView(.animation(minimumInterval:1/24,paused:quiet || scene != .active || !theme.settings.floating)) { frame in
            let period: Double = busy ? 1.8 : 12
            let t = frame.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:period)
            RadialFlow(phase:quiet ? 0 : CGFloat(t/period)*2 * .pi)
        }
        .background(Color(white:theme.settings.surface == .glass ? 0.14 : 0.085))
        .overlay(LinearGradient(colors:[.black.opacity(0.86),.black.opacity(0.58),.clear,.clear],startPoint:.leading,endPoint:.trailing))
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}

// Each edge is shared by adjacent subjects. The two sides use the same
// cubic in opposite directions, including at a change of row height.
private struct FlowCell: Shape {
    let index: Int
    let count: Int
    var bend: CGFloat
    var animatableData: CGFloat {
        get { bend }
        set { bend = newValue }
    }
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let row = index/2, right = index%2 == 1
        let sign: CGFloat = row%2 == 0 ? 1 : -1
        let a = w*(0.5-sign*0.13), b = w*(0.5+sign*0.13)
        let x: CGFloat = right ? w : 0
        let top: CGFloat = row == 0 ? 0 : -sign*13
        let low: CGFloat = (row+1)*2 >= count ? 0 : sign*13
        let c = CGPoint(x:a+sign*w*bend,y:h*0.31)
        let d = CGPoint(x:b-sign*w*bend,y:h*0.69)
        var p = Path()
        p.move(to:CGPoint(x:x,y:top))
        p.addQuadCurve(to:CGPoint(x:a,y:0),control:CGPoint(x:(x+a)/2,y:-top*1.6))
        if index == count-1 && !right {
            p.addQuadCurve(to:CGPoint(x:w,y:top),control:CGPoint(x:(w+a)/2,y:-top*1.6))
            p.addLine(to:CGPoint(x:w,y:h))
        } else {
            p.addCurve(to:CGPoint(x:b,y:h),control1:c,control2:d)
        }
        p.addQuadCurve(to:CGPoint(x:x,y:h+low),control:CGPoint(x:(x+b)/2,y:h-low*1.6))
        p.closeSubpath()
        return p
    }
}

struct OrganicHomework<Row: View>: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.diaryQuietMotion) private var quiet
    let items: [Homework]
    let compact: Bool
    let detail: (Homework) -> Row
    @State private var selected: Int?
    @State private var large = false
    @State private var page = 12

    var body: some View {
        let groups = Dictionary(grouping:items,by:\.subjectId)
        let ids = groups.keys.sorted {
            let lhs = groups[$0]?.first?.due ?? 0, rhs = groups[$1]?.first?.due ?? 0
            return lhs == rhs ? $0 < $1 : lhs < rhs
        }
        let visible = Array(ids.prefix(compact ? 4 : page))
        let height: CGFloat = compact ? 90 : (large ? 158 : 116)
        VStack(spacing: 0) {
            if !compact && !visible.isEmpty {
                Button(large ? "−  Обычный размер" : "＋  Крупнее") {
                    DiaryMotion.change(quiet) { large.toggle() }
                }.font(.caption.bold()).frame(maxWidth:.infinity,minHeight:44,alignment:.trailing)
            }
            VStack(spacing:0) {
                ForEach(0..<((visible.count+1)/2),id:\.self) { row in
                    GeometryReader { proxy in
                        ZStack {
                            ForEach(row*2..<min(row*2+2,visible.count),id:\.self) { index in
                                let id = visible[index]
                                cell(id, index, visible.count, groups[id]?.count ?? 0, proxy.size)
                            }
                        }
                    }.frame(height:height)
                    if let id = selected, visible.indices.contains(row*2),
                       visible[row*2..<min(row*2+2,visible.count)].contains(id) {
                        LazyVStack(spacing:8) {
                            ForEach(groups[id] ?? []) { task in detail(task) }
                        }.padding(.horizontal,8).padding(.vertical,17)
                        .transition(quiet ? .opacity : .scale(scale:0.93,anchor:.top).combined(with:.opacity))
                    }
                }
            }.background(Color(white:0.07)).clipShape(RoundedRectangle(cornerRadius:23))
            if !compact && visible.count < ids.count {
                Button("Ещё предметы") { page += 12 }.frame(minHeight:44)
            }
        }
    }

    private func cell(_ id:Int, _ i:Int, _ count:Int, _ total:Int, _ size:CGSize) -> some View {
        let chosen = selected == id
        let single = i%2 == 0 && i == count-1
        let x: CGFloat = single ? 0.5 : (i%2 == 0 ? 0.24 : 0.76)
        let name = store.diary.subject(id)?.name ?? "Без предмета"
        let shape = FlowCell(index:i,count:count,bend:selected == nil ? 0.24 : 0.09)
        return Button {
            DiaryMotion.change(quiet) { selected = chosen ? nil : id }
        } label: {
            ZStack {
                shape.fill(Color(white:chosen ? 0.94 : 0.10+Double((i*3)%5)*0.032))
                shape.stroke(.white.opacity(0.47),lineWidth:0.8)
                VStack(spacing:1) {
                    Text(String(total)).font(.system(size:large ? 39 : 27,weight:.medium,design:.monospaced))
                    Text(name).font(large ? .body : .caption).lineLimit(2).minimumScaleFactor(0.75)
                }
                .foregroundStyle(chosen ? Color.black : Color.white)
                .frame(width:size.width*(single ? 0.85 : 0.38))
                .position(x:x*size.width,y:size.height/2)
            }.contentShape(shape)
        }.buttonStyle(.plain).accessibilityLabel("\(name), заданий \(total)")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
