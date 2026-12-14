import SwiftUI
import WidgetKit

private struct NextLessonEntry: TimelineEntry {
    var date: Date
    var lesson: WidgetLesson?
}

private struct NextLessonProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextLessonEntry {
        let start = Date.now.addingTimeInterval(15 * 60)
        return NextLessonEntry(date: .now, lesson: WidgetLesson(title: "Алгебра", date: start,
                                    end: start.addingTimeInterval(45 * 60), room: "214"))
    }

    func getSnapshot(in context: Context, completion: @escaping (NextLessonEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: .now, lessons: WidgetSnapshot.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextLessonEntry>) -> Void) {
        let now = Date.now
        let upcoming = WidgetSnapshot.read().filter { $0.end > now }.sorted { $0.date < $1.date }
        let changes = upcoming.prefix(25).flatMap { [$0.date, $0.end] }.filter { $0 > now }
        let points = ([now] + Array(Set(changes)).sorted())
        completion(Timeline(entries: points.map { entry(at: $0, lessons: upcoming) },
                            policy: .after(now.addingTimeInterval(60 * 60 * 5))))
    }

    private func entry(at date: Date, lessons: [WidgetLesson]) -> NextLessonEntry {
        NextLessonEntry(date: date, lesson: lessons.first { $0.end > date })
    }
}

private struct NextLessonCard: View {
    @Environment(\.widgetFamily) private var family
    var entry: NextLessonEntry
    private let surface = Color(red: 0.075, green: 0.078, blue: 0.085)
    private let signal = Color(red: 0.78, green: 0.97, blue: 0.58)

    var body: some View {
        if #available(iOSApplicationExtension 17.0, *) {
            content.containerBackground(surface, for: .widget)
        } else {
            content.padding(15).background(surface)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(entry.lesson.map { $0.date <= entry.date ? "Сейчас" : "Следующий урок" } ?? "Расписание",
                  systemImage: "bell")
                .font(.caption.weight(.medium))
                .foregroundStyle(entry.lesson.map { $0.date <= entry.date } == true ? signal : .white.opacity(0.65))
                .lineLimit(1)
            Spacer(minLength: 4)
            if let lesson = entry.lesson {
                Text(lesson.title).font(family == .systemSmall ? .headline : .title2.bold())
                    .lineLimit(2).minimumScaleFactor(0.75)
                if lesson.date > entry.date && Calendar.current.isDate(lesson.date, inSameDayAs: entry.date) {
                    Text(lesson.date, style: .timer).font(.subheadline.monospacedDigit())
                        .accessibilityLabel("До начала урока")
                } else {
                    Text(lesson.date, format: .dateTime.day().month(.abbreviated).hour().minute())
                        .font(.caption)
                }
                if !lesson.room.isEmpty {
                    Text("Каб. " + lesson.room).font(.caption).lineLimit(1).foregroundStyle(.white.opacity(0.65))
                }
            } else {
                Text("Нет уроков").font(.headline)
                Text("Открыть дневник").font(.caption2).foregroundStyle(.white.opacity(0.65))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .environment(\.locale, Locale(identifier: "ru_RU"))
        .widgetURL(WidgetSnapshot.openLessons)
    }
}

@main
struct NextLessonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextLesson", provider: NextLessonProvider()) { entry in NextLessonCard(entry: entry) }
            .configurationDisplayName("Следующий урок")
            .description("Текущий или ближайший урок и его кабинет.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
