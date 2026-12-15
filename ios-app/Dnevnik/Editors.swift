import SwiftUI
import UniformTypeIdentifiers

struct HomeworkEditor: View {
    @EnvironmentObject private var theme: DiaryAppearance
    @EnvironmentObject private var store: DiaryStore
    let close: () -> Void
    let askAssistant: (String) -> Void
    let original: Homework?
    @State private var subject: Int
    @State private var text: String
    @State private var date: Date
    @State private var priority: Int
    @State private var done: Bool
    @State private var confirmingDelete = false
    @State private var showSubjects = false

    @Environment(\.diaryQuietMotion) private var reduceMotion
    @State private var showCalendar = false

    init(_ item: Homework?, close: @escaping () -> Void, askAssistant: @escaping (String) -> Void) {
        self.close = close
        self.askAssistant = askAssistant
        original = item
        _subject = State(initialValue: item?.subjectId ?? 0)
        _text = State(initialValue: item?.text ?? "")
        _date = State(initialValue: SchoolCalendar.date(item?.due ?? SchoolCalendar.day() + 1))
        _priority = State(initialValue: item?.priority ?? 1)
        _done = State(initialValue: item?.done ?? false)
    }

    var body: some View {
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
        .overlay { GlassRim(radius: 28) }
        .foregroundStyle(.white)
        .onAppear(perform: chooseSubject)
        .onChange(of: store.diary.subjects) { _ in chooseSubject() }
        .sheet(isPresented: $showSubjects) { NavigationStack { SubjectsScreen() } }
        .sheet(isPresented: $showCalendar) {
            VStack {
                DatePicker("Срок", selection: $date, displayedComponents: .date).datePickerStyle(.graphical)
                Button("Готово") { showCalendar = false }.buttonStyle(MaterialAction(filled: true))
            }.padding().presentationDetents([.medium, .large])
        }
        .confirmationDialog("Удалить задание?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                if let original { store.removeHomework(original) }
                close()
            }
        }
    }

    private var fields: some View {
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

    private var dateStrip: some View {
        let today = SchoolCalendar.day(), selected = SchoolCalendar.day(date)
        let dates = Set((today-1...today+13)).union([selected]).sorted()
        return ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(dates, id: \.self) { day in
                        Button { date = SchoolCalendar.date(day) } label: {
                            VStack(spacing: 2) {
                                Text(SchoolCalendar.title(day, pattern: "EE")).font(.caption2)
                                Text(SchoolCalendar.title(day, pattern: "d")).font(.subheadline)
                            }
                            .frame(width: 42, height: 52).foregroundStyle(day == selected ? .black : .white)
                            .background(day == selected ? theme.accent : theme.surface, in: Capsule())
                            .overlay { Capsule().strokeBorder(DiaryPalette.outline) }
                        }.id(day).buttonStyle(.plain)
                        .accessibilityLabel(SchoolCalendar.title(day, pattern: "EEEE, d MMMM"))
                        .accessibilityAddTraits(day == selected ? .isSelected : [])
                    }
                }
            }
            .onAppear { reader.scrollTo(selected, anchor: .center) }
            .onChange(of: selected) { day in DiaryMotion.change(reduceMotion) { reader.scrollTo(day, anchor: .center) } }
        }
    }

    private func caption(_ title: String) -> some View {
        Text(title.uppercased()).font(.caption2.weight(.medium)).tracking(1.2)
    }

    private func chooseSubject() {
        guard original == nil, subject == 0, let first = store.diary.subjects.first else { return }
        subject = first.id
        date = SchoolCalendar.date(store.diary.homeworkDue(for: subject))
    }

    private func save() {
        store.edit { diary in
            var item = original ?? Homework(id: diary.nextID, subjectId: subject, text: "", due: SchoolCalendar.day())
            item.subjectId = subject
            item.text = text.clean
            item.due = SchoolCalendar.day(date)
            item.priority = priority
            item.done = done
            if original?.done != done { item.completionOverride = original == nil && !done ? nil : done }
            diary.homework.upsert(item)
        }
        close()
    }
}

