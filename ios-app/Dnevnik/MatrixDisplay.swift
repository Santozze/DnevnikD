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

struct PaperStack: View {
    let unfolded: Bool
    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                let color = [Color(red: 0.41, green: 0.87, blue: 0.69),
                             Color(red: 0.69, green: 0.55, blue: 0.99), Color(red: 1, green: 0.97, blue: 0.87)][i]
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color)
                        .shadow(color: .black.opacity(0.13), radius: 3, y: 3)
                    if i == 2 {
                        VStack(alignment: .leading, spacing: 5) {
                            Image(systemName: "checkmark.circle.fill").font(.title3)
                            Capsule().frame(width: 32, height: 3)
                            Capsule().frame(width: 21, height: 3).opacity(0.5)
                        }.foregroundStyle(Color(red: 0.12, green: 0.1, blue: 0.22))
                    }
                }
                .frame(width: 52, height: 63)
                .rotationEffect(.degrees(unfolded ? Double(i - 1) * 17 - 4 : 0))
                .offset(x: unfolded ? CGFloat(i - 1) * 8 : 0, y: unfolded ? CGFloat(1 - i) * 3 : 0)
            }
        }
    }
}

struct DiaryLaunch: View {
    @Environment(\.diaryQuietMotion) private var quiet
    @State private var reveal = false
    var body: some View {
        ZStack {
            Color(red: 0.0745, green: 0.0667, blue: 0.1373).ignoresSafeArea()
            Image("LaunchMark").resizable().frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .rotationEffect(.degrees(reveal ? 0 : -8))
                .offset(x: reveal ? -61 : 0).scaleEffect(reveal ? 0.88 : 1)
            Text("EsyD").font(.system(size: 39, weight: .bold, design: .rounded))
                .tracking(-1).foregroundStyle(.white)
                .mask(alignment: .leading) { Rectangle().frame(width: reveal ? 125 : 0) }
                .offset(x: reveal ? 40 : 24)
        }
        .onAppear {
            if !quiet { withAnimation(.spring(response: 0.44, dampingFraction: 0.79)) { reveal = true } }
        }.accessibilityHidden(true)
    }
}

struct HomeworkDrops: View {
    let items: [Homework]
    let subjects: [Subject]
    let today: Int
    var open: (Homework, CGPoint?) -> Void
    var showAll: () -> Void

    @Environment(\.diaryQuietMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var theme: DiaryAppearance
    @State private var startedAt = Date.now
    @State private var poppedIDs: Set<Int> = []

    var body: some View {
        let visible = Array(items.prefix(9))
        let rows = max(1, (visible.count + 2) / 3)
        let animate = !reduceMotion && scenePhase == .active && theme.settings.floating

        VStack(spacing: 10) {
            GeometryReader { proxy in
                TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !animate)) { frame in
                    let time = animate ? frame.date.timeIntervalSince(startedAt) * theme.settings.speed : 0
                    ZStack {
                        OrganicFieldBackdrop(theme: theme)
                        ForEach(Array(visible.enumerated()), id: \.element.id) { entry in
                            taskShape(entry.element, index: entry.offset, proxy: proxy, time: time, animate: animate)
                        }
                    }
                }
            }
            .aspectRatio(3 / (CGFloat(rows) * 0.94), contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay { GlassRim(radius: 28) }

            if items.count > visible.count {
                Button("Все задания (\(items.count))", action: showAll).buttonStyle(MaterialAction())
            }
        }
    }

