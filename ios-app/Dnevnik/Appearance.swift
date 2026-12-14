import SwiftUI
import UIKit

enum SurfaceStyle: String, Codable, CaseIterable {
    case material = "Material 3", glass = "Стекло", matrix = "Матрица"
}

enum DiaryTypeface: String, Codable, CaseIterable {
    case rounded = "Округлый", mono = "Моно", serif = "С засечками", system = "Системный", pixel = "Minecraft-подобный (черновой)"
    var design: Font.Design {
        switch self {
        case .rounded: return .rounded
        case .mono: return .monospaced
        case .serif: return .serif
        case .system: return .default
        case .pixel: return .monospaced
        }
    }
}

enum FieldParticles: String, Codable, CaseIterable {
    case stars = "Звёзды", snow = "Снег", none = "Выкл."
}

struct AppearanceSettings: Codable {
    var surface = SurfaceStyle.material
    var typeface = DiaryTypeface.rounded
    var hue = 0.073
    var saturation = 0.44
    var customAccentHex: String? = nil
    var motionBlur: Bool? = nil
    var tintSurfaces = true
    var jelly = true
    var floating = true
    var economy = false
    var particles = FieldParticles.none
    var density = 0.55
    var speed = 1.0
    var navIcons = true
    var integratedAdd = false
}

final class DiaryAppearance: ObservableObject {
    private static let key = "diary.appearance.v1"
    @Published var settings: AppearanceSettings {
        didSet {
            if let data = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(data, forKey: Self.key) }
        }
    }
    init() {
        let saved = UserDefaults.standard.data(forKey: Self.key)
        settings = saved.flatMap { try? JSONDecoder().decode(AppearanceSettings.self, from: $0) } ?? AppearanceSettings()
    }
    var accent: Color {
        if let hex = settings.customAccentHex, let color = Color(hex: hex) { return color }
        return Color(hue: settings.hue, saturation: settings.saturation, brightness: 0.97)
    }
    var accentContainer: Color { accent.opacity(0.24) }
    var surface: Color { tone(settings.surface == .glass ? 0.24 : 0.18) }
    var raised: Color { tone(0.26) }
    var background: LinearGradient {
        let colors: [Color] = settings.surface == .glass && settings.tintSurfaces
            ? [Color(red: 0.19, green: 0.36, blue: 0.48), tone(0.13), Color(red: 0.24, green: 0.19, blue: 0.40), tone(0.09)]
            : [tone(0.11), tone(0.075)]
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    func tone(_ brightness: Double) -> Color {
        let sat = settings.tintSurfaces ? settings.saturation * 0.34 : 0
        return Color(hue: settings.surface == .matrix ? settings.hue : 0.71, saturation: settings.tintSurfaces ? max(0.23, sat) : 0, brightness: brightness)
    }
    func binding<T>(_ path: WritableKeyPath<AppearanceSettings, T>) -> Binding<T> {
        Binding(get: { self.settings[keyPath: path] }, set: { self.settings[keyPath: path] = $0 })
    }
}

private struct QuietMotionKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var diaryQuietMotion: Bool {
        get { self[QuietMotionKey.self] }
        set { self[QuietMotionKey.self] = newValue }
    }
}

