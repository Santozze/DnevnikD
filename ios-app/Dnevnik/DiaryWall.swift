import SwiftUI

struct LessonMoment {
    let today: Int
    let minute: Int
    let current: TimedLesson?
    let next: TimedLesson?
    let hasLessons: Bool
    let first: Bool

    init(date: Date, lessons: [TimedLesson]) {
        today = SchoolCalendar.day(date)
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        self.minute = minute
        let live = lessons.filter { !$0.event && !$0.cancelled }
        current = live.first { $0.start <= minute && minute < $0.end }
        let upcoming = live.first { $0.start > minute }
        next = upcoming
        first = upcoming != nil && upcoming?.id == live.first?.id
        hasLessons = !live.isEmpty
    }

    var status: String {
        if current != nil { return "Идёт урок" }
        if next != nil { return first ? "До первого урока" : "Перемена" }
        return hasLessons ? "Уроки окончены" : "Сегодня уроков нет"
    }

    var detail: String {
        if let current { return "\(current.subject) · до \(SchoolCalendar.time(current.end))" }
        if let next { return "\(next.subject) · через \(next.start - minute) мин" }
        return status.lowercased()
    }
}

func diaryPlural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    if (11...14).contains(n % 100) { return many }
    switch n % 10 { case 1: return one; case 2...4: return few; default: return many }
}

func diaryDue(_ delta: Int) -> String {
    switch delta {
    case ..<0: return "просрочено"
    case 0: return "сегодня"
    case 1: return "завтра"
    case 2: return "послезавтра"
    default: return "через \(delta) " + diaryPlural(delta, "день", "дня", "дней")
    }
}

