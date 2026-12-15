import SwiftUI
import WebKit
import UserNotifications

struct SchoolScreen: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("schoolRegion") private var region = SchoolRegion.gosuslugi
    @State private var login: SchoolLogin?
    @State private var preparing = false
    @State private var disconnect = false
    @State private var tab = DiaryTab.marks
    @State private var day = SchoolCalendar.day()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                ZStack(alignment:.leading) {
                    FlowBackground(busy:preparing || store.syncing)
                    Text("Моя школа").font(.title2.bold()).padding()
                }.frame(height:100).clipShape(RoundedRectangle(cornerRadius:22))
                NavigationLink { CityProfile() } label: {
                    Label("Сетевой город · профиль",systemImage:"person.text.rectangle").diaryCard()
                }
                if let session = store.session {
                    connected(session)
                } else {
                    VStack(spacing: 0) {
                        ForEach(SchoolRegion.allCases) { option in
                            Button { region = option } label: {
                                HStack {
                                    Text(option.title).font(.subheadline.weight(.medium))
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 10)
                                    Image(systemName: region == option ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(region == option ? DiaryPalette.signal : DiaryPalette.secondary)
                                }
                                .padding(.horizontal, 10)
                                .frame(minHeight: 50)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(DiaryPress())
                            .accessibilityAddTraits(region == option ? .isSelected : [])
                        }
                    }
                    .diaryCard()
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Регион")
                    Button(region == .moscow ? "Войти в МЭШ" : "Войти через Госуслуги", action: prepareLogin)
                        .buttonStyle(MaterialAction(filled: true))
                        .disabled(preparing)
                    Link("Открыть официальный сайт", destination: region.website)
                        .font(.subheadline)
                }
                if preparing || store.syncing { ProgressView("Получение данных…") }
                if store.permissionStudent != nil {
                    Button("Разрешить доступ к оценкам") { Task { await store.allowSchoolMarks() } }
                        .buttonStyle(MaterialAction())
                        .disabled(store.syncing)
                }
                if let error = store.schoolError {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(DiaryPalette.warning).diaryCard()
                }
            }
            .padding(18)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .diaryForm()
        .navigationTitle("Моя школа")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
        .sheet(isPresented: Binding(get: { login != nil }, set: { if !$0 { login = nil } })) {
            if let login {
                NavigationStack {
                    SchoolWebLogin(login: login) { session in
                        self.login = nil
                        Task { await store.signIn(session) }
                    }
                }
            }
        }
        .confirmationDialog("Выйти из «Моей школы»?", isPresented: $disconnect, titleVisibility: .visible) {
            Button("Выйти", role: .destructive) {
                do { try store.disconnect() }
                catch { store.schoolError = error.localizedDescription }
            }
        } message: { Text("Скачанные школьные задания, оценки и расписание будут удалены с этого устройства.") }
    }

    private func connected(_ session: SchoolSession) -> some View {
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
                    Label("Перенести данные в EsyD", systemImage: "square.and.arrow.down")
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

    private var remoteHomework: some View {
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

    private func prepareLogin() {
        preparing = true
        store.schoolError = nil
        Task {
            defer { preparing = false }
            do { login = try await SchoolLogin.begin(region) }
            catch { store.schoolError = error.localizedDescription }
        }
    }
}

private struct SchoolWebLogin: View {
    @Environment(\.dismiss) private var dismiss
    let login: SchoolLogin
    let completed: (SchoolSession) -> Void
    @State private var error: String?
    @State private var processing = false
    @State private var reload = UUID()

    var body: some View {
        VStack(spacing: 0) {
            if processing { ProgressView("Получаю доступ к дневнику…").padding() }
            if let error { Text(error).font(.callout).foregroundStyle(DiaryPalette.warning).padding() }
            LoginWebView(login: login, onEvent: handle).id(reload)
        }
        .navigationTitle("Вход · " + login.region.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
            ToolbarItem(placement: .primaryAction) {
                Button("Повторить") { error = nil; reload = UUID() }.disabled(processing)
            }
        }
    }

    private func handle(_ event: LoginWebView.Event) {
        guard !processing else { return }
        switch event {
        case .failure(let message): error = message
        case .session(let session): completed(session)
        case .callback(let url):
            processing = true
            error = nil
            Task {
                defer { processing = false }
                do { completed(try await login.finish(url)) }
                catch { self.error = error.localizedDescription }
            }
        }
    }
}

private struct LoginWebView: UIViewRepresentable {
    enum Event {
        case failure(String)
        case session(SchoolSession)
        case callback(URL)
    }

    let login: SchoolLogin
    let onEvent: (Event) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(owner: self) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: login.url))
        context.coordinator.startPolling(webView)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) { context.coordinator.owner = self }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.stopPolling()
        uiView.stopLoading()
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var owner: LoginWebView
        private var done = false
        private var cookieTask: Task<Void, Never>?
        init(owner: LoginWebView) { self.owner = owner }

        func startPolling(_ webView: WKWebView) {
            guard owner.login.region != .gosuslugi else { return }
            cookieTask = Task { @MainActor [weak self, weak webView] in
                while !Task.isCancelled {
                    do { try await Task.sleep(nanoseconds: 1_500_000_000) }
                    catch { return }
                    guard let self, let webView, !self.done else { return }
                    self.checkCookies(webView)
                }
            }
        }

        func stopPolling() {
            cookieTask?.cancel()
            cookieTask = nil
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigation: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigation.request.url else { decisionHandler(.cancel); return }
            if owner.login.accepts(url), navigation.targetFrame?.isMainFrame != false {
                decisionHandler(.cancel)
                finish(.callback(url))
                return
            }
            guard url.scheme == "https", let host = url.host, owner.login.region.trusts(host), url.user == nil else {
                decisionHandler(.cancel)
                if navigation.targetFrame?.isMainFrame != false && !done {
                    owner.onEvent(.failure("Сайт предложил перейти на адрес вне портала входа."))
                }
                return
            }

            if owner.login.region != .gosuslugi && (host == "school.mos.ru" || host == "dnevnik.mos.ru" ||
                    host == "myschool.mosreg.ru" || host == "authedu.mosreg.ru"),
               navigation.targetFrame?.isMainFrame != false,
               let token = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "token" })?.value,
               HTTP.validToken(token) {
                decisionHandler(.cancel)
                finish(.session(SchoolSession(region: owner.login.region, access: token)))
                return
            }
            if navigation.targetFrame == nil {
                decisionHandler(.cancel)
                webView.load(navigation.request)
            } else { decisionHandler(.allow) }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { checkCookies(webView) }

        private func checkCookies(_ webView: WKWebView) {
            let region = owner.login.region
            guard region != .gosuslugi, !done else { return }
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                let permitted = region == .moscow ? ["school.mos.ru", "dnevnik.mos.ru", "mos.ru"] :
                    ["authedu.mosreg.ru", "myschool.mosreg.ru", "mosreg.ru"]
                let values = cookies.filter { permitted.contains($0.domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))) }
                let keys = ["aupd_token", "auth_token", "mes_session"]
                guard let token = values.first(where: { keys.contains($0.name) && HTTP.validToken($0.value) })?.value else { return }
                let refresh = values.first { ["refresh_token", "aupd_refresh_token", "mesh_refresh_token"].contains($0.name) }?.value ?? ""
                let profile = values.first { $0.name == "profile_id" }?.value ?? ""
                self?.finish(.session(SchoolSession(region: region, access: token, refresh: refresh, profileID: profile)))
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            guard !done, (error as NSError).code != NSURLErrorCancelled else { return }
            owner.onEvent(.failure("Не удалось открыть страницу входа. " + error.localizedDescription))
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            self.webView(webView, didFailProvisionalNavigation: navigation, withError: error)
        }

        private func finish(_ event: Event) {
            guard !done else { return }
            done = true
            stopPolling()
            owner.onEvent(event)
        }
    }
}