struct NoteEditor: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    let original: Note?
    @State private var text: String
    @State private var delete = false

    init(_ item: Note?) {
        original = item
        _text = State(initialValue: item?.text ?? "")
    }

    var body: some View {
        Form {
            TextField("Заметка", text: $text, axis: .vertical).lineLimit(5...14)
            if original != nil { Button("Удалить", role: .destructive) { delete = true } }
        }
        .diaryForm()
        .navigationTitle(original == nil ? "Новая заметка" : "Заметка")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            EditorButtons(save: {
                store.edit { diary in
                    var note = original ?? Note(id: diary.nextID, text: "")
                    note.text = text.clean
                    diary.notes.upsert(note)
                }
                dismiss()
            }, disabled: text.clean.isEmpty)
        }
        .confirmationDialog("Удалить заметку?", isPresented: $delete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                store.edit { $0.notes.removeAll { $0.id == original?.id } }
                dismiss()
            }
        }
    }
}

struct LessonEditor: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    let day: Int
    let num: Int
    let lesson: Lesson?
    @State private var subject: Int
    @State private var parity: Int
    @State private var room: String

    init(day: Int, num: Int, lesson: Lesson?) {
        self.day = day
        self.num = num
        self.lesson = lesson
        _subject = State(initialValue: lesson?.subjectId ?? 0)
        _parity = State(initialValue: lesson?.parity ?? 0)
        _room = State(initialValue: lesson?.room ?? "")
    }

    var body: some View {
        Form {
            Section(SchoolCalendar.title(day, pattern: "EEEE").capitalizedFirst) {
                Picker("Предмет", selection: $subject) {
                    if subject == 0 { Text("Выбрать").tag(0) }
                    ForEach(store.diary.subjects) { Text($0.name).tag($0.id) }
                }
                if store.diary.useParity {
                    Picker("Повтор", selection: $parity) {
                        Text("Каждую неделю").tag(0)
                        Text("Нечётную").tag(1)
                        Text("Чётную").tag(2)
                    }
                }
                TextField("Кабинет (если другой)", text: $room)
            }
            if let lesson {
                Button("Убрать урок", role: .destructive) {
                    store.edit { $0.lessons.removeAll { $0.id == lesson.id } }
                    dismiss()
                }
            }
        }
        .diaryForm()
        .navigationTitle("Урок \(num)")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if subject == 0 { subject = store.diary.subjects.first?.id ?? 0 } }
        .toolbar {
            EditorButtons(save: {
                store.edit { diary in
                    diary.putLesson(Lesson(id: lesson?.id ?? diary.nextID, day: SchoolCalendar.weekday(day),
                                           num: num, subjectId: subject, parity: diary.useParity ? parity : 0, room: room.clean))
                }
                dismiss()
            }, disabled: subject == 0)
        }
    }
}

struct SubjectsScreen: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        List {
            ForEach(store.diary.subjects) { subject in
                NavigationLink {
                    SubjectEditor(subject)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(subject.name)
                        if !subject.room.isEmpty || !subject.teacher.isEmpty {
                            LessonMeta(text: [subject.room, subject.teacher].filter { !$0.isEmpty }.joined(separator: " · "))
                        }
                        if !subject.bring.isEmpty { LessonMeta(text: "Взять " + subject.bring) }
                    }
                }
            }
            NavigationLink { SubjectEditor(nil) } label: { Label("Новый предмет", systemImage: "plus") }
        }
        .diaryForm()
        .navigationTitle("Предметы")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
    }
}

struct SubjectEditor: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    let original: Subject?
    @State private var subject: Subject
    @State private var delete = false

    init(_ item: Subject?) {
        original = item
        _subject = State(initialValue: item ?? Subject(id: 0, name: ""))
    }

    var body: some View {
        Form {
            TextField("Название", text: $subject.name)
            TextField("Краткое название", text: $subject.short)
            TextField("Кабинет", text: $subject.room)
            TextField("Учитель", text: $subject.teacher)
            TextField("Что брать с собой", text: $subject.bring)
            if original != nil { Button("Удалить предмет", role: .destructive) { delete = true } }
        }
        .diaryForm()
        .navigationTitle(original == nil ? "Новый предмет" : "Предмет")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            EditorButtons(save: {
                store.edit { diary in
                    subject.name = subject.name.clean
                    subject.short = String(subject.short.clean.prefix(6))
                    if subject.id == 0 { subject.id = diary.nextID }
                    diary.subjects.upsert(subject)
                }
                dismiss()
            }, disabled: subject.name.clean.isEmpty)
        }
        .confirmationDialog("Удалить предмет, его уроки и задания?", isPresented: $delete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                store.edit {
                    let hidden = $0.homework.filter { $0.subjectId == subject.id }.compactMap(\.sourceID)
                    $0.hiddenSchoolHomework = ($0.hiddenSchoolHomework ?? []).union(hidden)
                    $0.subjects.removeAll { $0.id == subject.id }
                    $0.lessons.removeAll { $0.subjectId == subject.id }
                    $0.homework.removeAll { $0.subjectId == subject.id }
                }
                dismiss()
            }
        }
    }
}