struct DiaryAppearanceRoot: ViewModifier {
    @StateObject private var appearance = DiaryAppearance()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    func body(content: Content) -> some View {
        let design = appearance.settings.typeface.design
        return Group {
            if #available(iOS 16.1, *) { content.fontDesign(design) }
            else { content.font(.system(.body, design: design)) }
        }
        .environmentObject(appearance)
        .environment(\.diaryQuietMotion, reduceMotion || lowPower || appearance.settings.economy)
        .tint(appearance.accent)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

struct AppearanceScreen: View {
    @EnvironmentObject private var theme: DiaryAppearance
    @State private var help: String?
    private let swatches = [(0.073, "Персик"), (0.415, "Мята"), (0.77, "Сирень"), (0.55, "Лёд"), (0.095, "Песок"), (0.626, "Синий"), (0.956, "Роза")]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                preview
                group("Дизайн-система") {
                    DiarySegments(selection: theme.binding(\.surface), values: SurfaceStyle.allCases.map { ($0, $0 == .glass ? "Liquid Glass" : $0.rawValue) }, label: "Дизайн-система")
                    Toggle("Тонировать поверхности", isOn: theme.binding(\.tintSurfaces))
                }
                group("Акцент") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 43))], spacing: 6) {
                        ForEach(swatches, id: \.0) { hue, title in
                            Button {
                                theme.settings.hue = hue
                                theme.settings.customAccentHex = nil
                            } label: {
                                ZStack {
                                    Circle().fill(Color(hue: hue, saturation: theme.settings.saturation, brightness: 0.96))
                                    if abs(theme.settings.hue - hue) < 0.001 {
                                        Image(systemName: "checkmark").font(.headline.bold()).foregroundStyle(.black)
                                    }
                                }.frame(width: 38, height: 38).frame(minWidth: 44, minHeight: 44)
                            }.buttonStyle(DiaryPress(radius: 22)).accessibilityLabel(title)
                            .accessibilityAddTraits(abs(theme.settings.hue - hue) < 0.001 ? .isSelected : [])
                        }
                    }
                    ColorPicker("Свой акцентный цвет", selection: Binding(
                        get: { theme.accent },
                        set: { color in
                            let ui = UIColor(color)
                            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 1
                            ui.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
                            theme.settings.customAccentHex = String(format: "#%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255))
                        }
                    ), supportsOpacity: false)
                    slider("Насыщенность", Binding(get: { theme.settings.saturation }, set: { theme.settings.saturation = $0; theme.settings.customAccentHex = nil }), range: 0...0.68, value: "\(Int(theme.settings.saturation / 0.68 * 100))%")
                }
                group("Шрифт и навигация") {
                    Picker("Шрифт", selection: theme.binding(\.typeface)) {
                        ForEach(DiaryTypeface.allCases, id: \.self) { family in Text(family.rawValue).tag(family) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Toggle("Значки на вкладках", isOn: theme.binding(\.navIcons))
                    Toggle("Кнопка «+» внутри панели", isOn: theme.binding(\.integratedAdd))
                }
                group("Движение") {
                    Toggle("Плавное движение форм", isOn: theme.binding(\.floating))
                    Toggle("Motion blur при движении", isOn: Binding(get: { theme.settings.motionBlur ?? true }, set: { theme.settings.motionBlur = $0 }))
                    Toggle("Желейные кнопки", isOn: theme.binding(\.jelly))
                    HStack {
                        Toggle("Экономный режим", isOn: theme.binding(\.economy))
                        Button { help = "Фоновое движение и пружинные эффекты отключаются. Этот режим также включается при системном энергосбережении или уменьшении движения." } label: {
                            Image(systemName: "info.circle").frame(width: 44, height: 44)
                        }.accessibilityLabel("Об экономном режиме")
                    }
                    slider("Скорость движения", theme.binding(\.speed), range: 0.4...1.8, value: String(format: "%.1f×", theme.settings.speed))
                }
                group("Частицы на стене") {
                    DiarySegments(selection: theme.binding(\.particles), values: FieldParticles.allCases.map { ($0, $0.rawValue) }, label: "Тип частиц")
                    slider("Плотность", theme.binding(\.density), range: 0...1, value: "\(Int(theme.settings.density * 100))%")
                        .disabled(theme.settings.particles == .none)
                }
            }.padding(16).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Оформление")
        .alert("Экономный режим", isPresented: Binding(get: { help != nil }, set: { if !$0 { help = nil } })) {
            Button("Понятно") { help = nil }
        } message: { Text(help ?? "") }
    }

    private var preview: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle().fill(theme.accentContainer)
                Image(systemName: "circle.hexagongrid.fill").font(.system(size: 30)).foregroundStyle(theme.accent)
            }.frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 6) {
                Text("EsyD").font(.system(.title, design: theme.settings.typeface.design).bold())
                Text((theme.settings.surface == .glass ? "Liquid Glass" : theme.settings.surface.rawValue) + " · " + theme.settings.typeface.rawValue)
                    .font(.subheadline).foregroundStyle(DiaryPalette.secondary)
            }
        }.diaryCard(radius: 26)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(title).font(.headline).foregroundStyle(theme.accent)
            content()
        }.diaryCard(radius: 20)
    }
    private func slider(_ label: String, _ amount: Binding<Double>, range: ClosedRange<Double>, value: String) -> some View {
        VStack(spacing: 2) {
            HStack { Text(label); Spacer(); Text(value).monospacedDigit().foregroundStyle(DiaryPalette.secondary) }
            Slider(value: amount, in: range).accessibilityLabel(label)
        }.font(.subheadline)
    }
}

