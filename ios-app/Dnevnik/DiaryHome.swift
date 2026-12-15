import SwiftUI

enum DiaryTab: String, CaseIterable {
    case wall = "Сегодня"
    case tasks = "ДЗ"
    case lessons = "Уроки"
    case marks = "Оценки"

    var symbol: String {
        switch self {
        case .wall: return "circle.hexagongrid"
        case .tasks: return "checklist"
        case .lessons: return "calendar"
        case .marks: return "chart.bar.fill"
        }
    }

    var title: String {
        switch self {
        case .wall: return "EsyD"
        case .tasks: return "Задания"
        default: return rawValue
        }
    }
}

enum DiarySheet: Identifiable {
    case settings, appearance, subjects, bells, school, assistant, assistantPrompt(String)
    case note(Note?), mark(Mark?), lesson(Int, Int, Lesson?)

    var id: String {
        switch self {
        case .settings: return "settings"
        case .appearance: return "appearance"
        case .subjects: return "subjects"
        case .bells: return "bells"
        case .school: return "school"
        case .assistant: return "assistant"
        case .assistantPrompt(let prompt): return "assistant-prompt-\(prompt.hashValue)"
        case .note(let value): return "note-\(value?.id ?? 0)"
        case .mark(let value): return "mark-\(value?.id ?? "new")"
        case .lesson(let day, let num, let value): return "lesson-\(day)-\(num)-\(value?.id ?? 0)"
        }
    }
}

struct DiaryHome: View {
    @EnvironmentObject private var theme: DiaryAppearance
    @EnvironmentObject private var store: DiaryStore
    @State private var tab = DiaryTab.wall
    @State private var sheet: DiarySheet?
    @State private var selectedDay = SchoolCalendar.day()
    @State private var homeworkFilter = HomeworkFilter.active
    @AppStorage("markSort") private var markSort = "subject"
    @AppStorage("esyd.onboarding.completed") private var onboardingCompleted = false
    @State private var onboardingPage = 0