private struct CityProfile: View {
    @State private var region = CityAccount.directory.keys.sorted().first ?? ""
    @State private var query = ""
    @State private var results: [(String,String)] = []
    @State private var school = ""
    @State private var user = ""
    @State private var password = ""
    @State private var status = ""
    @State private var busy = false
    @State private var linked = false
    @State private var week = 0
    @State private var rows: [String] = []
    @State private var weekStatus = ""
    @State private var operation: Task<Void,Never>?
    @AppStorage("radial.class") private var grade = ""
    @AppStorage("radial.group") private var subgroup = ""
    private var server: String { CityAccount.directory[region] ?? "" }

    var body: some View {
        Form {
            Section("Сетевой город") {
                if busy { ProgressView() }
                if !status.isEmpty { Text(status) }
                if linked {
                    Text("Данные школы доступны для просмотра. Личные записи хранятся отдельно.").font(.caption)
                    Button("Обновить профиль") { verify() }
                } else if !busy {
                    Picker("Регион",selection:$region) {
                        ForEach(CityAccount.directory.keys.sorted(),id:\.self) { Text($0) }
                    }.onChange(of:region) { _ in reset() }
                    Text(server).font(.caption)
                    TextField("Название школы",text:$query).onChange(of:query) { _ in reset() }
                    Button("Найти школу") {
                        run {
                            results = try await CityAccount.schools(server:server,query:query)
                            if results.isEmpty { status = "Школы не найдены" }
                        }
                    }.disabled(query.clean.isEmpty)
                    if !results.isEmpty {
                        Picker("Школа",selection:$school) {
                            Text("Выбрать").tag("")
                            ForEach(results.indices,id:\.self) { i in Text(results[i].1).tag(results[i].0) }
                        }.onChange(of:school) { _ in password = "" }
                    }
                    if !school.isEmpty {
                        TextField("Школьный логин",text:$user).textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField("Пароль школы",text:$password)
                        Button("Привязать профиль") {
                            let secret = password
                            password = ""
                            run {
                                let account = try await CityAccount.login(server,school,user.clean,secret)
                                let name = try await account.profile()
                                try Task.checkCancellation()
                                try Secrets.set(CityAccount.key,JSONEncoder().encode(account))
                                status = name+" · "+account.server
                                linked = true
                            }
                        }.disabled(user.clean.isEmpty || password.isEmpty)
                    }
                }
                if !busy && CityAccount.saved() != nil {
                    Button("Отвязать на устройстве") {
                        run { try Secrets.set(CityAccount.key,nil); linked = false; user = ""; reset() }
                    }
                }
            }
            if linked {
                Section("Дневник школы") {
                    Picker("Неделя",selection:$week) {
                        Text("Прошлая").tag(-1)
                        Text("Текущая").tag(0)
                        Text("Следующая").tag(1)
                    }.pickerStyle(.segmented)
                    if !weekStatus.isEmpty { Text(weekStatus).font(.caption) }
                    ForEach(rows.indices,id:\.self) { i in Text(rows[i]).font(.subheadline) }
                }.task(id:week) {
                    rows = []
                    weekStatus = "Загружаем неделю…"
                    guard let account = CityAccount.saved() else { return }
                    do {
                        let result = try await account.timetable(week)
                        try Task.checkCancellation()
                        rows = result
                        weekStatus = rows.isEmpty ? "Нет уроков за эту неделю" : ""
                    } catch { if !Task.isCancelled { weekStatus = "Не удалось получить неделю. Обновите профиль." } }
                }
            }
            Section("Личные пометки на этом устройстве") {
                TextField("Класс",text:$grade)
                TextField("Подгруппа",text:$subgroup)
            }
        }.navigationTitle("Сетевой город").onAppear { verify() }
        .onDisappear { operation?.cancel(); password = "" }
    }
    private func reset() { results = []; school = ""; password = ""; status = "" }
    private func verify() {
        guard let account = CityAccount.saved() else { return }
        run {
            linked = false
            let name = try await account.profile()
            status = name+" · "+account.server
            linked = true
        }
    }
    private func run(_ action:@escaping @MainActor () async throws -> Void) {
        busy = true
        status = ""
        operation = Task { @MainActor in
            defer { busy = false }
            do { try await action() }
            catch { if !Task.isCancelled { status = error.localizedDescription } }
        }
    }
}
