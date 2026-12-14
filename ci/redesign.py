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



# 9. Native iOS redesign for the school profile, grades, dashboard and editors.
def patch_swift(path, old, new, label):
    file = ROOT / path
    source = file.read_text(encoding="utf-8")
    if old not in source:
        raise SystemExit(f"Expected iOS design block not found ({label}) in {path}")
    file.write_text(source.replace(old, new, 1), encoding="utf-8")

# Replace the decorative dotted count with a compact native iOS count capsule.
patch_swift("DiaryHome.swift",
"""                MatrixDisplay(text: String(total)).frame(height: 32)
                    .accessibilityLabel(tab == .tasks ? "Активных заданий \\(total)" : (markSort == "date" ? "Оценок \\(total)" : "Предметов с оценками \\(total)"))""",
"""                HStack(spacing: 7) {
                    Image(systemName: tab == .tasks ? "checklist" : "chart.bar.fill")
                        .font(.caption.weight(.bold))
                    Text(String(total))
                        .font(.system(size: 19, weight: .bold, design: .rounded).monospacedDigit())
                }
                .foregroundStyle(theme.accent)
                .padding(.horizontal, 13)
                .frame(height: 38)
                .background(theme.accentContainer, in: Capsule())
                .overlay { Capsule().strokeBorder(DiaryPalette.outline, lineWidth: 0.8) }
                .accessibilityLabel(tab == .tasks ? "Активных заданий \\(total)" : (markSort == "date" ? "Оценок \\(total)" : "Предметов с оценками \\(total)"))""",
"native count capsule")

# Replace the small status pill inside the top navigation with a two-line status control.
patch_swift("DiaryHome.swift",
"""                HStack(spacing: 8) {
                    Circle().fill(theme.accent).frame(width: 7, height: 7)
                    Text(moment.status).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                .padding(.horizontal, 15).padding(.vertical, 7)
                .background(theme.raised, in: Capsule())
                .overlay { GlassRim(radius: 24) }
                .frame(minHeight: 44)""",
"""                HStack(spacing: 10) {
                    Image(systemName: moment.current != nil ? "book.fill" : (moment.next != nil ? "clock.fill" : "checkmark.circle.fill"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.accent)
                        .frame(width: 32, height: 32)
                        .background(theme.accentContainer, in: Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(moment.status).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(moment.detail).font(.caption2).foregroundStyle(DiaryPalette.secondary).lineLimit(1)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(theme.surface, in: Capsule())
                .overlay { GlassRim(radius: 24) }
                .frame(minHeight: 44)""",
"top lesson status")

# Improve the status panel and assistant banner on the home wall.
patch_swift("DiaryWall.swift",
"""                Button { showDay(moment.today) } label: {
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
                .buttonStyle(.plain)""",
"""                Button { showDay(moment.today) } label: {
                    HStack(spacing: 13) {
                        Image(systemName: moment.current != nil ? "book.fill" : (moment.next != nil ? "clock.fill" : "checkmark"))
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(theme.accent)
                            .frame(width: 44, height: 44)
                            .background(theme.accentContainer, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(moment.status).font(.headline.weight(.semibold))
                            Text(moment.detail).font(.caption).foregroundStyle(DiaryPalette.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 5)
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(theme.accent)
                    }
                    .padding(14)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay { GlassRim(radius: 22) }
                }
                .buttonStyle(DiaryPress(radius: 22))""",
"wall lesson status card")

patch_swift("DiaryWall.swift",
"""            Button { open(.assistant) } label: {
                HStack(spacing: 14) {
                    ParticleOrb().frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ассистент").font(.headline.weight(.medium))
                        Text("спроси или поручи что угодно").font(.caption).foregroundStyle(DiaryPalette.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up").font(.headline.bold())
                        .foregroundStyle(.black).frame(width: 37, height: 37).background(theme.accent, in: Circle())
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(theme.raised, in: Capsule())
                .overlay { GlassRim(radius: 40) }
            }
            .buttonStyle(DiaryPress(radius: 40))""",
"""            Button { open(.assistant) } label: {
                HStack(spacing: 13) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .fill(LinearGradient(colors: [theme.accent, theme.accent.opacity(0.58)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 49, height: 49)
                        Image(systemName: "sparkles")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(.black)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Ассистент").font(.headline.weight(.semibold))
                        Text("Помощь с учёбой и заданиями").font(.caption).foregroundStyle(DiaryPalette.secondary)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.up.right")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.black)
                        .frame(width: 38, height: 38)
                        .background(theme.accent, in: Circle())
                }
                .padding(14)
                .background(theme.surface, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
                .overlay { GlassRim(radius: 23) }
            }
            .buttonStyle(DiaryPress(radius: 23))""",
"assistant feature card")

# Replace the dot-matrix weekly chart with a readable seven-day overview.
patch_swift("DiaryWall.swift",
"WeekDots(week: week, moment: moment)",
"WeekOverview(week: week, moment: moment)",
"week overview use")
patch_swift("DiaryWall.swift",
"""                        MatrixDisplay(text: String(tasks.count)).frame(height: 37)""",
"""                        Text(String(tasks.count))
                            .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(theme.accent)
                            .frame(height: 40)""",
"active task counter")

