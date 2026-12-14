from pathlib import Path

ROOT = Path("Dnevnik")

def replace_once(path, old, new):
    file = ROOT / path
    text = file.read_text(encoding="utf-8")
    if old not in text:
        raise SystemExit(f"Expected source block not found: {path}")
    file.write_text(text.replace(old, new, 1), encoding="utf-8")

# 1. Settings control in the top-left, while preserving the bottom tab bar.
replace_once("DiaryHome.swift",
"""case settings, appearance, subjects, bells, school, assistant
""",
"""case settings, appearance, subjects, bells, school, assistant, assistantPrompt(String)
""")
replace_once("DiaryHome.swift",
"""        case .assistant: return "assistant"
""",
"""        case .assistant: return "assistant"
        case .assistantPrompt(let prompt): return "assistant-prompt-\\(prompt.hashValue)"
""")
replace_once("DiaryHome.swift",
"""    private func statusMenu(_ moment: LessonMoment) -> some View {
        Menu {
            Button("Уроки сегодня", diaryIcon: "calendar") { goToDay(moment.today) }
            commonMenu
        } label: {
            HStack(spacing: 8) {
                Circle().fill(theme.accent).frame(width: 7, height: 7)
                Text(moment.status).font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 16).padding(.vertical, 7)
            .background(theme.raised, in: Capsule())
            .overlay { GlassRim(radius: 24) }
            .frame(minHeight: 44)
        }
        .accessibilityHint("Открыть меню дневника")
    }
""",
"""    private func statusMenu(_ moment: LessonMoment) -> some View {
        HStack(spacing: 12) {
            Button { sheet = .settings } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(theme.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay { GlassRim(radius: 16) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Настройки")

            Spacer(minLength: 8)

            Menu {
                Button("Уроки сегодня", diaryIcon: "calendar") { goToDay(moment.today) }
                commonMenu
            } label: {
                HStack(spacing: 8) {
                    Circle().fill(theme.accent).frame(width: 7, height: 7)
                    Text(moment.status).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                .padding(.horizontal, 15).padding(.vertical, 7)
                .background(theme.raised, in: Capsule())
                .overlay { GlassRim(radius: 24) }
                .frame(minHeight: 44)
            }
            .accessibilityHint("Открыть меню дневника")
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: 650)
    }
""")
replace_once("DiaryHome.swift",
"""            case .assistant: AssistantScreen()
            case .note(let item): NoteEditor(item)
""",
"""            case .assistant: AssistantScreen()
            case .assistantPrompt(let prompt): AssistantScreen(initialPrompt: prompt)
            case .note(let item): NoteEditor(item)
""")
replace_once("DiaryHome.swift",
"""                        HomeworkEditor(draftItem, close: closeHomework)
""",
"""                        HomeworkEditor(draftItem, close: closeHomework, askAssistant: { prompt in
                            closeHomework()
                            sheet = .assistantPrompt(prompt)
                        })
""")

# 2. Remove the large digital clock and make the lesson status compact.
wall = ROOT / "DiaryWall.swift"
text = wall.read_text(encoding="utf-8")
text = text.replace("    @State private var formed = false\n", "", 1)
start = text.find("                MatrixDisplay(text: SchoolCalendar.time(moment.minute)")
if start < 0:
    raise SystemExit("Clock view not found in DiaryWall.swift")
end_marker = "                .buttonStyle(.plain)"
end = text.find(end_marker, start)
if end < 0:
    raise SystemExit("Clock/status button ending not found in DiaryWall.swift")
end += len(end_marker)
new_status = """                Button { showDay(moment.today) } label: {
                    HStack(spacing: 10) {
                        Circle().fill(theme.accent).frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(moment.status).font(.subheadline.weight(.semibold))
                            Text(moment.detail).font(.caption).foregroundStyle(DiaryPalette.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        Image(systemName: "arrow.up.right").font(.caption.weight(.semibold))
                            .foregroundStyle(theme.accent)
                    }
                    .frame(minHeight: 42)
                }
                .buttonStyle(.plain)"""
text = text[:start] + new_status + text[end:]
text = text.replace(
    'PanelCaption(title: "Капли · Домашка", detail: "\\(wallTasks.count) " + diaryPlural(wallTasks.count, "капля", "капли", "капель"))',
    'PanelCaption(title: "Домашние задания", detail: "\\(wallTasks.count) " + diaryPlural(wallTasks.count, "задание", "задания", "заданий"))',
    1
)
text = text.replace(
"""                        .background { DropFieldBackdrop(time: 0, theme: theme) }
                        .clipShape(RoundedRectangle(cornerRadius: 24))
""",
"""                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(DiaryPalette.outline, lineWidth: 1) }
""",
1
)
text = text.replace(
"""        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.62)) { formed = true }
        }
""", "", 1)
wall.write_text(text, encoding="utf-8")

# 3. Replace draggable bubbles with softly moving, grid-snapped organic forms.
matrix = ROOT / "MatrixDisplay.swift"
text = matrix.read_text(encoding="utf-8")
marker = "struct HomeworkDrops: View {"
if marker not in text:
    raise SystemExit("HomeworkDrops declaration not found")