struct DiaryWall: View {
    @EnvironmentObject private var theme: DiaryAppearance
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.diaryQuietMotion) private var reduceMotion
    let moment: LessonMoment
    let open: (DiarySheet) -> Void
    let openHomework: (Homework?, CGPoint?) -> Void
    let select: (DiaryTab) -> Void
    let showDay: (Int) -> Void

    private var active: [Homework] {
        store.diary.homework.filter { !$0.done }.sorted { ($0.due, -$0.priority, $0.id) < ($1.due, -$1.priority, $1.id) }
    }

    @AppStorage("today.showDrops") private var showDrops = false
    @Environment(\.dynamicTypeSize) private var size
    private var peach: Color { Color(red: 1, green: 0.73, blue: 0.52) }
    private var ink: Color { Color(red: 0.105, green: 0.09, blue: 0.16) }

    var body: some View {
        let tasks = active
        let marks = Array(store.marks.sorted { $0.date > $1.date }.prefix(3))
        VStack(alignment: .leading, spacing: 12) {
            weekStrip
            spotlight
            assignments(tasks)
            marksBlock(marks)
            shortcuts
            ForEach(store.diary.notes.sorted { $0.created > $1.created }) { note in
                Button { open(.note(note)) } label: {
                    Label(note.text, systemImage: "note.text").lineLimit(3)
                        .multilineTextAlignment(.leading).diaryCard(radius: 18)
                }.buttonStyle(DiaryPress())
            }
            if let error = store.schoolError {
                Text(error).font(.caption).foregroundStyle(DiaryPalette.error)
            }
            if let updated = store.state.school.updated {
                Text("Обновлено \(updated.formatted(date: .numeric, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
    }

    private var weekStrip: some View {
        let monday = SchoolCalendar.monday(moment.today)
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { offset in
                let day = monday + offset
                let selected = day == moment.today
                Button { showDay(day) } label: {
                    VStack(spacing: 3) {
                        Text(SchoolCalendar.title(day, pattern: "EE").uppercased())
                            .font(.system(size: 10, weight: .semibold)).opacity(0.75)
                        Text(SchoolCalendar.title(day, pattern: "d"))
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                        Circle().fill(selected ? ink : peach)
                            .frame(width: 4, height: 4)
                            .opacity(store.diary.homework.contains { !$0.done && $0.due == day } ? 1 : 0)
                    }
                    .foregroundStyle(selected ? ink : .white)
                    .frame(maxWidth: .infinity, minHeight: 55)
                    .background { if selected { Capsule().fill(peach).frame(maxWidth: 42) } }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(SchoolCalendar.title(day, pattern: "EEEE, d MMMM"))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var spotlight: some View {
        let today = moment.today
        let day = moment.current != nil || moment.next != nil ? today :
            ((1...14).map { today + $0 }.first { day in
                store.schedule(day).contains { !$0.cancelled && !$0.event }
            } ?? today)
        let lesson = moment.current ?? moment.next ?? store.schedule(day).first {
            day != today && !$0.cancelled && !$0.event
        }
        let status = day == today ? moment.status : SchoolCalendar.title(day, pattern: "EEEE, d MMMM").capitalizedFirst
        let glass = theme.settings.surface == .glass
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return Button { showDay(day) } label: {
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 7) {
                    Label(status, systemImage: "clock").font(.caption.weight(.semibold))
                    Text(lesson?.subject ?? "Расписание").font(.title2.bold()).lineLimit(2)
                    if let lesson {
                        Text(SchoolCalendar.time(lesson.start) + " – " + SchoolCalendar.time(lesson.end)
                             + (lesson.room.isEmpty ? "" : "  ·  каб. " + lesson.room))
                            .font(.subheadline.monospacedDigit())
                        if let current = moment.current {
                            ProgressView(value: Double(moment.minute - current.start), total: Double(max(1, current.end - current.start)))
                                .tint(glass ? peach : ink)
                            Text("До конца \(current.end - moment.minute) мин").font(.caption)
                        }
                    } else {
                        Label("Открыть уроки", systemImage: "arrow.up.right").font(.subheadline)
                    }
                }
                .foregroundStyle(glass ? Color.white : ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !size.isAccessibilitySize {
                    PaperStack(unfolded: true).frame(width: 86, height: 86).accessibilityHidden(true)
                }
            }
            .padding(.leading, 17).padding(.trailing, 12).padding(.vertical, 14)
            .background {
                if glass {
                    DiaryPanel(shape: shape)
                    shape.fill(LinearGradient(colors: [theme.accent.opacity(0.07), peach.opacity(0.2)], startPoint: .leading, endPoint: .trailing))
                } else {
                    shape.fill(LinearGradient(colors: [Color(red: 1, green: 0.84, blue: 0.67), peach], startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
        }.buttonStyle(DiaryPress(radius: 26))
    }

    private func assignments(_ tasks: [Homework]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { select(.tasks) } label: {
                    HStack(spacing: 6) {
                        Text("Задания").font(.headline)
                        Text(String(tasks.count)).font(.subheadline.bold()).foregroundStyle(theme.accent)
                        Image(systemName: "chevron.right").font(.caption)
                    }.frame(minHeight: 44)
                }
                Spacer(minLength: 0)
                if !tasks.isEmpty {
                    Button { DiaryMotion.change(reduceMotion) { showDrops.toggle() } } label: {
                        Image(systemName: showDrops ? "list.bullet" : "circle.grid.2x2")
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel(showDrops ? "Показать список" : "Показать фигуры")
                }
                Button { openHomework(nil, nil) } label: {
                    Image(systemName: "plus").font(.headline).frame(width: 44, height: 44)
                        .background(theme.accentContainer, in: Circle().inset(by: 6))
                }.accessibilityLabel("Новое задание")
            }
            if tasks.isEmpty {
                Button { openHomework(nil, nil) } label: {
                    Label("Добавить задание", systemImage: "square.and.pencil")
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .padding(.horizontal, 14).background { DiaryPanel(shape: RoundedRectangle(cornerRadius: 18)) }
                }
            } else if showDrops {
                HomeworkDrops(items: tasks, subjects: store.diary.subjects, today: moment.today,
                              open: { openHomework($0, $1) }, showAll: { select(.tasks) })
            } else {
                VStack(spacing: 0) {
                    ForEach(tasks.prefix(3)) { task in
                        if task.id != tasks.first?.id { Divider().padding(.leading, 46) }
                        assignmentRow(task)
                    }
                    if tasks.count > 3 {
                        Button("Ещё \(tasks.count - 3) · Все задания") { select(.tasks) }
                            .frame(minHeight: 44).foregroundStyle(theme.accent)
                    }
                }.padding(.horizontal, 6).background { DiaryPanel(shape: RoundedRectangle(cornerRadius: 21)) }
            }
        }
    }

    private func assignmentRow(_ task: Homework) -> some View {
        let subject = store.diary.subject(task.subjectId)?.name ?? "Задание"
        let delta = task.due - moment.today
        return HStack(spacing: 2) {
            Button { store.setDone(task) } label: {
                Image(systemName: "circle").font(.title3).foregroundStyle(theme.accent)
                    .frame(width: 44, height: 46).contentShape(Rectangle())
            }.accessibilityLabel("Выполнено, " + subject)
            Button { openHomework(task, nil) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(subject).font(.subheadline.bold()).lineLimit(1)
                        Spacer(minLength: 2)
                        Text(delta < 0 || delta > 1 ? SchoolCalendar.title(task.due, pattern: "d MMM") : diaryDue(delta))
                            .font(.caption.weight(.medium)).foregroundStyle(delta < 0 ? DiaryPalette.error : peach)
                    }
                    Text(task.text).font(.subheadline).foregroundStyle(DiaryPalette.secondary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                }.padding(.trailing, 9).padding(.vertical, 10).frame(minHeight: 48).contentShape(Rectangle())
            }
        }
    }

    private func marksBlock(_ marks: [Mark]) -> some View {
        Button { select(.marks) } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Оценки").font(.headline)
                    Text(marks.first?.subject ?? "Добавить оценку").font(.caption)
                        .foregroundStyle(DiaryPalette.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                ForEach(marks, id: \.id) { mark in
                    Text(mark.value).font(.headline).lineLimit(1).minimumScaleFactor(0.65)
                        .frame(width: 32, height: 34)
                        .foregroundStyle(ink).background((mark.number ?? 0) >= 4 ? Color(red: 0.66, green: 0.91, blue: 0.78) : peach,
                                                       in: RoundedRectangle(cornerRadius: 11))
                        .accessibilityLabel(mark.subject + " " + mark.value)
                }
                Image(systemName: "chevron.right").font(.caption)
            }.padding(14).background { DiaryPanel(shape: RoundedRectangle(cornerRadius: 20)) }
        }.buttonStyle(DiaryPress())
    }

    private var shortcuts: some View {
        HStack {
            Button { open(.assistant) } label: { Label("Ассистент", systemImage: "sparkles") }
            Spacer()
            Button {
                if store.session == nil { open(.school) }
                else { Task { _ = await store.sync(force: true) } }
            } label: {
                Label(store.session == nil ? "Моя школа" : "Обновить", systemImage: store.session == nil ? "graduationcap" : "arrow.clockwise")
            }.disabled(store.syncing)
        }.font(.subheadline.weight(.semibold)).foregroundStyle(theme.accent).frame(minHeight: 44)
    }
}