with (ROOT / "DiaryWall.swift").open("a", encoding="utf-8") as file:
    file.write(r"""

private struct WeekOverview: View {
    @EnvironmentObject private var theme: DiaryAppearance
    let week: [[TimedLesson]]
    let moment: LessonMoment

    var body: some View {
        let all = week.flatMap { $0 }
        let finished = all.filter { $0.date < moment.today || ($0.date == moment.today && $0.end <= moment.minute) }.count
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("УЧЕБНАЯ НЕДЕЛЯ").font(.caption2.weight(.bold)).tracking(1.15)
                    Text("Прогресс занятий").font(.headline.weight(.semibold))
                }
                Spacer()
                Text("\(finished)/\(all.count)")
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(theme.accent)
            }
            HStack(spacing: 6) {
                ForEach(week.indices, id: \.self) { index in
                    let day = SchoolCalendar.monday(moment.today) + index
                    let count = week[index].count
                    let done = week[index].filter { $0.date < moment.today || ($0.date == moment.today && $0.end <= moment.minute) }.count
                    VStack(spacing: 6) {
                        Text(SchoolCalendar.title(day, pattern: "EE").prefix(2).uppercased())
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(DiaryPalette.secondary)
                        Text(SchoolCalendar.title(day, pattern: "d"))
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(day == moment.today ? .black : .white)
                            .frame(width: 29, height: 29)
                            .background(day == moment.today ? theme.accent : theme.raised, in: Circle())
                        GeometryReader { proxy in
                            VStack(spacing: 2) {
                                ForEach(0..<max(1, min(6, count)), id: \.self) { row in
                                    Capsule().fill(row < done ? theme.accent : DiaryPalette.outline)
                                        .frame(height: 3)
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        }
                        .frame(height: CGFloat(max(1, min(6, count))) * 5)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .diaryCard()
        .accessibilityLabel("Неделя. Завершено \(finished) из \(all.count) уроков")
    }
}
""")