new_tail = '''struct HomeworkDrops: View {
    let items: [Homework]
    let subjects: [Subject]
    let today: Int
    var open: (Homework, CGPoint?) -> Void
    var showAll: () -> Void

    @Environment(\\.diaryQuietMotion) private var reduceMotion
    @Environment(\\.scenePhase) private var scenePhase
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
                        ForEach(Array(visible.enumerated()), id: \\.element.id) { entry in
                            taskShape(entry.element, index: entry.offset, proxy: proxy, time: time, animate: animate)
                        }
                    }
                }
            }
            .aspectRatio(3 / (CGFloat(rows) * 0.94), contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay { GlassRim(radius: 28) }

            if items.count > visible.count {
                Button("Все задания (\\(items.count))", action: showAll).buttonStyle(MaterialAction())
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
        let due = item.done ? "готово" : (dayDelta < 0 ? "просрочено" : (dayDelta == 0 ? "сегодня" : "через \\(dayDelta) дн."))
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
        .accessibilityLabel("\\(name), \\(due)")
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
'''
matrix.write_text(text[:text.index(marker)] + new_tail, encoding="utf-8")

# 4. Add a contextual assistant action to each open homework item.
replace_once("Editors.swift",
"""    let close: () -> Void
    let original: Homework?
""",
"""    let close: () -> Void
    let askAssistant: (String) -> Void
    let original: Homework?
""")
replace_once("Editors.swift",
"""    init(_ item: Homework?, close: @escaping () -> Void) {
        self.close = close
        original = item
""",
"""    init(_ item: Homework?, close: @escaping () -> Void, askAssistant: @escaping (String) -> Void) {
        self.close = close
        self.askAssistant = askAssistant
        original = item
""")
replace_once("Editors.swift",
"""            if let materials = original?.materials, !materials.isEmpty {
                ForEach(Array(materials.enumerated()), id: \\.offset) { _, material in Link(material.title, destination: material.url) }
            }
""",
"""            if let materials = original?.materials, !materials.isEmpty {
                ForEach(Array(materials.enumerated()), id: \\.offset) { _, material in Link(material.title, destination: material.url) }
            }
            if original != nil {
                Button {
                    let subjectName = store.diary.subject(subject)?.name ?? "предмет"
                    let taskText = text.clean.isEmpty ? "описание пока не заполнено" : text.clean
                    let prompt = "Помоги разобраться с домашним заданием по предмету \\(subjectName). Срок: \\(SchoolCalendar.title(SchoolCalendar.day(date))). Задание: \\(taskText)"
                    askAssistant(prompt)
                } label: {
                    Label("Обсудить с ассистентом", systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(MaterialAction())
            }
""")
replace_once("Editors.swift",
"""            Section {
                NavigationLink { AppearanceScreen() } label: { Label("Оформление", systemImage: "paintpalette") }
                NavigationLink { DiaryBadges() } label: { Label("Значки дневника", systemImage: "seal") }
            }
            Section("Расписание") {
""",
"""            Section("Приложение") {
                NavigationLink { AppearanceScreen() } label: { Label("Оформление", systemImage: "paintpalette") }
                NavigationLink { AssistantScreen() } label: { Label("Ассистент", systemImage: "sparkles") }
                NavigationLink { SchoolScreen() } label: { Label("Моя школа", systemImage: "graduationcap") }
                NavigationLink { DiaryBadges() } label: { Label("Значки дневника", systemImage: "seal") }
            }
            Section("Расписание") {
""")

# 5. Prefill the assistant composer with the selected assignment.
replace_once("AssistantScreen.swift",
"""    @State private var draft = ""
    @State private var configuration = false
""",
"""    @State private var draft: String
    @State private var configuration = false
""")
replace_once("AssistantScreen.swift",
"""    @State private var clearing = false

    var body: some View {
""",
"""    @State private var clearing = false

    init(initialPrompt: String? = nil) {
        _draft = State(initialValue: initialPrompt ?? "")
    }

    var body: some View {
""")

# 6. Rename the motion option to match the new organic shapes.
replace_once("Appearance.swift",
"""Toggle("Парение капель", isOn: theme.binding(\\.floating))""",
"""Toggle("Плавное движение форм", isOn: theme.binding(\\.floating))""")

# 7. Fix the storyboard metadata which caused Xcode's IBDocumentUnarchiving error.
storyboard = ROOT / "LaunchScreen.storyboard"
text = storyboard.read_text(encoding="utf-8")
if 'toolsVersion="23000"' not in text:
    text = text.replace('version="3.0" targetRuntime=', 'version="3.0" toolsVersion="23000" targetRuntime=', 1)
storyboard.write_text(text, encoding="utf-8")

# 8. Use the Xcode 16 lipo command syntax (input file precedes the operation).
ipa_script = Path("scripts/build-ipa.sh")
script_text = ipa_script.read_text(encoding="utf-8")
old_lipo = 'xcrun lipo -verify_arch arm64 "$app/Dnevnik"'
new_lipo = 'xcrun lipo "$app/Dnevnik" -verify_arch arm64'
if old_lipo not in script_text:
    raise SystemExit("Expected lipo verification command not found in scripts/build-ipa.sh")
ipa_script.write_text(script_text.replace(old_lipo, new_lipo, 1), encoding="utf-8")

print("Dnevnik UI redesign, storyboard fix, and IPA packaging fix applied.")
