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

    private var wallTasks: [Homework] {
        store.diary.homework.sorted {
            if $0.done != $1.done { return !$0.done }
            return ($0.due, -$0.priority, $0.id) < ($1.due, -$1.priority, $1.id)
        }
    }

    var body: some View {
        let tasks = active
        let monday = SchoolCalendar.monday(moment.today)
        let week = (monday...monday+6).map { store.schedule($0).filter { !$0.event && !$0.cancelled } }
        let nextDay = (1...14).map { moment.today + $0 }.first { day in store.schedule(day).contains { !$0.event && !$0.cancelled } }
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(SchoolCalendar.title(moment.today, pattern: "EEEE, d MMMM").capitalizedFirst)
                        .font(.subheadline).foregroundStyle(DiaryPalette.secondary)
                    Text("Сегодня").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                }
                Spacer()
                Button { open(.appearance) } label: {
                    Image(systemName: "paintpalette.fill").foregroundStyle(theme.accent)
                        .frame(width: 48, height: 48).background { DiaryPanel(shape: Circle()) }
                }.accessibilityLabel("Оформление")
            }
            lessonHero
            HStack(alignment: .top, spacing: 10) {
                Button { showDay(moment.today) } label: {
                    WeekOverview(week: week, moment: moment)
                }.buttonStyle(DiaryPress())
                Button { select(.tasks) } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("АКТИВНО").font(.caption2).tracking(1.4)
                        Text(String(tasks.count))
                            .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(theme.accent)
                            .frame(height: 40)
                        tally("к след. дню", tasks.filter { $0.due == (nextDay ?? moment.today+1) }.count)
                        tally("просрочено", tasks.filter { $0.due < moment.today }.count)
                    }
                    .frame(minHeight: 116, alignment: .topLeading).diaryCard()
                }.buttonStyle(DiaryPress())
                .frame(maxWidth: 150)
            }
            VStack(spacing: 6) {
                Button { select(.tasks) } label: {
                    PanelCaption(title: "Домашние задания", detail: "\(wallTasks.count) " + diaryPlural(wallTasks.count, "задание", "задания", "заданий"))
                }.buttonStyle(.plain)
                if wallTasks.isEmpty {
                    Button { openHomework(nil, nil) } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "plus").font(.title2.weight(.medium)).frame(width: 56, height: 56)
                                .foregroundStyle(.black).background(theme.accent, in: Circle())
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Добавить задание").font(.headline)
                                Text("Активных заданий нет").font(.caption).foregroundStyle(DiaryPalette.secondary)
                            }
                            Spacer()
                        }
                        .padding(16).frame(minHeight: 96)
                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(DiaryPalette.outline, lineWidth: 1) }
                    }.buttonStyle(DiaryPress(radius: 24))
                } else {
                    HomeworkDrops(items: wallTasks, subjects: store.diary.subjects, today: moment.today,
                                  open: { openHomework($0, $1) }, showAll: { select(.tasks) })
                }
            }
            Button { open(.assistant) } label: {
                HStack {
                    Label("Ассистент", systemImage: "sparkles")
                    Spacer()
                    Image(systemName: "arrow.up.right")
                }.font(.headline).foregroundStyle(theme.accent).diaryCard()
            }.buttonStyle(DiaryPress())
            if let nextDay {
                Button { showDay(nextDay) } label: {
                    let schedule = store.schedule(nextDay).filter { !$0.cancelled && !$0.event }
                    VStack(alignment: .leading, spacing: 10) {
                        PanelCaption(title: SchoolCalendar.title(nextDay, pattern: "EE, d MMMM"))
                        Text(schedule.map(\.subject).joined(separator: ", ")).font(.subheadline).lineLimit(2)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(Array(schedule.enumerated()), id: \.element.id) { i, lesson in
                                    Text("\(i+1) \(lesson.subject.prefix(4))").font(.caption)
                                        .padding(6).overlay { Capsule().strokeBorder(DiaryPalette.outline) }
                                }
                            }
                        }
                    }.diaryCard()
                }.buttonStyle(DiaryPress())
            }
            ForEach(store.diary.notes.sorted { $0.created > $1.created }) { note in
                Button { open(.note(note)) } label: {
                    VStack(alignment: .leading, spacing: 7) {
                        PanelCaption(title: "Заметка")
                        Text(note.text).font(.body)
                    }.diaryCard()
                }.buttonStyle(DiaryPress())
            }
            freshMarks
        }
    }

    private var lessonHero: some View {
        let lesson = moment.current ?? moment.next
        return Button { showDay(moment.today) } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(moment.status, systemImage: "clock")
                    Spacer()
                    Image(systemName: "arrow.up.right")
                }.font(.subheadline.weight(.semibold)).foregroundStyle(theme.accent)
                Text(lesson?.subject ?? "Свободное время").font(.title.bold())
                    .multilineTextAlignment(.leading)
                if let lesson {
                    Text(SchoolCalendar.time(lesson.start) + " – " + SchoolCalendar.time(lesson.end))
                        .font(.headline.monospacedDigit())
                }
                if let next = moment.next, moment.current != nil {
                    Text("Далее  ·  " + next.subject).font(.subheadline)
                } else if let next = moment.next {
                    Text("До начала  ·  \(next.start - moment.minute) мин").font(.subheadline)
                } else if lesson == nil {
                    Text("Открыть расписание").font(.subheadline)
                }
            }
            .padding(6).diaryCard(radius: 32)
            .overlay {
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(LinearGradient(colors: [theme.accent.opacity(0.12), .clear], startPoint: .trailing, endPoint: .leading))
                    .allowsHitTesting(false)
            }
        }.buttonStyle(DiaryPress(radius: 32))
    }

    private func tally(_ title: String, _ count: Int) -> some View {
        HStack { Text(title); Spacer(minLength: 2); Text(String(count)) }.font(.caption)
    }

    private var freshMarks: some View {
        let groups = Dictionary(grouping: store.marks, by: \.date)
        let days = Array(groups.keys.sorted(by: >).prefix(2))
        return VStack(alignment: .leading, spacing: 10) {
            Button { select(.marks) } label: {
                PanelCaption(title: "Оценки · свежие", detail: "\(store.marks.count) " + diaryPlural(store.marks.count, "оценка", "оценки", "оценок"))
            }.buttonStyle(.plain)
            ForEach(days, id: \.self) { day in
                let first = day == days.first
                Button { select(.marks) } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(SchoolCalendar.title(day, pattern: "d MMMM yyyy")).font(.caption2).tracking(1.2).textCase(.uppercase)
                        ForEach(groups[day] ?? []) { mark in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(mark.subject) · \(mark.value)").font(.subheadline.weight(.medium))
                                if !mark.form.isEmpty { Text(mark.form).font(.caption) }
                            }
                        }
                    }
                    .foregroundStyle(.white)
                    .diaryCard(fill: first ? theme.accentContainer : nil)
                }.buttonStyle(DiaryPress())
            }
            if days.isEmpty { Text("Оценок пока нет").font(.subheadline).foregroundStyle(DiaryPalette.secondary) }
            if let updated = store.state.school.updated {
                Text("Обновлено \(updated.formatted(date: .numeric, time: .shortened))")
                    .font(.caption).foregroundStyle(DiaryPalette.secondary)
            }
            if let error = store.schoolError { Text(error).font(.caption).foregroundStyle(DiaryPalette.error) }
            Button {
                if store.session == nil { open(.school) }
                else { Task { _ = await store.sync(force: true) } }
            } label: {
                Text(store.session == nil ? "Моя школа" : (store.syncing ? "Обновление…" : "Обновить"))
                    .frame(maxWidth: .infinity)
            }.buttonStyle(MaterialAction(filled: true)).disabled(store.syncing)
        }
    }
}