# Modernize the connected school profile and its settings without changing sync logic.
school_file = ROOT / "SchoolScreen.swift"
school = school_file.read_text(encoding="utf-8")
start = school.index("    private func connected(_ session: SchoolSession) -> some View {")
end = school.index("    private var remoteHomework: some View {", start)
new_connected = r'''    private func connected(_ session: SchoolSession) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("ШКОЛЬНЫЙ ПРОФИЛЬ")
                            .font(.caption2.weight(.bold)).tracking(1.25)
                            .foregroundStyle(DiaryPalette.secondary)
                        Text(store.state.school.profile?.name.or(session.region.title) ?? session.region.title)
                            .font(.title2.bold())
                    }
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(DiaryPalette.signal)
                }
                if let profile = store.state.school.profile {
                    let info = [profile.className, profile.school].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !info.isEmpty {
                        Label(info, systemImage: "graduationcap.fill")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(DiaryPalette.secondary)
                    }
                }
                HStack(spacing: 7) {
                    Circle().fill(DiaryPalette.signal).frame(width: 7, height: 7)
                    Text("Подключено через \(session.region.title)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DiaryPalette.secondary)
                }
                HStack {
                    if let updated = store.state.school.updated {
                        Label(updated.formatted(date: .abbreviated, time: .shortened), systemImage: "arrow.clockwise")
                            .font(.caption).foregroundStyle(DiaryPalette.secondary)
                    }
                    Spacer(minLength: 4)
                    Button {
                        Task { _ = await store.sync(force: true) }
                    } label: {
                        Label(store.syncing ? "Обновление" : "Обновить", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(MaterialAction(filled: true))
                    .disabled(store.syncing)
                }
                Button("Выйти из аккаунта", role: .destructive) { disconnect = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DiaryPalette.error)
            }
            .diaryCard(radius: 25, fill: DiaryPalette.container)

            VStack(alignment: .leading, spacing: 15) {
                Text("СИНХРОНИЗАЦИЯ")
                    .font(.caption2.weight(.bold)).tracking(1.2)
                    .foregroundStyle(DiaryPalette.secondary)
                Toggle(isOn: Binding(get: { store.autoSync }, set: { value in
                    store.autoSync = value
                    if value { Task { _ = await store.sync(force: true) } }
                })) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Автосинхронизация").font(.subheadline.weight(.semibold))
                        Text("Обновлять школьные данные автоматически").font(.caption).foregroundStyle(DiaryPalette.secondary)
                    }
                }
                .tint(DiaryPalette.signal)
                Toggle(isOn: Binding(get: { store.notifications }, set: { value in
                    if !value { store.notifications = false; return }
                    Task {
                        do {
                            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
                            store.notifications = granted
                            if !granted { store.schoolError = "Разрешите уведомления в настройках iOS." }
                        } catch { store.schoolError = error.localizedDescription }
                    }
                })) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Уведомления об оценках").font(.subheadline.weight(.semibold))
                        Text("Сообщать о новых результатах").font(.caption).foregroundStyle(DiaryPalette.secondary)
                    }
                }
                .tint(DiaryPalette.signal)
                Button {
                    store.applySchool()
                } label: {
                    Label("Перенести данные в Дневник", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(MaterialAction(filled: true))
                .disabled(store.state.school.updated == nil)
            }
            .diaryCard(radius: 25)

            DiarySegments(selection: $tab, values: [(.marks, "Оценки"), (.tasks, "ДЗ"), (.lessons, "Уроки")],
                          label: "Данные школы")
            switch tab {
            case .marks: MarksPanel(onlySchool: true)
            case .tasks: remoteHomework
            case .lessons:
                WeekSelector(day: $day)
                let schedule = store.schoolSchedule(day)
                if schedule.isEmpty {
                    EmptyRow(text: store.state.school.coveredDays.contains(day) ? "Уроков нет" : "Эта неделя отсутствует в кэше",
                             icon: "calendar")
                }
                ForEach(schedule) { TimedLessonRow(lesson: $0) }
                if !store.state.school.coveredDays.contains(day) {
                    Button("Загрузить неделю") { Task { await store.loadWeek(day) } }.disabled(store.syncing)
                        .buttonStyle(MaterialAction())
                }
            case .wall: EmptyView()
            }
        }
    }

'''
school = school[:start] + new_connected + school[end:]
# Use structured task cards while preserving the original school data and links.
old_remote = r'''    private var remoteHomework: some View {
        let homework = store.state.pendingHomework.sorted { $0.due < $1.due }
        return VStack(alignment: .leading, spacing: 12) {
            if homework.isEmpty { EmptyRow(text: "Заданий нет", icon: "checklist") }
            ForEach(Array(homework.enumerated()), id: \.offset) { _, task in
                VStack(alignment: .leading, spacing: 7) {
                    Text(task.subject).font(.headline)
                    LessonMeta(text: SchoolCalendar.title(task.due))
                    if !task.text.isEmpty { Text(task.text).textSelection(.enabled) }
                    ForEach(Array(task.materials.enumerated()), id: \.offset) { _, material in
                        Link(material.title, destination: material.url)
                    }
                }
                .diaryCard()
            }
        }
    }
'''
new_remote = r'''    private var remoteHomework: some View {
        let homework = store.state.pendingHomework.sorted { $0.due < $1.due }
        return VStack(alignment: .leading, spacing: 11) {
            if homework.isEmpty { EmptyRow(text: "Заданий нет", icon: "checklist") }
            ForEach(Array(homework.enumerated()), id: \.offset) { _, task in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        Image(systemName: "book.closed.fill")
                            .foregroundStyle(DiaryPalette.signal)
                            .frame(width: 36, height: 36)
                            .background(DiaryPalette.highest, in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(task.subject).font(.headline)
                            Text(SchoolCalendar.title(task.due)).font(.caption).foregroundStyle(DiaryPalette.secondary)
                        }
                        Spacer()
                    }
                    if !task.text.isEmpty { Text(task.text).font(.subheadline).textSelection(.enabled) }
                    ForEach(Array(task.materials.enumerated()), id: \.offset) { _, material in
                        Link(destination: material.url) {
                            Label(material.title, systemImage: "paperclip")
                                .font(.subheadline.weight(.medium))
                        }
                    }
                }
                .diaryCard(radius: 22)
            }
        }
    }
'''
if old_remote not in school:
    raise SystemExit("Expected school homework list not found")
school_file.write_text(school.replace(old_remote, new_remote, 1), encoding="utf-8")

# Add a native summary and clear grade rows; keep source marks and filtering intact.
marks_file = ROOT / "Marks.swift"
marks = marks_file.read_text(encoding="utf-8")
old_panel = r'''        LazyVStack(alignment: .leading, spacing: 11) {
            DiarySegments(selection: Binding(get: { sort == "date" }, set: { sort = $0 ? "date" : "subject" }),
'''
new_panel = r'''        LazyVStack(alignment: .leading, spacing: 12) {
            if !visible.isEmpty {
                let weighted = visible.compactMap { mark -> (Int, Int)? in
                    guard let number = mark.number else { return nil }
                    return (number, max(1, min(1000, mark.weight)))
                }
                let weightTotal = weighted.reduce(0) { $0 + $1.1 }
                let mean = weightTotal > 0
                    ? String(format: "%.2f", Double(weighted.reduce(0) { $0 + $1.0 * $1.1 }) / Double(weightTotal))
                    : "—"
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("УСПЕВАЕМОСТЬ").font(.caption2.weight(.bold)).tracking(1.1)
                            .foregroundStyle(DiaryPalette.secondary)
                        Text("Средний балл").font(.subheadline.weight(.medium))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(mean.replacingOccurrences(of: ".", with: ","))
                            .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                        Text("\\(visible.count) оценок").font(.caption).foregroundStyle(DiaryPalette.secondary)
                    }
                }
                .diaryCard(radius: 22, fill: theme.accentContainer)
            }
            DiarySegments(selection: Binding(get: { sort == "date" }, set: { sort = $0 ? "date" : "subject" }),
'''
if old_panel not in marks:
    raise SystemExit("Expected MarksPanel list block not found")
marks = marks.replace(old_panel, new_panel, 1)

