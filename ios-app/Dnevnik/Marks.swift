import SwiftUI

struct MarkBadge: View {
    var mark: Mark

    private var color: Color {
        switch mark.number {
        case 5: return Color(white: 0.794)
        case 4: return Color(white: 0.786)
        case 3: return DiaryPalette.warning
        case 1, 2: return DiaryPalette.error
        default: return DiaryPalette.secondary
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(mark.value).font(.subheadline.weight(.bold).monospacedDigit())
            if mark.weight > 1 { Text("×\(mark.weight)").font(.caption2.weight(.medium).monospacedDigit()) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .foregroundStyle(mark.number == 5 ? .black : color)
        .background(mark.number == 5 ? DiaryPalette.signal : color.opacity(0.10), in: Capsule())
        .overlay { Capsule().strokeBorder(color.opacity(0.65), lineWidth: 0.7) }
        .accessibilityLabel("Оценка \(mark.value), вес \(mark.weight)")
    }
}

struct MarksPanel: View {
    @EnvironmentObject private var theme: DiaryAppearance
    @EnvironmentObject private var store: DiaryStore
    @AppStorage("markSort") private var sort = "subject"
    @State private var allPeriods = false
    @State private var selection: Mark?
    var onlySchool = false
    var action: (Mark?) -> Void = { _ in }

    var body: some View {
        let marks = onlySchool ? store.state.school.marks : store.marks
        let summaries = store.state.school.periods
        let visible = marks.filter { mark in
            allPeriods || mark.manual || (summaries[mark.subject]?.currentMarkIDs?.contains(mark.id) ?? true)
        }
        let groups = Dictionary(grouping: visible, by: \.subject)
        let subjects = Set(groups.keys).union(summaries.keys).sorted { lhs, rhs in
            if sort == "average" {
                let left = average(groups[lhs] ?? [], summary: summaries[lhs]) ?? 0
                let right = average(groups[rhs] ?? [], summary: summaries[rhs]) ?? 0
                if left != right { return left > right }
            }
            return lhs.localizedStandardCompare(rhs) == .orderedAscending
        }

        let days = Dictionary(grouping: visible, by: \.date)
        let orderedDays = days.keys.sorted(by: >)
        LazyVStack(alignment: .leading, spacing: 12) {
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
                        Text("ИТОГИ ПЕРИОДА").font(.caption2.weight(.bold)).tracking(1.1)
                            .foregroundStyle(DiaryPalette.secondary)
                        Text("Средний балл").font(.subheadline.weight(.medium))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(mean.replacingOccurrences(of: ".", with: ","))
                            .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                        Text("\(visible.count) " + diaryPlural(visible.count, "оценка", "оценки", "оценок")).font(.caption).foregroundStyle(DiaryPalette.secondary)
                    }
                }
                .padding(16).frame(minHeight:110)
                .background { FlowBackground().scaleEffect(x:-1,y:1).opacity(0.55) }
                .clipShape(RoundedRectangle(cornerRadius:23))
            }
            DiarySegments(selection: Binding(get: { sort == "date" }, set: { sort = $0 ? "date" : "subject" }),
                          values: [(false, "По предметам"), (true, "По датам")], label: "Группировка оценок")
                .padding(.bottom, 4)
            if sort == "date" {
                if visible.isEmpty { EmptyRow(text: "Оценок пока нет", icon: "chart.bar") }
                ForEach(orderedDays, id: \.self) { day in
                    let values = (days[day] ?? []).sorted { $0.subject.localizedStandardCompare($1.subject) == .orderedAscending }
                    gradeCard(title: SchoolCalendar.title(day, pattern: "d MMMM yyyy"), values: values,
                              subject: false, highlighted: day == orderedDays.first)
                }
            } else {
                if subjects.isEmpty { EmptyRow(text: "Оценок пока нет", icon: "chart.bar") }
                ForEach(subjects, id: \.self) { subject in
                    let values = (groups[subject] ?? []).sorted { $0.date > $1.date }
                    gradeCard(title: subject, values: values, subject: true, highlighted: subject == subjects.first,
                              summary: summaries[subject])
                }
            }
            Menu {
                Picker("Период", selection: $allPeriods) {
                    Text("Текущий период").tag(false)
                    Text("Все периоды").tag(true)
                }
                if sort != "date" {
                    Picker("Сортировка", selection: $sort) {
                        Text("По названию").tag("subject")
                        Text("По среднему баллу").tag("average")
                    }
                }
            } label: { Label("Период и сортировка", systemImage: "slider.horizontal.3") }
            .buttonStyle(MaterialAction())
        }
        .sheet(item: $selection) { mark in
            NavigationStack {
                Form {
                    Section {
                        MarkBadge(mark: mark)
                        LabeledContent("Дата", value: SchoolCalendar.title(mark.date, pattern: "d MMMM yyyy"))
                        if !mark.form.isEmpty { LabeledContent("За что", value: mark.form) }
                        if !mark.period.isEmpty { LabeledContent("Период", value: mark.period) }
                        if mark.exam { Text("Экзамен") }
                        if !mark.comment.isEmpty { Text(mark.comment).textSelection(.enabled) }
                    }
                    Button("Закрыть") { selection = nil }
                }
                .diaryForm()
                .navigationTitle(mark.subject)
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private func gradeCard(title: String, values: [Mark], subject: Bool, highlighted: Bool,
                           summary: MarkPeriod? = nil) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title.uppercased()).font(.caption2.weight(.medium)).tracking(1.35)
            if subject {
                let score = average(values, summary: summary).map {
                    "Средний балл  " + $0.formatted(.number.locale(Locale(identifier: "ru_RU")).precision(.fractionLength(2)))
                }
                let line = [score, summary?.title].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                if !line.isEmpty { Text(line).font(.subheadline.weight(.medium)) }
            }
            ForEach(values) { mark in
                Button { pick(mark) } label: {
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
                .buttonStyle(.plain)
            }
            if let summary {
                if !summary.periodMark.isEmpty { Text("За период: " + summary.periodMark).font(.subheadline) }
                if !summary.yearMark.isEmpty { Text("За год: " + summary.yearMark).font(.subheadline) }
            }
            if values.isEmpty && summary == nil { Text("Оценок пока нет").font(.subheadline) }
        }
        .foregroundStyle(Color.white)
        .diaryCard(fill: highlighted ? theme.accentContainer : nil)
    }