    @AppStorage("radial.list") private var listMode = false
    @State private var launching = true
    @State private var cityWarning = false
    @State private var editingHomework = false
    @State private var draftItem: Homework?
    @State private var draftOrigin: CGPoint?
    @Environment(\.diaryQuietMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var navigationIndicator
    @ScaledMetric(relativeTo: .largeTitle) private var displaySize = 29.0

    var body: some View {
        TimelineView(.periodic(from: Calendar.current.dateInterval(of: .minute, for: .now)?.start ?? .now, by: 60)) { context in
            let today = SchoolCalendar.day(context.date)
            let moment = LessonMoment(date: context.date, lessons: store.schedule(today))
            ZStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if tab == .wall {
                            masthead(today)
                            if cityWarning {
                                Button("Проверить подключение школы  ↗") { sheet = .school }
                                    .font(.subheadline).frame(minHeight:44)
                            }
                        } else { heading }
                        switch tab {
                        case .wall:
                            Group {
                                DiaryWall(moment: moment, open: { sheet = $0 }, openHomework: editHomework,
                                          select: selectTab, showDay: goToDay)
                            }
                        case .tasks: homework
                        case .lessons: lessons
                        case .marks: MarksPanel(action: { sheet = .mark($0) })
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 12)
                    .frame(maxWidth: 650)
                    .frame(maxWidth: .infinity)
                }
                .environment(\.diaryQuietMotion, reduceMotion || sheet != nil)
                .id(tab)
                .transition(reduceMotion ? .identity : .opacity.combined(with:.offset(y:10)))
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .top, spacing: 0) {
                    if tab != .wall { statusMenu(moment).padding(.bottom, 6).background(.thinMaterial) }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    tabs.padding(.top, 6).background(theme.background)
                }
            }
        }
        .background(theme.background.ignoresSafeArea())
        .foregroundStyle(.white)
        .coordinateSpace(name: "diaryViewport")
        .allowsHitTesting(!launching && !editingHomework)
        .accessibilityHidden(launching || editingHomework)
        .overlay {
            GeometryReader { proxy in
                let origin = draftOrigin.map {
                    UnitPoint(x: min(1, max(0, $0.x / max(1, proxy.size.width))),
                              y: min(1, max(0, $0.y / max(1, proxy.size.height))))
                } ?? .center
                ZStack {
                    if editingHomework {
                        Button(action: closeHomework) { Color.black.opacity(0.75).ignoresSafeArea() }
                            .buttonStyle(.plain).accessibilityHidden(true).transition(.opacity)
                        HomeworkEditor(draftItem, close: closeHomework, askAssistant: { prompt in
                            closeHomework()
                            sheet = .assistantPrompt(prompt)
                        })
                            .padding(12)
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.13, anchor: origin).combined(with: .opacity))
                            .accessibilityAddTraits(.isModal)
                            .accessibilityAction(.escape, closeHomework)
                    }
                }
            }.allowsHitTesting(editingHomework)
        }
        .overlay {
            if launching && !reduceMotion { DiaryLaunch().transition(.opacity).allowsHitTesting(false) }
        }
        .overlay {
            if !onboardingCompleted && !launching { onboardingOverlay.transition(.opacity) }
        }
        .task {
            guard launching else { return }
            do { try await Task.sleep(nanoseconds: reduceMotion ? 1 : 1_180_000_000) } catch { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { launching = false }
            presentShortcut()
            if let city = CityAccount.saved() {
                do { _ = try await city.profile() }
                catch { if !Task.isCancelled { cityWarning = true } }
            }
        }
        .tint(theme.accent)
        .sheet(item: $sheet, onDismiss: { cityWarning = false; presentShortcut() }) { navigationSheet($0) }
        .onAppear(perform: presentShortcut)
        .onOpenURL { url in
            if url == WidgetSnapshot.openLessons {
                selectedDay = SchoolCalendar.day()
                selectTab(.lessons)
            }
        }
        .onChange(of: store.openSchool) { _ in presentShortcut() }
        .alert("EsyD", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("Закрыть", role: .cancel) { store.error = nil }
        } message: { Text(store.error ?? "") }
    }

    private var onboardingOverlay: some View {
        ZStack {
            Color.black.opacity(0.94).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 22) {
                HStack { MorphingSymbol().frame(width: 34, height: 34); Text("EsyD").font(.title2.bold()); Spacer(); Text("НАЧАЛО").font(.caption2.monospaced()).foregroundStyle(DiaryPalette.secondary) }
                Spacer(minLength: 8)
                Text(onboardingPage == 0 ? "Твой школьный день — в одном месте." : ["", "Главный экран", "Домашние задания", "Расписание", "Оценки и история", "Моя школа и настройки"][onboardingPage])
                    .font(.system(size: 32, weight: .bold, design: .rounded)).fixedSize(horizontal: false, vertical: true)
                Text(onboardingPage == 0
                     ? "Подключи школьный аккаунт, чтобы получать расписание, оценки и задания. Вход выполняется через официальный экран выбранной школьной системы."
                     : ["", "Здесь собраны ближайший урок, важные дела и быстрые переходы к разделам.", "Создавай задания, указывай срок, отмечай выполнение и открывай материалы.", "Смотри уроки по дням, редактируй расписание и кабинеты.", "Добавляй оценки, следи за средним баллом и открывай историю изменений.", "В разделе «Моя школа» подключается аккаунт и обновляются школьные данные. Настройки оформления и резервные копии находятся в меню."][onboardingPage])
                    .font(.body).foregroundStyle(DiaryPalette.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                HStack(spacing: 8) {
                    ForEach(0..<6, id: \.self) { index in Capsule().fill(index == onboardingPage ? Color.white : Color.white.opacity(0.2)).frame(height: 4) }
                }
                if onboardingPage == 0 {
                    Button { onboardingPage = 1; sheet = .school } label: {
                        Text("Подключить школьный аккаунт").frame(maxWidth: .infinity).frame(height: 54)
                    }.buttonStyle(MaterialAction(filled: true))
                    Button("Сначала посмотреть приложение") { onboardingPage = 1 }
                        .frame(maxWidth: .infinity).frame(height: 44)
                } else {
                    Button {
                        if onboardingPage >= 5 { onboardingCompleted = true }
                        else { withAnimation(.easeInOut(duration: 0.2)) { onboardingPage += 1 } }
                    } label: {
                        Text(onboardingPage == 5 ? "Начать работу" : "Далее").frame(maxWidth: .infinity).frame(height: 54)
                    }.buttonStyle(MaterialAction(filled: true))
                    Button("Пропустить обучение") { onboardingCompleted = true }
                        .frame(maxWidth: .infinity).frame(height: 42)
                }
            }
            .padding(26).frame(maxWidth: 560, maxHeight: 650)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(.white.opacity(0.15), lineWidth: 1))
            .padding(20)
        }
        .zIndex(100)
    }

    private func masthead(_ day: Int) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 9) { MorphingSymbol().frame(width:25,height:25); Text("EsyD").font(.system(size: 29, weight: .heavy, design: .rounded)).tracking(-1) }
                Text(SchoolCalendar.title(day, pattern: "EEEE, d MMMM").capitalizedFirst)
                    .font(.caption.weight(.medium)).foregroundStyle(DiaryPalette.secondary)
            }
            Spacer(minLength: 0)
            Button { sheet = .school } label: {
                Image(systemName: store.session != nil ? "person.crop.circle.badge.checkmark" : "person.crop.circle")
                    .font(.title3).frame(width:44,height:44)
            }.accessibilityLabel("Моя школа")
            Button { sheet = .appearance } label: {
                Image(systemName: "paintpalette").frame(width: 44, height: 44)
            }.accessibilityLabel("Оформление")
            Menu {
                commonMenu
            } label: {
                Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44)
                    .background(theme.raised, in: Circle())
            }.accessibilityLabel("Меню EsyD")
        }.foregroundStyle(.white)
    }

    private func statusMenu(_ moment: LessonMoment) -> some View {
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
                HStack(spacing: 10) {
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
                .frame(minHeight: 44)
            }
            .accessibilityHint("Открыть меню дневника")
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: 650)
    }

    private var commonMenu: some View {
        Group {
            Button("Моя школа", diaryIcon: "graduationcap") { sheet = .school }
            Button("Ассистент", diaryIcon: "sparkles") { sheet = .assistant }
            Button("Оформление", diaryIcon: "paintpalette") { sheet = .appearance }
            Button("Настройки", diaryIcon: "gearshape") { sheet = .settings }
            Button("Предметы", diaryIcon: "books.vertical") { sheet = .subjects }
            Button("Звонки", diaryIcon: "bell") { sheet = .bells }
        }
    }

    private var heading: some View {
        HStack(spacing: 12) {
            VStack(alignment:.leading,spacing:4) {
                Text("ESYD   /   " + (tab == .tasks ? "02" : tab == .lessons ? "03" : "04"))
                    .font(.caption2.monospaced()).tracking(2).foregroundStyle(.secondary)
                Text(tab.title).font(.system(size: displaySize, weight: .bold)).tracking(-0.8)
                .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            switch tab {
            case .lessons:
                Menu {
                    Button("Сегодня") { selectedDay = SchoolCalendar.day() }
                    Button("Предыдущая неделя") { selectedDay -= 7 }
                    Button("Следующая неделя") { selectedDay += 7 }
                    Button("Воскресенье") { selectedDay = SchoolCalendar.monday(selectedDay) + 6 }
                    if store.state.school.coveredDays.contains(selectedDay) {
                        Button(store.state.schoolSchedule ? "Своё расписание" : "Школьное расписание") {
                            store.setSchoolSchedule(!store.state.schoolSchedule)
                        }
                    }
                    Divider()
                    commonMenu
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44)
                        .overlay { Circle().strokeBorder(DiaryPalette.outline) }
                }.accessibilityLabel("Меню расписания")
            case .tasks, .marks:
                let markCount = markSort == "date" ? store.marks.count
                    : Set(store.marks.map(\.subject)).union(store.state.school.periods.keys).count
                let total = tab == .tasks ? store.diary.homework.filter { !$0.done }.count : markCount
                HStack(spacing: 7) {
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
                .accessibilityLabel(tab == .tasks ? "Активных заданий \(total)" : (markSort == "date" ? "Оценок \(total)" : "Предметов с оценками \(total)"))
            case .wall: EmptyView()
            }
        }
    }

    private func goToDay(_ day: Int) {
        selectedDay = day
        selectTab(.lessons)
    }

    private func selectTab(_ selection: DiaryTab) {
        guard tab != selection else { return }
        DiaryMotion.change(reduceMotion) { tab = selection }
    }

    private func editHomework(_ item: Homework?, _ origin: CGPoint?) {
        draftItem = item
        draftOrigin = origin
        DiaryMotion.change(reduceMotion) { editingHomework = true }
    }

    private func closeHomework() {
        DiaryMotion.change(reduceMotion) { editingHomework = false }
        presentShortcut()
    }

    private func presentShortcut() {
        guard !launching, store.openSchool, sheet == nil, !editingHomework else { return }
        store.openSchool = false
        sheet = .school
    }

    private func navigationSheet(_ value: DiarySheet) -> some View {
        NavigationStack {
            switch value {
            case .settings: DiarySettings()
            case .appearance: AppearanceScreen().toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { sheet = nil } } }
            case .subjects: SubjectsScreen()
            case .bells: BellsScreen()
            case .school: SchoolScreen()
            case .assistant: AssistantScreen()
            case .assistantPrompt(let prompt): AssistantScreen(initialPrompt: prompt)
            case .note(let item): NoteEditor(item)
            case .mark(let item): MarkEditor(item)
            case .lesson(let day, let num, let item): LessonEditor(day: day, num: num, lesson: item)
            }
        }
        .tint(theme.accent)
        .presentationDragIndicator(.visible)
        .presentationDetents([.large])
    }

    private var tabs: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(DiaryTab.allCases, id: \.self) { item in
                    let selected = item == tab
                    Button { selectTab(item) } label: {
                        VStack(spacing: 3) {
                            if theme.settings.navIcons {
                                Image(systemName: item.symbol).font(.system(size: 17, weight: .semibold))
                            }
                            Text(item.rawValue)
                                .font(theme.settings.navIcons ? .caption2.weight(.semibold) : .subheadline.weight(.medium))
                        }
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(selected ? .black : .white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background {
                                if selected {
                                    Capsule().fill(theme.accent).matchedGeometryEffect(id: "tab", in: navigationIndicator)
                                }
                            }.contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                if theme.settings.integratedAdd { addButton }
            }
            .padding(4).background { DiaryPanel(shape: RoundedRectangle(cornerRadius: 21)) }
            .overlay { RoundedRectangle(cornerRadius: 21).strokeBorder(DiaryPalette.outline, lineWidth: 0.5) }
            if !theme.settings.integratedAdd { addButton }
        }
        .padding(.horizontal, 14).padding(.bottom, 4)
        .frame(maxWidth: 650)
    }

    private var addButton: some View {
        Button(action: add) {
                Image(systemName: "plus").font(.system(size: 23, weight: .medium))
                    .foregroundStyle(.black).frame(width: theme.settings.integratedAdd ? 42 : 52, height: theme.settings.integratedAdd ? 42 : 52)
                    .background(theme.accent, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
            }
            .buttonStyle(DiaryPress(radius: 26)).accessibilityLabel(addLabel)
    }

    private var addLabel: String {
        switch tab {
        case .wall: return "Новая заметка"
        case .tasks: return "Новое задание"
        case .lessons: return "Добавить урок"
        case .marks: return "Новая оценка"
        }
    }

    private func add() {
        switch tab {
        case .wall: sheet = .note(nil)
        case .tasks: editHomework(nil, nil)
        case .marks: sheet = .mark(nil)
        case .lessons:
            let day = SchoolCalendar.weekday(selectedDay)
            let parity = SchoolCalendar.parity(selectedDay)
            let scheduled = store.diary.lessons.filter { $0.day == day && ($0.parity == 0 || !store.diary.useParity || $0.parity == parity) }
            if store.diary.subjects.isEmpty { sheet = .subjects }
            else if let free = store.diary.bells.first(where: { bell in !scheduled.contains { $0.num == bell.num } }) {
                sheet = .lesson(selectedDay, free.num, nil)
            } else { sheet = .bells }
        }
    }

    private var homework: some View {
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
                    Text("НУЖНО СДЕЛАТЬ").font(.caption2.weight(.bold)).tracking(1.2)
                        .foregroundStyle(DiaryPalette.secondary)
                    Text("\(activeCount) активных").font(.title3.bold())
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("СРОК ПРОШЁЛ").font(.caption2.weight(.bold)).tracking(1.0)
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
            if !records.isEmpty && !typeSize.isAccessibilitySize {
                Button { DiaryMotion.change(reduceMotion) { listMode.toggle() } } label: {
                    Label(listMode ? "По предметам" : "Список по датам", systemImage:listMode ? "circle.hexagongrid" : "list.bullet")
                        .frame(minHeight:44)
                }
            }
            if !listMode && !typeSize.isAccessibilitySize {
                OrganicHomework(items: records.sorted { $0.due < $1.due }, compact:false) { homeworkRow($0) }
            } else {
            ForEach(days, id: \.self) { day in
                let tasks = (grouped[day] ?? []).sorted { (-$0.priority, $0.id) < (-$1.priority, $1.id) }
                PanelCaption(title: homeworkDate(day, today: today), detail: String(tasks.count))
                    .padding(.top, 8).padding(.bottom, 1)
                ForEach(tasks) { homeworkRow($0) }
            }
            }
        }
    }

    private func homeworkDate(_ day: Int, today: Int) -> String {
        if day == Int.min { return "Просрочено" }
        let date = SchoolCalendar.title(day, pattern: "EE, d MMMM")
        if day == today { return "Сегодня · " + date }
        if day == today + 1 { return "Завтра · " + date }
        return date
    }

    private func homeworkRow(_ item: Homework) -> some View {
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
        .background { DiaryPanel(shape: RoundedRectangle(cornerRadius: 19, style: .continuous)) }
        .overlay { GlassRim(radius: 21) }
        .opacity(item.done ? 0.66 : 1)
        .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.97)))
    }

    private var lessons: some View {
        let monday = SchoolCalendar.monday(selectedDay)
        let includeSunday = selectedDay == monday + 6 || !store.schedule(monday + 6).isEmpty
        let days = Array(monday...(monday + (includeSunday ? 6 : 5)))
        let schedule = store.schedule(selectedDay)
        let count = schedule.filter { !$0.event && !$0.cancelled }.count
        let otherWeek = monday != SchoolCalendar.monday(SchoolCalendar.day())
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 2) {
                ForEach(days, id: \.self) { day in
                    Button { selectedDay = day } label: {
                        VStack(spacing: 4) {
                            Text(SchoolCalendar.title(day, pattern: "EE").uppercased()).font(.caption2)
                            Text(SchoolCalendar.title(day, pattern: "d")).font(.headline)
                        }.frame(maxWidth: .infinity, minHeight: 55)
                         .foregroundStyle(selectedDay == day ? Color.black : Color.white)
                         .background(selectedDay == day ? theme.accent : Color.clear, in: Capsule())
                    }.buttonStyle(.plain)
                }
            }
            PanelCaption(title: SchoolCalendar.title(selectedDay, pattern: otherWeek ? "EEEE, d MMM" : "EEEE"),
                         detail: "\(count) " + diaryPlural(count, "урок", "урока", "уроков"))
                .padding(.top, 5)
            if store.diary.useParity {
                Text(SchoolCalendar.parity(selectedDay) == 1 ? "Нечётная неделя" : "Чётная неделя")
                    .font(.caption).foregroundStyle(DiaryPalette.secondary)
            }
            VStack(spacing: 9) {
                if store.state.schoolSchedule && store.state.school.coveredDays.contains(selectedDay) {
                    if schedule.isEmpty { EmptyRow(text: "Уроков нет", icon: "calendar") }
                    ForEach(Array(schedule.enumerated()), id: \.element.id) { index, lesson in
                        TimedLessonRow(lesson: lesson, number: index + 1).diaryArrival(index)
                    }
                } else {
                    if store.diary.bells.isEmpty {
                        Button("Задать звонки") { sheet = .bells }.buttonStyle(MaterialAction())
                    }
                    ForEach(store.diary.bells.sorted { $0.num < $1.num }) { bell in
                        localSlot(bell).diaryArrival(bell.num - 1)
                    }
                }
            }
            .id(selectedDay)
        }
    }

    private func localSlot(_ bell: Bell) -> some View {
        let weekday = SchoolCalendar.weekday(selectedDay), parity = SchoolCalendar.parity(selectedDay)
        let candidates = store.diary.lessons.filter {
            $0.day == weekday && $0.num == bell.num && ($0.parity == 0 || !store.diary.useParity || $0.parity == parity)
        }
        let lesson = candidates.first { $0.parity == parity } ?? candidates.first
        let subject = lesson.flatMap { store.diary.subject($0.subjectId) }
        return Button {
            sheet = store.diary.subjects.isEmpty ? .subjects : .lesson(selectedDay, bell.num, lesson)
        } label: {
            HStack(spacing: 10) {
                LessonTimes(start: bell.start, end: bell.end)
                if let subject {
                    let room = lesson?.room.or(subject.room) ?? subject.room
                    VStack(alignment: .leading, spacing: 3) {
                        LessonTitle(number: bell.num, title: subject.name, complete: past(bell.end))
                        Text(["каб. " + room.or("–"), subject.teacher].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(DiaryPalette.secondary)
                        if !subject.bring.isEmpty { LessonMeta(text: "Взять " + subject.bring) }
                    }.lessonCard()
                } else {
                    Text("+  свободно").font(.subheadline)
                        .foregroundStyle(DiaryPalette.secondary)
                        .padding(.horizontal, 15).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .overlay {
                            RoundedRectangle(cornerRadius: 19)
                                .strokeBorder(.white.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [2, 5]))
                        }
                }
            }.contentShape(Rectangle())
        }
        .buttonStyle(DiaryPress()).accessibilityHint("Редактировать урок \(bell.num)")
    }

    private func past(_ minute: Int) -> Bool {
        let now = Date.now, today = SchoolCalendar.day(now)
        let time = Calendar.current.dateComponents([.hour,.minute], from: now)
        return selectedDay < today || (selectedDay == today && minute <= (time.hour ?? 0)*60 + (time.minute ?? 0))
    }
}