old_row = r'''                Button { pick(mark) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        let prefix = subject ? SchoolCalendar.title(mark.date, pattern: "d MMM") : mark.subject
                        Text(prefix + "  ·  " + mark.value + (mark.weight > 1 ? "  ×\(mark.weight)" : ""))
                            .font(.subheadline)
                        if !mark.form.isEmpty { Text(mark.form).font(.caption) }
                        if !mark.comment.isEmpty { Text(mark.comment).font(.caption) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).contentShape(Rectangle())
                }
'''
new_row = r'''                Button { pick(mark) } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            let prefix = subject ? SchoolCalendar.title(mark.date, pattern: "d MMM") : mark.subject
                            Text(prefix).font(.subheadline.weight(.semibold))
                            if !mark.form.isEmpty { Text(mark.form).font(.caption).foregroundStyle(DiaryPalette.secondary) }
                            if !mark.comment.isEmpty { Text(mark.comment).font(.caption).foregroundStyle(DiaryPalette.secondary).lineLimit(2) }
                        }
                        Spacer(minLength: 4)
                        MarkBadge(mark: mark)
                    }
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
'''
if old_row not in marks:
    raise SystemExit("Expected grade row block not found")
marks = marks.replace(old_row, new_row, 1)
marks_file.write_text(marks, encoding="utf-8")

# Refine the homework editor into a native iOS sheet-like workspace.
editors_file = ROOT / "Editors.swift"
editors = editors_file.read_text(encoding="utf-8")
old_body_start = r'''    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(store.diary.subject(subject)?.name ?? "Новое задание")
                    .font(.title2.bold()).frame(maxWidth: .infinity, alignment: .leading)
                Button(action: close) {
                    Image(systemName: "xmark").frame(width: 40, height: 40)
                        .overlay { Circle().strokeBorder(DiaryPalette.outline) }
                }.accessibilityLabel("Закрыть")
            }
            ViewThatFits(in: .vertical) {
                fields.fixedSize(horizontal: false, vertical: true)
                ScrollView { fields }.scrollDismissesKeyboard(.interactively)
            }
            HStack(spacing: 9) {
                if original != nil {
                    Button("Удалить") { confirmingDelete = true }.buttonStyle(MaterialAction())
                }
                Button(action: save) { Text("Сохранить").frame(maxWidth: .infinity) }
                    .buttonStyle(MaterialAction(filled: true))
                    .disabled(subject == 0 || (text.clean.isEmpty && (original?.materials ?? []).isEmpty))
            }
        }
        .padding(16).frame(maxWidth: 480).background(theme.raised, in: RoundedRectangle(cornerRadius: 28))
'''
new_body_start = r'''    var body: some View {
        VStack(spacing: 15) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(original == nil ? "НОВОЕ ЗАДАНИЕ" : "РЕДАКТИРОВАНИЕ")
                        .font(.caption2.weight(.bold)).tracking(1.2)
                        .foregroundStyle(DiaryPalette.secondary)
                    Text(store.diary.subject(subject)?.name ?? "Домашнее задание")
                        .font(.title2.bold()).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 40, height: 40)
                        .background(theme.raised, in: Circle())
                        .overlay { Circle().strokeBorder(DiaryPalette.outline) }
                }
                .accessibilityLabel("Закрыть")
            }
            ScrollView { fields }
                .scrollDismissesKeyboard(.interactively)
                .frame(maxHeight: 590)
            HStack(spacing: 9) {
                if original != nil {
                    Button("Удалить") { confirmingDelete = true }.buttonStyle(MaterialAction())
                }
                Button(action: save) { Text("Сохранить").frame(maxWidth: .infinity) }
                    .buttonStyle(MaterialAction(filled: true))
                    .disabled(subject == 0 || (text.clean.isEmpty && (original?.materials ?? []).isEmpty))
            }
        }
        .padding(18)
        .frame(maxWidth: 480, maxHeight: 740)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.28), radius: 24, y: 12)
'''
if old_body_start not in editors:
    raise SystemExit("Expected HomeworkEditor body block not found")
editors = editors.replace(old_body_start, new_body_start, 1)