    private func pick(_ mark: Mark) {
        if mark.manual { action(mark) }
        else { selection = mark }
    }

    private func average(_ marks: [Mark], summary: MarkPeriod?) -> Double? {
        let numbers = marks.compactMap { mark -> (Int, Int)? in
            guard let value = mark.number else { return nil }
            return (value, max(1, min(1000, mark.weight)))
        }
        let totalWeight = numbers.reduce(0) { $0 + $1.1 }
        if totalWeight == 0 { return Double((summary?.average ?? "").replacingOccurrences(of: ",", with: ".")) }
        return Double(numbers.reduce(0) { $0 + $1.0 * $1.1 }) / Double(totalWeight)
    }
}

struct MarkEditor: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    var original: Mark?
    @State private var subject: String
    @State private var value: String
    @State private var weight: Int
    @State private var date: Date
    @State private var form: String
    @State private var comment: String
    @State private var delete = false

    init(_ mark: Mark?) {
        original = mark
        _subject = State(initialValue: mark?.subject ?? "")
        _value = State(initialValue: mark?.value ?? "")
        _weight = State(initialValue: mark?.weight ?? 1)
        _date = State(initialValue: SchoolCalendar.date(mark?.date ?? SchoolCalendar.day()))
        _form = State(initialValue: mark?.form ?? "")
        _comment = State(initialValue: mark?.comment ?? "")
    }

    var body: some View {
        Form {
            Section {
                TextField("Предмет", text: $subject)
                let names = Set(store.diary.subjects.map(\.name) + store.marks.map(\.subject)).sorted()
                if !names.isEmpty {
                    Menu("Выбрать предмет") {
                        ForEach(names, id: \.self) { name in Button(name) { subject = name } }
                    }
                }
                TextField("Оценка", text: $value)
                HStack {
                    ForEach((1...5).reversed(), id: \.self) { number in
                        Button(String(number)) { value = String(number) }
                            .buttonStyle(MaterialAction(filled: value == String(number)))
                    }
                }
                Picker("Вес", selection: $weight) {
                    ForEach(1...4, id: \.self) { Text("×\($0)").tag($0) }
                }
                DatePicker("Дата", selection: $date, displayedComponents: .date)
                TextField("За что", text: $form)
                TextField("Комментарий", text: $comment, axis: .vertical)
            }
            NavigationLink("Мои оценки (\(store.diary.manualMarks?.count ?? 0))") {
                ManualMarksScreen()
            }
            if original != nil { Button("Удалить", role: .destructive) { delete = true } }
        }
        .diaryForm()
        .navigationTitle(original == nil ? "Новая оценка" : "Моя оценка")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            EditorButtons(save: {
                store.edit { diary in
                    let subjectID = diary.ensureSubject(subject.clean)
                    let name = diary.subject(subjectID)?.name ?? subject.clean
                    let mark = Mark(id: original?.id ?? UUID().uuidString, subject: name, value: value.clean,
                                    weight: weight, date: SchoolCalendar.day(date), form: form.clean,
                                    comment: comment.clean, manual: true)
                    var values = diary.manualMarks ?? []
                    values.upsert(mark)
                    diary.manualMarks = values
                }
                dismiss()
            }, disabled: subject.clean.isEmpty || value.clean.isEmpty)
        }
        .confirmationDialog("Удалить оценку?", isPresented: $delete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                store.edit { $0.manualMarks?.removeAll { $0.id == original?.id } }
                dismiss()
            }
        }
    }
}

private struct ManualMarksScreen: View {
    @EnvironmentObject private var store: DiaryStore
    var body: some View {
        List {
            Section {
                NavigationLink("История изменений") {
                    MarkHistoryScreen()
                }
            }
            ForEach((store.diary.manualMarks ?? []).sorted { $0.date > $1.date }) { mark in
                NavigationLink {
                    MarkEditor(mark)
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(mark.subject)
                            LessonMeta(text: SchoolCalendar.title(mark.date))
                        }
                        Spacer()
                        MarkBadge(mark: mark)
                    }
                }
                .swipeActions {
                    Button("Удалить", role: .destructive) {
                        store.edit { $0.manualMarks?.removeAll { $0.id == mark.id } }
                    }
                }
            }
        }
        .diaryForm()
        .navigationTitle("Мои оценки")
    }
}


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