enum HomeworkFilter: String, CaseIterable {
    case active = "Активные", all = "Все", done = "Готово"
    func includes(_ homework: Homework) -> Bool { self == .all || homework.done == (self == .done) }
}

private struct LessonTimes: View {
    let start: Int
    let end: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(SchoolCalendar.time(start))
            Text(SchoolCalendar.time(end)).foregroundStyle(DiaryPalette.secondary)
        }
        .font(.caption.monospacedDigit()).frame(minWidth: 46, alignment: .leading)
        .padding(.trailing,14)
        .overlay(alignment:.trailing) {
            ZStack(alignment:.top) {
                Capsule().fill(.white.opacity(0.24)).frame(width:1)
                Circle().fill(.white).frame(width:7,height:7)
            }.padding(.vertical,4)
        }
    }
}

private struct LessonTitle: View {
    let number: Int?
    let title: String
    let complete: Bool
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            if let number { Text(String(number)).font(.caption2).foregroundStyle(DiaryPalette.secondary) }
            Text(title).font(.body.weight(.medium))
            Spacer(minLength: 3)
            Image(systemName: complete ? "checkmark" : "chevron.right").font(.caption.weight(.medium))
                .accessibilityHidden(true)
        }
    }
}

struct TimedLessonRow: View {
    var lesson: TimedLesson
    var number: Int? = nil
    @State private var expanded = false
    @Environment(\.diaryQuietMotion) private var reduceMotion