start = editors.index("    private var fields: some View {", editors.index("struct HomeworkEditor"))
end = editors.index("    private var dateStrip: some View {", start)
new_fields = r'''    private var fields: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 10) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(done ? DiaryPalette.signal : DiaryPalette.secondary)
                Text(done ? "Задание выполнено" : "Задание в работе")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Toggle("", isOn: $done).labelsHidden().tint(theme.accent)
            }
            .padding(13)
            .background(theme.accentContainer.opacity(0.72), in: RoundedRectangle(cornerRadius: 17, style: .continuous))

            VStack(alignment: .leading, spacing: 10) {
                caption("Предмет")
                if store.diary.subjects.isEmpty {
                    Button("Добавить предмет") { showSubjects = true }.buttonStyle(MaterialAction())
                } else {
                    ScrollViewReader { reader in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(store.diary.subjects) { item in
                                    Button(item.name) { subject = item.id }
                                        .buttonStyle(MaterialAction(filled: subject == item.id)).id(item.id)
                                }
                            }
                        }
                        .onAppear { reader.scrollTo(subject, anchor: .center) }
                    }
                }
            }
            .diaryCard(radius: 20)

            VStack(alignment: .leading, spacing: 9) {
                caption("Что задали")
                TextField("Опиши домашнее задание…", text: $text, axis: .vertical)
                    .font(.body)
                    .lineLimit(4...8)
                    .padding(13)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(DiaryPalette.outline) }
            }
            .diaryCard(radius: 20)

            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        caption("Срок выполнения")
                        Text(diaryDue(SchoolCalendar.day(date) - SchoolCalendar.day()))
                            .font(.headline)
                    }
                    Spacer()
                    Button { showCalendar = true } label: {
                        Label("Календарь", systemImage: "calendar")
                    }
                    .buttonStyle(MaterialAction())
                }
                Button("К следующему уроку") {
                    date = SchoolCalendar.date(store.diary.homeworkDue(for: subject))
                }
                .buttonStyle(MaterialAction(filled: true))
                .disabled(subject == 0)
                dateStrip
            }
            .diaryCard(radius: 20)

            VStack(alignment: .leading, spacing: 10) {
                caption("Важность")
                DiarySegments(selection: $priority,
                              values: [(0, "Не горит"), (1, "Обычно"), (2, "Срочно")],
                              label: "Важность")
            }
            .diaryCard(radius: 20)

            if let materials = original?.materials, !materials.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    caption("Материалы")
                    ForEach(Array(materials.enumerated()), id: \.offset) { _, material in
                        Link(destination: material.url) {
                            Label(material.title, systemImage: "paperclip")
                                .font(.subheadline.weight(.medium))
                        }
                    }
                }
                .diaryCard(radius: 20)
            }

            if original != nil {
                Button {
                    let subjectName = store.diary.subject(subject)?.name ?? "предмет"
                    let taskText = text.clean.isEmpty ? "описание пока не заполнено" : text.clean
                    let prompt = "Помоги разобраться с домашним заданием по предмету \(subjectName). Срок: \(SchoolCalendar.title(SchoolCalendar.day(date))). Задание: \(taskText)"
                    askAssistant(prompt)
                } label: {
                    Label("Обсудить с ассистентом", systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(MaterialAction())
            }
        }
    }

'''
editors = editors[:start] + new_fields + editors[end:]
editors_file.write_text(editors, encoding="utf-8")

print("Native iOS redesign applied: school profile, grade summary, dashboard, status, assistant and homework editor.")



# 10. Redesign the main homework list as native iOS task cards.
home_file = ROOT / "DiaryHome.swift"
home_source = home_file.read_text(encoding="utf-8")
home_start = home_source.index("    private var homework: some View {")
home_end = home_source.index("    private func homeworkDate(", home_start)
new_homework = r'''    private var homework: some View {
        let records = store.diary.homework.filter { homeworkFilter.includes($0) }
        let today = SchoolCalendar.day()
        let activeCount = store.diary.homework.filter { !$0.done }.count
        let overdueCount = store.diary.homework.filter { !$0.done && $0.due < today }.count
        let grouped = Dictionary(grouping: records) { task in
            !task.done && task.due < today ? Int.min : task.due
        }
        let days = grouped.keys.sorted { homeworkFilter == .done ? $0 > $1 : $0 < $1 }
        return LazyVStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ТЕКУЩИЕ ЗАДАНИЯ").font(.caption2.weight(.bold)).tracking(1.2)
                        .foregroundStyle(DiaryPalette.secondary)
                    Text("\(activeCount) активных").font(.title3.bold())
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("ПРОСРОЧЕНО").font(.caption2.weight(.bold)).tracking(1.0)
                        .foregroundStyle(DiaryPalette.secondary)
                    Text(String(overdueCount))
                        .font(.system(size: 23, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(overdueCount > 0 ? DiaryPalette.warning : DiaryPalette.signal)
                }
            }
            .diaryCard(radius: 22, fill: theme.accentContainer)

            DiarySegments(selection: $homeworkFilter,
                          values: HomeworkFilter.allCases.map { ($0, $0.rawValue) },
                          label: "Фильтр домашних заданий")

            if records.isEmpty {
                EmptyRow(text: "Заданий нет", icon: "checkmark.circle")
            }
            ForEach(days, id: \.self) { day in
                let tasks = (grouped[day] ?? []).sorted { (-$0.priority, $0.id) < (-$1.priority, $1.id) }
                PanelCaption(title: homeworkDate(day, today: today), detail: String(tasks.count))
                    .padding(.top, 8).padding(.bottom, 1)
                ForEach(tasks) { homeworkRow($0) }
            }
        }
    }

'''
home_source = home_source[:home_start] + new_homework + home_source[home_end:]
const_row = '    private func homeworkRow(_ item: Homework) -> some View {'
const_end = '    private var lessons: some View {'
const_start_idx = home_source.index(const_row)
const_end_idx = home_source.index(const_end, const_start_idx)
const_newrow = r'''    private func homeworkRow(_ item: Homework) -> some View {
        HStack(spacing: 12) {
            Button {
                DiaryMotion.change(reduceMotion) { store.setDone(item) }
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(item.done ? theme.accent : DiaryPalette.outline, lineWidth: 1.2)
                    if item.done {
                        RoundedRectangle(cornerRadius: 13, style: .continuous).fill(theme.accent)
                        Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.black)
                    } else {
                        Circle().fill(theme.accent.opacity(0.7)).frame(width: 7, height: 7)
                    }
                }
                .frame(width: 42, height: 42)
                .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .buttonStyle(DiaryPress(radius: 13))
            .accessibilityLabel(item.done ? "Вернуть в активные" : "Отметить сделанным")

            Button { editHomework(item, nil) } label: {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .center, spacing: 7) {
                        Text(store.diary.subject(item.subjectId)?.name ?? "Без предмета")
                            .font(.subheadline.weight(.bold))
                            .lineLimit(1)
                        Spacer(minLength: 3)
                        if item.priority == 2 {
                            Label("Срочно", systemImage: "exclamationmark")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(DiaryPalette.warning)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(DiaryPalette.warning.opacity(0.12), in: Capsule())
                        } else if item.priority == 1 {
                            Text("Обычно")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(DiaryPalette.secondary)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(theme.raised, in: Capsule())
                        }
                    }
                    Text(item.text.or("Материалы"))
                        .font(.subheadline)
                        .foregroundStyle(DiaryPalette.secondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 6) {
                        Image(systemName: "calendar")
                        Text(diaryDue(item.due - SchoolCalendar.day()).capitalized)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(item.done ? DiaryPalette.secondary : theme.accent)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(13)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
        .overlay { GlassRim(radius: 21) }
        .opacity(item.done ? 0.66 : 1)
        .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.97)))
    }

'''
home_source = home_source[:const_start_idx] + const_newrow + home_source[const_end_idx:]
home_file.write_text(home_source, encoding="utf-8")