struct BellsScreen: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    @State private var times: [Bell] = []

    var body: some View {
        Form {
            ForEach($times) { $bell in
                Section("Урок \(bell.num)") {
                    DatePicker("Начало", selection: time($bell.start), displayedComponents: .hourAndMinute)
                    DatePicker("Конец", selection: time($bell.end), displayedComponents: .hourAndMinute)
                }
            }
            Button("Добавить звонок") {
                let start = min(1380, (times.last?.end ?? 500) + 10)
                times.append(Bell(num: (times.last?.num ?? 0) + 1, start: start, end: start + 45))
            }
            .disabled(times.count >= 24)
            Button("Удалить последний", role: .destructive) { if !times.isEmpty { times.removeLast() } }
                .disabled(times.isEmpty)
        }
        .diaryForm()
        .navigationTitle("Звонки")
        .onAppear { times = store.diary.bells.sorted { $0.num < $1.num } }
        .toolbar {
            EditorButtons(save: {
                store.edit { $0.bells = times }
                dismiss()
            }, disabled: times.contains { $0.end <= $0.start })
        }
    }

    private func time(_ value: Binding<Int>) -> Binding<Date> {
        Binding(get: {
            Calendar.current.date(bySettingHour: value.wrappedValue / 60, minute: value.wrappedValue % 60,
                                  second: 0, of: .now) ?? .now
        }, set: {
            let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
            value.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        })
    }
}

struct EditorButtons: ToolbarContent {
    @Environment(\.dismiss) private var dismiss
    let save: () -> Void
    let disabled: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) { Button("Сохранить", action: save).disabled(disabled) }
    }
}

struct DiaryArchive: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw DiaryError.message("Файл недоступен.") }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct DiarySettings: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false
    @State private var exporting = false
    @State private var document: DiaryArchive?
    @State private var replacement: Diary?
    @State private var confirm = false

    var body: some View {
        Form {
            Section {
                ZStack(alignment:.leading) {
                    FlowBackground(busy:store.syncing)
                    VStack(alignment:.leading,spacing:4) {
                        Text("EsyD").font(.title.bold())
                        Text("RADIAL FLOW   /   1.0").font(.caption.monospaced()).tracking(1)
                    }.padding()
                }.frame(height:100).listRowInsets(EdgeInsets())
            }
            Section("Приложение") {
                NavigationLink { AppearanceScreen() } label: { Label("Оформление", systemImage: "paintpalette") }
                NavigationLink { AssistantScreen() } label: { Label("Ассистент", systemImage: "sparkles") }
                NavigationLink { SchoolScreen() } label: { Label("Моя школа", systemImage: "graduationcap") }
                NavigationLink { DiaryBadges() } label: { Label("Значки дневника", systemImage: "seal") }
            }
            Section("Расписание") {
                NavigationLink("Предметы") { SubjectsScreen() }
                NavigationLink("Звонки") { BellsScreen() }
                Toggle("Чётные / нечётные недели", isOn: Binding(get: { store.diary.useParity }, set: { value in
                    store.edit { $0.useParity = value }
                }))
            }
            Section("Данные") {
                Button("Экспорт") {
                    do {
                        let encoder = JSONEncoder()
                        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                        document = DiaryArchive(data: try encoder.encode(store.diary))
                        exporting = true
                    } catch { store.error = error.localizedDescription }
                }
                Button("Импорт") { importing = true }
                Button("Загрузить пример") { replacement = .example(); confirm = true }
                Button("Очистить дневник", role: .destructive) { replacement = Diary(); confirm = true }
            }
        }
        .diaryForm()
        .navigationTitle("Настройки")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "diary") {
            if case .failure(let error) = $0 { store.error = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 12_000_000 else { throw DiaryError.message("Файл слишком большой.") }
                replacement = try Diary.imported(Data(contentsOf: url))
                confirm = true
            } catch { store.error = error.localizedDescription }
        }
        .confirmationDialog("Заменить текущий дневник?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Заменить", role: .destructive) {
                if let replacement { store.replaceDiary(replacement) }
                self.replacement = nil
            }
        }
    }
}