private struct WeekDots: View {
    let week: [[TimedLesson]]
    let moment: LessonMoment
    var body: some View {
        let all = week.flatMap { $0 }
        let finished = all.filter { $0.date < moment.today || ($0.date == moment.today && $0.end <= moment.minute) }.count
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("НЕДЕЛЯ").tracking(1.4)
                Spacer()
                Text("\(finished)/\(all.count)").monospacedDigit()
            }.font(.caption2)
            Canvas { ctx, size in
                let cols = week.last?.isEmpty == false ? 7 : 6
                let rows = max(6, week.map(\.count).max() ?? 0)
                let dx = size.width / CGFloat(cols), dy = size.height / CGFloat(rows)
                for col in 0..<cols {
                    for row in 0..<rows {
                        let lesson = row < week[col].count ? week[col][row] : nil
                        let past = lesson.map { $0.date < moment.today || ($0.date == moment.today && $0.end <= moment.minute) } ?? false
                        let r = min(dx, dy) * (lesson == nil ? 0.11 : 0.33)
                        let x = dx * (CGFloat(col)+0.5), y = dy * (CGFloat(row)+0.5)
                        ctx.fill(Path(ellipseIn: CGRect(x: x-r, y: y-r, width: r*2, height: r*2)),
                                 with: .color(.white.opacity(past ? 1 : 0.49)))
                    }
                }
            }.frame(height: 86)
        }
        .frame(minHeight: 116, alignment: .topLeading)
        .diaryCard()
        .accessibilityLabel("Неделя. Завершено \(finished) из \(all.count) уроков")
    }
}

private struct ParticleOrb: View {
    @Environment(\.diaryQuietMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0/15, paused: reduceMotion || phase != .active)) { frame in
            Canvas { ctx, size in
                let t = reduceMotion ? 0 : frame.date.timeIntervalSinceReferenceDate * 0.75
                for i in 0..<72 {
                    let z = 1 - (Double(i) + 0.5) / 36
                    let a = Double(i) * 2.39996 + t
                    let ring = sqrt(1-z*z)
                    let x = size.width * (0.5 + 0.4 * ring * cos(a))
                    let y = size.height * (0.5 + 0.4 * z)
                    let depth = (1 + sin(a) * ring) / 2
                    let r = 0.38 + depth * 0.90
                    ctx.fill(Path(ellipseIn: CGRect(x:x-r, y:y-r, width:r*2, height:r*2)),
                             with: .color(.white.opacity(0.20 + depth * 0.8)))
                }
            }
        }.accessibilityHidden(true)
    }
}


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
