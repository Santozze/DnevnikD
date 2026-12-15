import SwiftUI

struct AssistantScreen: View {
    @EnvironmentObject private var theme: DiaryAppearance
    @EnvironmentObject private var diary: DiaryStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var chat = AssistantStore.shared
    @State private var draft: String
    @State private var configuration = false
    @State private var clearing = false

    init(initialPrompt: String? = nil) {
        _draft = State(initialValue: initialPrompt ?? "")
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if chat.lines.isEmpty {
                            EmptyRow(text: "Спроси про расписание или попроси записать домашнее задание.", icon: "sparkles")
                            ForEach(["Что задано на завтра?", "Когда следующий урок?", "Поставь физику в среду третьим уроком"], id: \.self) { example in
                                Button(example) { draft = example }.buttonStyle(MaterialAction())
                            }
                        }
                        if chat.lines.isEmpty || chat.busy {
                            ZStack(alignment:.leading) {
                                FlowBackground(busy:chat.busy)
                                Text(chat.busy ? "Думаю…" : "Ассистент").font(.title2.bold()).padding()
                            }.frame(height:96).clipShape(RoundedRectangle(cornerRadius:20))
                        }
                        ForEach(chat.lines) { line in
                            VStack(alignment: .leading, spacing: 6) {
                                if line.role == "tool" {
                                    Label(line.text, systemImage: "checkmark.circle").font(.subheadline)
                                    if chat.undo[line.id] != nil {
                                        Button("Отменить") { chat.revert(line.id, store: diary) }.font(.caption)
                                    }
                                } else {
                                    Text(line.role == "user" ? "Вы" : "Ассистент").font(.caption).foregroundStyle(.secondary)
                                    Text(line.text).textSelection(.enabled)
                                }
                            }
                            .diaryCard(fill: line.role == "user" ? DiaryPalette.container : DiaryPalette.surface)
                            .padding(line.role == "user" ? .leading : .trailing, 24)
                            .id(line.id)
                        }
                        if chat.busy { ProgressView("Ассистент работает…").diaryCard().id("status") }
                        if let error = chat.error {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(error).foregroundStyle(DiaryPalette.warning)
                                if let last = chat.lastPrompt {
                                    Button("Повторить") { Task { await chat.send(last, store: diary, retry: true) } }
                                }
                            }
                            .diaryCard()
                            .id("status")
                        }
                    }
                    .frame(maxWidth: 680)
                    .padding(16)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: chat.lines.count) { _ in
                    if let id = chat.lines.last?.id { reader.scrollTo(id, anchor: .bottom) }
                }
                .onChange(of: chat.busy) { _ in reader.scrollTo("status", anchor: .bottom) }
            }
            HStack(alignment: .bottom, spacing: 12) {
                TextField("Спроси или поручи…", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .padding(10)
                    .background(DiaryPalette.highest, in: RoundedRectangle(cornerRadius: 16))
                Button(action: send) {
                    Image(systemName: "arrow.up")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.black)
                        .frame(width: 44, height: 44)
                        .background(theme.accent, in: RoundedRectangle(cornerRadius: 15))
                }
                .buttonStyle(DiaryPress(radius: 15))
                .opacity(draft.clean.isEmpty || chat.busy ? 0.42 : 1)
                .disabled(draft.clean.isEmpty || chat.busy)
                .accessibilityLabel("Отправить")
            }
            .padding(14)
            .background(DiaryPalette.container)
        }
        .diaryForm()
        .navigationTitle("Ассистент")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Настройки модели") { configuration = true }
                    Button("Очистить чат", role: .destructive) { clearing = true }.disabled(chat.busy)
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("Меню ассистента")
            }
        }
        .sheet(isPresented: $configuration) { NavigationStack { AssistantSettings() } }
        .confirmationDialog("Очистить чат?", isPresented: $clearing, titleVisibility: .visible) {
            Button("Очистить", role: .destructive) { chat.clear() }
        }
    }

    private func send() {
        let config = AssistantConfig()
        if config.key.isEmpty || config.model.isEmpty { configuration = true; return }
        let text = draft
        draft = ""
        Task { await chat.send(text, store: diary) }
    }
}

private struct AssistantSettings: View {
    @Environment(\.dismiss) private var dismiss
    @State private var config = AssistantConfig()
    @State private var models: [String] = []
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        Form {
            Section("OpenAI-совместимый API") {
                TextField("HTTPS-адрес API", text: $config.base)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Ключ API", text: $config.key).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Модель", text: $config.model).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Загрузить список моделей") { loadModels() }.disabled(loading || config.key.clean.isEmpty)
                if loading { ProgressView() }
                if !models.isEmpty {
                    Menu("Выбрать модель") {
                        ForEach(models, id: \.self) { model in Button(model) { config.model = model } }
                    }
                }
                if let error { Text(error).foregroundStyle(DiaryPalette.warning) }
            }
            Section {
                Button("Забыть ключ", role: .destructive) {
                    do {
                        try Secrets.set("assistant-key", nil)
                        config.key = ""
                        models = []
                    } catch { self.error = error.localizedDescription }
                }
            } footer: {
                Text("Ключ хранится в Keychain. Сообщения и данные, запрошенные моделью, отправляются провайдеру выбранного API.")
            }
        }
        .diaryForm()
        .navigationTitle("Модель")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            EditorButtons(save: {
                do { try config.save(); dismiss() }
                catch { self.error = error.localizedDescription }
            }, disabled: false)
        }
    }

    private func loadModels() {
        loading = true
        error = nil
        Task {
            defer { loading = false }
            do { models = try await config.models() }
            catch { self.error = error.localizedDescription }
        }
    }
}