struct DiaryBadges: View {
    @EnvironmentObject private var store: DiaryStore
    @EnvironmentObject private var theme: DiaryAppearance
    @State private var earnedOnly = false

    private struct Badge: Identifiable {
        let title: String
        let symbol: String
        let condition: String
        let count: Int
        let target: Int
        var id: String { title }
        var earned: Bool { count >= target }
    }

    var body: some View {
        let diary = store.diary
        let plannedDays = Set(diary.lessons.map(\.day)).union(store.state.school.lessons.filter { !$0.event && !$0.cancelled }.map { SchoolCalendar.weekday($0.date) })
        let badges = [
            Badge(title: "Первый шаг", symbol: "checkmark.seal", condition: "Одно выполненное задание", count: diary.homework.filter(\.done).count, target: 1),
            Badge(title: "Ритм недели", symbol: "calendar", condition: "Уроки в пяти днях недели", count: plannedDays.count, target: 5),
            Badge(title: "Блокнот", symbol: "book.closed", condition: "Три заметки в дневнике", count: diary.notes.count, target: 3),
            Badge(title: "Созвездие", symbol: "sparkles", condition: "Пять выполненных заданий", count: diary.homework.filter(\.done).count, target: 5)
        ]
        let visible = badges.filter { !earnedOnly || $0.earned }
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                DiarySegments(selection: $earnedOnly, values: [(false, "Все значки"), (true, "Получены")], label: "Значки дневника")
                if visible.isEmpty { Text("Здесь появится значок за первое выполненное задание.").diaryCard() }
                ForEach(visible) { badge in
                    HStack(spacing: 12) {
                        Image(systemName: badge.symbol).font(.title2)
                            .foregroundStyle(badge.earned ? theme.accent : DiaryPalette.secondary)
                            .frame(width: 50, height: 50)
                            .background(badge.earned ? theme.accentContainer : theme.raised, in: RoundedRectangle(cornerRadius: 16))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(badge.title).font(.headline)
                            Text(badge.condition).font(.caption).foregroundStyle(DiaryPalette.secondary)
                        }
                        Spacer(minLength: 3)
                        if badge.earned {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.accent).accessibilityLabel("Получен")
                        } else {
                            Text("\(badge.count)/\(badge.target)").font(.caption.monospacedDigit())
                        }
                    }.diaryCard()
                }
            }.padding(16).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.background(theme.background.ignoresSafeArea()).navigationTitle("Значки дневника")
    }
}

private extension Color {
    init?(hex: String) {
        let value = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard value.count == 6, let number = UInt64(value, radix: 16) else { return nil }
        self.init(.sRGB, red: Double((number >> 16) & 0xFF) / 255, green: Double((number >> 8) & 0xFF) / 255, blue: Double(number & 0xFF) / 255, opacity: 1)
    }
}