    var body: some View {
        let complete = SchoolCalendar.date(lesson.date).addingTimeInterval(Double(lesson.end) * 60) <= Date.now
        Button { DiaryMotion.change(reduceMotion) { expanded.toggle() } } label: {
            HStack(spacing: 10) {
                LessonTimes(start: lesson.start, end: lesson.end)
                VStack(alignment: .leading, spacing: 4) {
                    LessonTitle(number: number, title: lesson.subject, complete: complete)
                        .strikethrough(lesson.cancelled)
                    Text(["каб. " + lesson.room.or("–"), lesson.teacher].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(DiaryPalette.secondary)
                    if lesson.cancelled { LessonMeta(text: "Отменён") }
                    if lesson.replaced { LessonMeta(text: "Замена") }
                    if expanded {
                        if !lesson.homework.isEmpty { Text(lesson.homework).font(.subheadline) }
                        if !lesson.bring.isEmpty { LessonMeta(text: "Взять " + lesson.bring) }
                        if !lesson.marks.isEmpty { LessonMeta(text: lesson.marks.joined(separator: " · ")) }
                        Text(SchoolCalendar.title(lesson.date, pattern: "EEEE, d MMMM"))
                            .font(.caption2).foregroundStyle(DiaryPalette.secondary)
                    }
                }.lessonCard()
            }.contentShape(Rectangle())
        }
        .buttonStyle(DiaryPress()).accessibilityHint(expanded ? "Свернуть подробности" : "Показать подробности")
    }
}

private extension View {
    func lessonCard() -> some View {
        padding(.horizontal, 15).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .background(DiaryPalette.surface, in: RoundedRectangle(cornerRadius: 19))
            .overlay { GlassRim(radius: 19) }
    }
}
struct WeekSelector: View {
    @Binding var day: Int
    @Environment(\.diaryQuietMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var indicator

    var body: some View {
        let monday = SchoolCalendar.monday(day)
        let today = SchoolCalendar.day()
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                arrow("chevron.left", label: "Предыдущая неделя", target: day - 7)
                Button { choose(today) } label: {
                    Text(SchoolCalendar.title(monday, pattern: "d MMM") + " – " + SchoolCalendar.title(monday + 6, pattern: "d MMM"))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(DiaryPress())
                .accessibilityHint("Перейти к сегодняшнему дню")
                arrow("chevron.right", label: "Следующая неделя", target: day + 7)
            }
            if typeSize.isAccessibilitySize {
                ScrollView(.horizontal) {
                    HStack(spacing: 5) { days(monday, today: today, minimumWidth: 56) }
                }
            } else {
                HStack(spacing: 5) { days(monday, today: today, minimumWidth: 0) }
            }
        }
        .diaryCard(radius: 25, fill: DiaryPalette.container)
    }