    private func taskShape(_ item: Homework, index: Int, proxy: GeometryProxy, time: Double, animate: Bool) -> some View {
        let columns = 3
        let cellWidth = proxy.size.width / CGFloat(columns)
        let cellHeight = cellWidth * 0.94
        let column = index % columns
        let row = index / columns
        let centerX = (CGFloat(column) + 0.5) * cellWidth
        let centerY = (CGFloat(row) + 0.5) * cellHeight
        let seed = Double(index) * 1.37
        let driftX = animate ? CGFloat(sin(time * 0.43 + seed) * 3.2) : 0
        let driftY = animate ? CGFloat(cos(time * 0.37 + seed * 1.2) * 3.0) : 0
        let phase = CGFloat(time * 0.34) + CGFloat(index) * 0.83
        let subject = subjects.first { $0.id == item.subjectId }
        let name = subject?.short.or(String((subject?.name ?? "Задание").prefix(7))) ?? "Задание"
        let dayDelta = item.due - today
        let due = item.done ? "готово" : (dayDelta < 0 ? "просрочено" : (dayDelta == 0 ? "сегодня" : "через \(dayDelta) дн."))
        let popped = poppedIDs.contains(item.id)
        let fieldFrame = proxy.frame(in: .named("diaryViewport"))

        return Button {
            if item.done {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.56)) {
                    _ = poppedIDs.insert(item.id)
                }
            } else {
                open(item, CGPoint(x: fieldFrame.minX + centerX, y: fieldFrame.minY + centerY))
            }
        } label: {
            ZStack {
                OrganicBlobShape(phase: phase)
                    .fill(item.done ? Color(white: 0.58).opacity(0.34) : theme.accent.opacity(0.96))
                    .overlay {
                        OrganicBlobShape(phase: phase).stroke(Color.white.opacity(item.done ? 0.17 : 0.42), lineWidth: 1)
                    }
                    .shadow(color: item.done ? .clear : theme.accent.opacity(0.18), radius: 12, x: 0, y: 5)

                VStack(spacing: 4) {
                    Text(name)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .lineLimit(2).minimumScaleFactor(0.68)
                        .multilineTextAlignment(.center)
                    Text(due)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.72)
                }
                .foregroundStyle(item.done ? Color.white.opacity(0.72) : Color.black.opacity(0.88))
                .padding(8)
            }
            .frame(width: cellWidth * 0.88, height: cellHeight * 0.86)
            .scaleEffect(popped ? 0.52 : 1)
            .opacity(popped ? 0 : 1)
            .blur(radius: animate && (theme.settings.motionBlur ?? true) ? 0.18 : 0)
            .contentShape(OrganicBlobShape(phase: phase))
        }
        .buttonStyle(.plain)
        .frame(width: cellWidth, height: cellHeight)
        .position(x: centerX + driftX, y: centerY + driftY)
        .allowsHitTesting(!popped)
        .accessibilityLabel("\(name), \(due)")
        .accessibilityHint(item.done ? "Убрать выполненное задание со стены" : "Открыть задание")
    }
}

private struct OrganicBlobShape: Shape {
    var phase: CGFloat

    func path(in rect: CGRect) -> Path {
        let count = 8
        let points: [CGPoint] = (0..<count).map { index in
            let angle = Double(index) * 2 * Double.pi / Double(count) - Double.pi / 2
            let wave = 1 + 0.055 * sin(Double(phase) + angle * 2.0) + 0.028 * cos(Double(phase) * 0.72 + angle * 3.0)
            return CGPoint(x: rect.midX + CGFloat(cos(angle) * Double(rect.width) * 0.47 * wave),
                           y: rect.midY + CGFloat(sin(angle) * Double(rect.height) * 0.47 * wave))
        }
        func midpoint(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
            CGPoint(x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5)
        }
        var path = Path()
        path.move(to: midpoint(points[0], points[1]))
        for index in 1...count {
            let control = points[index % count]
            let next = points[(index + 1) % count]
            path.addQuadCurve(to: midpoint(control, next), control: control)
        }
        path.closeSubpath()
        return path
    }
}

private struct OrganicFieldBackdrop: View {
    @ObservedObject var theme: DiaryAppearance

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            context.fill(Path(bounds), with: .linearGradient(
                Gradient(colors: [theme.raised, theme.surface, theme.tone(0.075)]),
                startPoint: .zero,
                endPoint: CGPoint(x: size.width, y: size.height)
            ))

            let spacing: CGFloat = 22
            let columns = Int(size.width / spacing) + 1
            let rows = Int(size.height / spacing) + 1
            for row in 0..<rows {
                for column in 0..<columns {
                    let x = CGFloat(column) * spacing + 11
                    let y = CGFloat(row) * spacing + 11
                    let rect = CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6)
                    context.fill(Path(ellipseIn: rect), with: .color(theme.accent.opacity(0.20)))
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