print("iOS homework list redesigned.")



# 11. Add a backwards-compatible audit trail for user-entered iOS grades.
patch_swift("DiaryStore.swift",
"""struct PendingHomework: Codable {
    var id: String
    var subject: String
    var text: String
    var due: Int
    var done: Bool
    var materials: [Material]
}

struct DiaryState: Codable {
""",
"""struct PendingHomework: Codable {
    var id: String
    var subject: String
    var text: String
    var due: Int
    var done: Bool
    var materials: [Material]
}

enum MarkChangeType: String, Codable {
    case created
    case updated
    case deleted
    case restored
}

struct MarkChange: Codable, Identifiable {
    var id = UUID().uuidString
    var markID: String
    var type: MarkChangeType
    var changedAt = Int(Date.now.timeIntervalSince1970 * 1000)
    var before: Mark?
    var after: Mark?
}

enum MarkHistory {
    static func diff(before: [Mark], after: [Mark], changedAt: Int = Int(Date.now.timeIntervalSince1970 * 1000)) -> [MarkChange] {
        var oldByID: [String: Mark] = [:]
        var newByID: [String: Mark] = [:]
        before.forEach { oldByID[$0.id] = $0 }
        after.forEach { newByID[$0.id] = $0 }
        var changes: [MarkChange] = []
        for mark in before where newByID[mark.id] == nil {
            changes.append(MarkChange(markID: mark.id, type: .deleted, changedAt: changedAt, before: mark))
        }
        for mark in after {
            guard let previous = oldByID[mark.id] else {
                changes.append(MarkChange(markID: mark.id, type: .created, changedAt: changedAt, after: mark))
                continue
            }
            if previous != mark {
                changes.append(MarkChange(markID: mark.id, type: .updated, changedAt: changedAt, before: previous, after: mark))
            }
        }
        return changes
    }
}

struct DiaryState: Codable {
""",
"iOS mark history models")

patch_swift("DiaryStore.swift",
"""    var pendingHomework: [PendingHomework] = []
    var schoolSchedule = false
}""",
"""    var pendingHomework: [PendingHomework] = []
    var schoolSchedule = false
    // Optional so existing diary-state.json files decode without migration.
    var markHistory: [MarkChange]? = nil
}""",
"backwards compatible history state")

patch_swift("DiaryStore.swift",
"""    var diary: Diary { state.diary }
    var marks: [Mark] {
""",
"""    var diary: Diary { state.diary }
    var markHistory: [MarkChange] { state.markHistory ?? [] }
    var marks: [Mark] {
""",
"history accessor")

patch_swift("DiaryStore.swift",
"""    func edit(_ update: (inout Diary) -> Void) {
        var updated = state
        update(&updated.diary)
        do { try persist(updated) }
        catch { self.error = "Не удалось сохранить дневник. " + error.localizedDescription }
    }

    func replaceDiary(_ diary: Diary) { edit { $0 = diary } }
""",
"""    func edit(_ update: (inout Diary) -> Void) {
        var updated = state
        let previousMarks = state.diary.manualMarks ?? []
        update(&updated.diary)
        let currentMarks = updated.diary.manualMarks ?? []
        let detected = MarkHistory.diff(before: previousMarks, after: currentMarks)
        if !detected.isEmpty {
            let existing = updated.markHistory ?? []
            let changes = detected.map { change -> MarkChange in
                if change.type == .created,
                   existing.last(where: { $0.markID == change.markID })?.type == .deleted {
                    var restored = change
                    restored.type = .restored
                    return restored
                }
                return change
            }
            updated.markHistory = Array((existing + changes).suffix(500))
        }
        do { try persist(updated) }
        catch { self.error = "Не удалось сохранить дневник. " + error.localizedDescription }
    }

    func restoreMarkChange(_ changeID: String) -> Bool {
        guard let entry = markHistory.first(where: { $0.id == changeID && $0.type == .deleted }),
              let snapshot = entry.before else { return false }
        let current = diary.manualMarks ?? []
        guard !current.contains(where: { $0.id == snapshot.id }) else { return false }
        edit { value in
            var marks = value.manualMarks ?? []
            marks.append(snapshot)
            value.manualMarks = marks
        }
        return (diary.manualMarks ?? []).contains(where: { $0.id == snapshot.id })
    }

    func replaceDiary(_ diary: Diary) { edit { $0 = diary } }
""",
"record history and restore")