    private func arrow(_ icon: String, label: String, target: Int) -> some View {
        Button { choose(target) } label: {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(DiaryPalette.highest, in: Circle())
        }
        .buttonStyle(DiaryPress(radius: 22))
        .accessibilityLabel(label)
    }

    private func days(_ monday: Int, today: Int, minimumWidth: CGFloat) -> some View {
        ForEach(monday...(monday + 6), id: \.self) { date in
            let selected = day == date
            Button { choose(date) } label: {
                VStack(spacing: 3) {
                    Text(SchoolCalendar.title(date, pattern: "EE").capitalizedFirst)
                        .font(.caption2.weight(.semibold))
                    Text(SchoolCalendar.title(date, pattern: "d"))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                    Circle()
                        .fill(selected ? Color.black : DiaryPalette.signal)
                        .frame(width: 3, height: 3)
                        .opacity(date == today ? 1 : 0)
                }
                .foregroundStyle(selected ? Color.black : DiaryPalette.secondary)
                .padding(.vertical, 7)
                .frame(minWidth: minimumWidth, maxWidth: .infinity, minHeight: 48)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 13)
                            .fill(DiaryPalette.primary)
                            .matchedGeometryEffect(id: "date", in: indicator)
                    } else {
                        RoundedRectangle(cornerRadius: 13).fill(DiaryPalette.surface)
                    }
                }
            }
            .buttonStyle(DiaryPress(radius: 13))
            .accessibilityLabel(SchoolCalendar.title(date, pattern: "EEEE, d MMMM"))
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    private func choose(_ date: Int) {
        guard date != day else { return }
        DiaryMotion.change(reduceMotion) { day = date }
    }
}

struct LessonMeta: View {
    var text: String
    var body: some View { Text(text).font(.subheadline).foregroundStyle(DiaryPalette.secondary) }
}

struct EmptyRow: View {
    var text: String
    var icon: String
    var body: some View {
        Label(text, systemImage: icon).foregroundStyle(.secondary).diaryCard()
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension Button where Label == SwiftUI.Label<Text, Image> {
    init(_ title: String, diaryIcon: String, action: @escaping () -> Void) {
        self.init(action: action) { SwiftUI.Label(title, systemImage: diaryIcon) }
    }
}
