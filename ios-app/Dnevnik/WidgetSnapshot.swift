import Foundation
#if DNEVNIK_WIDGETS
import WidgetKit
#endif

struct WidgetLesson: Codable, Equatable {
    var title: String
    var date: Date
    var end: Date
    var room: String
}

enum WidgetSnapshot {
    static let openLessons = URL(string: "dnevnik-ios://lessons")!

    static var file: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "DnevnikWidgetGroup") as? String, !group.isEmpty else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("upcoming-lessons.json")
    }

    static func read() -> [WidgetLesson] {
        guard let file, let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([WidgetLesson].self, from: data)) ?? []
    }

    #if DNEVNIK_WIDGETS
    static func save(_ lessons: [WidgetLesson]) {
        guard let file, read() != lessons, let data = try? JSONEncoder().encode(lessons) else { return }
        do {
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            WidgetCenter.shared.reloadTimelines(ofKind: "NextLesson")
        } catch { return }
    }
    #endif
}