patch_swift("Marks.swift",
"""        List {
            ForEach((store.diary.manualMarks ?? []).sorted { $0.date > $1.date }) { mark in
""",
"""        List {
            Section {
                NavigationLink("История изменений") {
                    MarkHistoryScreen()
                }
            }
            ForEach((store.diary.manualMarks ?? []).sorted { $0.date > $1.date }) { mark in
""",
"history navigation")

with (ROOT / "Marks.swift").open("a", encoding="utf-8") as file:
    file.write(r"""

private struct MarkHistoryScreen: View {
    @EnvironmentObject private var store: DiaryStore

    var body: some View {
        List {
            if store.markHistory.isEmpty {
                Text("История изменений пока пуста.")
                    .foregroundStyle(DiaryPalette.secondary)
            }
            ForEach(store.markHistory.sorted { $0.changedAt > $1.changedAt }) { entry in
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(title(entry.type)).font(.headline)
                        Spacer()
                        Text(Date(timeIntervalSince1970: Double(entry.changedAt) / 1000)
                            .formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(DiaryPalette.secondary)
                    }
                    if let mark = entry.after ?? entry.before {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(mark.subject).font(.subheadline.weight(.semibold))
                                Text(SchoolCalendar.title(mark.date) + (mark.form.isEmpty ? "" : " · " + mark.form))
                                    .font(.caption)
                                    .foregroundStyle(DiaryPalette.secondary)
                            }
                            Spacer()
                            MarkBadge(mark: mark)
                        }
                    }
                    if entry.type == .updated, let before = entry.before, let after = entry.after {
                        Text("\(before.value) → \(after.value)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(DiaryPalette.secondary)
                    }
                    if entry.type == .deleted,
                       let snapshot = entry.before,
                       !(store.diary.manualMarks ?? []).contains(where: { $0.id == snapshot.id }) {
                        Button("Восстановить оценку") {
                            _ = store.restoreMarkChange(entry.id)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .diaryForm()
        .navigationTitle("История оценок")
    }

    private func title(_ type: MarkChangeType) -> String {
        switch type {
        case .created: return "Оценка добавлена"
        case .updated: return "Оценка изменена"
        case .deleted: return "Оценка удалена"
        case .restored: return "Оценка восстановлена"
        }
    }
}
""")

print("iOS manual grade history and restore support added.")



# 12. Embed the existing WidgetKit extension in the main iOS application.
project_file = Path("Dnevnik.xcodeproj") / "project.pbxproj"
project_text = project_file.read_text(encoding="utf-8")
old_app_target = """\t\t111100000000000000000002 = {
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = 11110000000000000000000B;
\t\t\tbuildPhases = (
\t\t\t\t111100000000000000000007,
\t\t\t\t111100000000000000000009,
\t\t\t\t111100000000000000000008,
\t\t\t);
\t\t\tbuildRules = ();
\t\t\tdependencies = ();
"""
new_app_target = """\t\t111100000000000000000002 = {
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = 11110000000000000000000B;
\t\t\tbuildPhases = (
\t\t\t\t111100000000000000000007,
\t\t\t\t111100000000000000000009,
\t\t\t\t111100000000000000000008,
\t\t\t\t111100000000000000000065,
\t\t\t);
\t\t\tbuildRules = ();
\t\t\tdependencies = (
\t\t\t\t11110000000000000000004C,
\t\t\t);
"""
if old_app_target not in project_text:
    raise SystemExit("Main Dnevnik target structure not found; cannot safely attach widget extension")
project_text = project_text.replace(old_app_target, new_app_target, 1)

for config_id in ("11110000000000000000000E", "11110000000000000000000F"):
    start = project_text.find(config_id + " = {")
    if start < 0:
        raise SystemExit(f"Main app build configuration {config_id} not found")
    end = project_text.find("\n\t\t};", start)
    if end < 0:
        raise SystemExit(f"Main app build configuration {config_id} is malformed")
    block = project_text[start:end]
    required_settings = (
        "CODE_SIGN_ENTITLEMENTS = Dnevnik/Dnevnik.entitlements;",
        "DNEVNIK_WIDGET_GROUP = group.org.dnevnik.ios.widgets;",
        'SWIFT_ACTIVE_COMPILATION_CONDITIONS = "$(inherited) DNEVNIK_WIDGETS";'
    )
    if all(setting in block for setting in required_settings):
        continue
    anchor = "CODE_SIGN_STYLE = Automatic;"
    if anchor not in block:
        raise SystemExit(f"Signing settings anchor missing in {config_id}")
    block = block.replace(
        anchor,
        anchor + """
\t\t\t\tCODE_SIGN_ENTITLEMENTS = Dnevnik/Dnevnik.entitlements;
\t\t\t\tDNEVNIK_WIDGET_GROUP = group.org.dnevnik.ios.widgets;
\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = "$(inherited) DNEVNIK_WIDGETS";""",
        1
    )
    project_text = project_text[:start] + block + project_text[end:]

objects_end = "\\n\\t};\\n\\trootObject ="
if "111100000000000000000065 = {" not in project_text:
    if objects_end not in project_text:
        raise SystemExit("Xcode project objects terminator not found")
    new_widget_embed_objects = (
        "\\n\\t\\t111100000000000000000064 = {\\n"
        "\\t\\t\\tisa = PBXBuildFile;\\n"
        "\\t\\t\\tfileRef = 11110000000000000000003E;\\n"
        "\\t\\t\\tsettings = { ATTRIBUTES = (RemoveHeadersOnCopy, ); };\\n"
        "\\t\\t};\\n"
        "\\t\\t111100000000000000000065 = {\\n"
        "\\t\\t\\tisa = PBXCopyFilesBuildPhase;\\n"
        "\\t\\t\\tbuildActionMask = 2147483647;\\n"
        "\\t\\t\\tdstPath = \"\";\\n"
        "\\t\\t\\tdstSubfolderSpec = 13;\\n"
        "\\t\\t\\tfiles = (\\n"
        "\\t\\t\\t\\t111100000000000000000064,\\n"
        "\\t\\t\\t);\\n"
        "\\t\\t\\tname = \"Embed App Extensions\";\\n"
        "\\t\\t\\trunOnlyForDeploymentPostprocessing = 0;\\n"
        "\\t\\t};\\n"
    )
    project_text = project_text.replace(objects_end, new_widget_embed_objects + objects_end, 1)
project_file.write_text(project_text, encoding="utf-8")

# Share the App Group with the host app as well as the widget extension.
entitlements = ROOT / "Dnevnik.entitlements"
entitlements.write_text("""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>com.apple.security.application-groups</key>
    <array><string>group.org.dnevnik.ios.widgets</string></array>
</dict></plist>
""", encoding="utf-8")

import plistlib
app_info = ROOT / "Info.plist"
with app_info.open("rb") as stream:
    app_info_data = plistlib.load(stream)
app_info_data["DnevnikWidgetGroup"] = "group.org.dnevnik.ios.widgets"
with app_info.open("wb") as stream:
    plistlib.dump(app_info_data, stream, fmt=plistlib.FMT_BINARY, sort_keys=True)

# WidgetSnapshot.read() executes inside the extension bundle, not the host app.
extension_info = Path("NextLesson/Info.plist")
with extension_info.open("rb") as stream:
    extension_info_data = plistlib.load(stream)
extension_info_data["DnevnikWidgetGroup"] = "group.org.dnevnik.ios.widgets"
with extension_info.open("wb") as stream:
    plistlib.dump(extension_info_data, stream, fmt=plistlib.FMT_BINARY, sort_keys=True)

# Refuse to publish an IPA unless the existing widget extension is actually embedded.
build_script = Path("scripts/build-ipa.sh")
build_text = build_script.read_text(encoding="utf-8")
old_checks = """test -x "$app/Dnevnik"
xcrun lipo -verify_arch arm64 "$app/Dnevnik"
"""
new_checks = """test -x "$app/Dnevnik"
extension="$app/PlugIns/NextLesson.appex"
test -d "$extension"
test -f "$extension/Info.plist"
extension_executable="$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$extension/Info.plist")"
test -x "$extension/$extension_executable"
xcrun lipo -verify_arch arm64 "$app/Dnevnik"
"""
if old_checks not in build_text:
    raise SystemExit("IPA script app binary checks not found")
build_text = build_text.replace(old_checks, new_checks, 1)
old_archive_check = """grep -Fxq 'Payload/Dnevnik.app/Info.plist' "$work/entries"
grep -Fxq 'Payload/Dnevnik.app/Dnevnik' "$work/entries"
unzip -tq "$work/Dnevnik-unsigned.ipa"
"""
new_archive_check = """grep -Fxq 'Payload/Dnevnik.app/Info.plist' "$work/entries"
grep -Fxq 'Payload/Dnevnik.app/Dnevnik' "$work/entries"
grep -Fxq 'Payload/Dnevnik.app/PlugIns/NextLesson.appex/Info.plist' "$work/entries"
unzip -tq "$work/Dnevnik-unsigned.ipa"
"""
if old_archive_check not in build_text:
    raise SystemExit("IPA archive validation block not found")
build_script.write_text(build_text.replace(old_archive_check, new_archive_check, 1), encoding="utf-8")

print("iOS WidgetKit extension embedded and IPA validation now requires NextLesson.appex.")

print("Dnevnik UI redesign, storyboard fix, and IPA packaging fix applied.")
