import Foundation

enum SchoolCalendar {
    static var utc: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    static var local: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        return calendar
    }

    static func day(_ date: Date = .now) -> Int {
        let parts = local.dateComponents([.year, .month, .day], from: date)
        return Int((utc.date(from: parts) ?? date).timeIntervalSince1970 / 86_400)
    }

    static func date(_ day: Int) -> Date {
        let utcDate = Date(timeIntervalSince1970: Double(day) * 86_400)
        return local.date(from: utc.dateComponents([.year, .month, .day], from: utcDate)) ?? utcDate
    }

    static func parse(_ value: String) -> Int? {
        let key = String(value.prefix(10))
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard key.count == 10, parts.count == 3, (1900...2200).contains(parts[0]),
              let date = utc.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        let day = Int(date.timeIntervalSince1970 / 86_400)
        return iso(day) == key ? day : nil
    }

    static func iso(_ day: Int) -> String {
        let parts = utc.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(day) * 86_400))
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func title(_ day: Int, pattern: String = "d MMMM") -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = pattern
        return formatter.string(from: date(day))
    }

    static func weekday(_ day: Int) -> Int { ((local.component(.weekday, from: date(day)) + 5) % 7) + 1 }
    static func monday(_ day: Int) -> Int { day - weekday(day) + 1 }
    static func week(_ day: Int) -> Int { local.component(.weekOfYear, from: date(day)) }
    static func parity(_ day: Int) -> Int { week(day).isMultiple(of: 2) ? 2 : 1 }

    static func time(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

    static func minutes(_ text: String) -> Int? {
        let candidate = text.count >= 16 ? String(text.dropFirst(11).prefix(5)) : String(text.prefix(5))
        let values = candidate.split(separator: ":").compactMap { Int($0) }
        guard values.count == 2, (0...23).contains(values[0]), (0...59).contains(values[1]) else { return nil }
        return values[0] * 60 + values[1]
    }
}

struct Subject: Codable, Identifiable, Equatable {
    var id: Int
    var name: String
    var short = ""
    var room = ""
    var teacher = ""
    var bring = ""
}

struct Bell: Codable, Identifiable, Equatable {
    var num: Int
    var start: Int
    var end: Int
    var id: Int { num }

    static let defaults = [(510, 555), (565, 610), (630, 675), (695, 740),
                           (750, 795), (805, 850), (860, 905), (915, 960)]
        .enumerated().map { Bell(num: $0.offset + 1, start: $0.element.0, end: $0.element.1) }
}

struct Lesson: Codable, Identifiable, Equatable {
    var id: Int
    var day: Int
    var num: Int
    var subjectId: Int
    var parity = 0
    var room = ""
}

struct Material: Codable, Hashable {
    var title: String
    var url: URL

    init?(_ title: String, _ url: String) {
        guard let link = URL(string: url), link.scheme == "https", link.host != nil else { return nil }
        self.title = title.isEmpty ? "Материал" : title
        self.url = link
    }
}

struct Homework: Codable, Identifiable, Equatable {
    var id: Int
    var subjectId: Int
    var text: String
    var due: Int
    var priority = 1
    var done = false
    var sourceID: String?
    var materials: [Material]?
    var completionOverride: Bool?
}

struct Note: Codable, Identifiable, Equatable {
    var id: Int
    var text: String
    var created = Int(Date.now.timeIntervalSince1970 * 1000)
}

struct Mark: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var subject: String
    var value: String
    var weight = 1
    var date: Int
    var form = ""
    var comment = ""
    var period = ""
    var manual = false
    var exam = false

    var number: Int? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first, let number = first.wholeNumberValue,
              (1...5).contains(number), trimmed.dropFirst().allSatisfy({ "+-− ".contains($0) }) else { return nil }
        return number
    }
}

struct MarkPeriod: Codable, Equatable {
    var title = ""
    var periodMark = ""
    var yearMark = ""
    var average = ""
    var currentMarkIDs: [String]?
}

struct TimedLesson: Codable, Identifiable, Equatable {
    var id: String
    var date: Int
    var subject: String
    var start: Int
    var end: Int
    var room = ""
    var teacher = ""
    var bring = ""
    var cancelled = false
    var replaced = false
    var event = false
    var homework = ""
    var marks: [String] = []
}

struct SchoolProfile: Codable, Equatable {
    var name: String
    var className = ""
    var school = ""
}

struct SchoolHomework {
    var id: String
    var subject: String
    var text: String
    var due: Int
    var done: Bool
    var materials: [Material]
}

struct SchoolSnapshot: Codable, Equatable {
    var profile: SchoolProfile?
    var marks: [Mark] = []
    var periods: [String: MarkPeriod] = [:]
    var lessons: [TimedLesson] = []
    var coveredDays: Set<Int> = []
    var updated: Date?
}

struct Diary: Codable, Equatable {
    var subjects: [Subject] = []
    var lessons: [Lesson] = []
    var bells = Bell.defaults
    var homework: [Homework] = []
    var notes: [Note] = []
    var useParity = false
    var manualMarks: [Mark]?
    var hiddenSchoolHomework: Set<String>?

    var nextID: Int {
        let largest = (subjects.map(\.id) + lessons.map(\.id) + homework.map(\.id) + notes.map(\.id)).max() ?? 0
        return max(0, largest) + 1
    }

    func subject(_ id: Int) -> Subject? { subjects.first { $0.id == id } }

    mutating func ensureSubject(_ name: String) -> Int {
        if let match = subjects.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            return match.id
        }
        let id = nextID
        subjects.append(Subject(id: id, name: name, short: String(name.prefix(6))))
        return id
    }

    mutating func putLesson(_ lesson: Lesson) {
        lessons.removeAll {
            $0.id == lesson.id || ($0.day == lesson.day && $0.num == lesson.num &&
                                   ($0.parity == lesson.parity || $0.parity == 0 || lesson.parity == 0))
        }
        lessons.append(lesson)
    }

    func lessons(on day: Int) -> [TimedLesson] {
        let weekday = SchoolCalendar.weekday(day)
        let parity = SchoolCalendar.parity(day)
        let matches = lessons.filter { $0.day == weekday && ($0.parity == 0 || !useParity || $0.parity == parity) }
        let slots = Dictionary(grouping: matches, by: \.num)
        return bells.compactMap { bell in
            guard let candidates = slots[bell.num],
                  let lesson = candidates.first(where: { $0.parity == parity }) ?? candidates.first,
                  let subject = subject(lesson.subjectId) else { return nil }
            return TimedLesson(id: "local-\(lesson.id)-\(day)", date: day, subject: subject.name,
                               start: bell.start, end: bell.end, room: lesson.room.or(subject.room),
                               teacher: subject.teacher, bring: subject.bring)
        }.sorted { $0.start < $1.start }
    }

    func homeworkDue(for subject: Int, after day: Int = SchoolCalendar.day()) -> Int {
        (1...14).map { day + $0 }.first { candidate in
            lessons.contains { $0.subjectId == subject && $0.day == SchoolCalendar.weekday(candidate) &&
                (!useParity || $0.parity == 0 || $0.parity == SchoolCalendar.parity(candidate)) }
        } ?? (day + 1)
    }

    static func example() -> Diary {
        var diary = Diary()
        for name in ["Алгебра", "Геометрия", "Русский язык", "Литература", "Физика", "Химия", "История",
                     "Английский", "Биология", "Информатика", "Физкультура", "Обществознание"] {
            _ = diary.ensureSubject(name)
        }
        let plan = [[3, 1, 5, 8, 7, 11], [1, 4, 6, 9, 10, 12], [2, 3, 1, 5, 8, 4],
                    [7, 1, 3, 6, 11, 2], [5, 8, 4, 1, 10, 12], [3, 2, 7, 9]]
        for (day, subjects) in plan.enumerated() {
            for (slot, subject) in subjects.enumerated() {
                diary.lessons.append(Lesson(id: diary.nextID, day: day + 1, num: slot + 1, subjectId: subject))
            }
        }
        let today = SchoolCalendar.day()
        let examples = [
            (1, "№ 214, 216, 219 (б)", 1, 2),
            (5, "Лабораторная № 4 — оформить вывод", 0, 1),
            (3, "Повторить правила постановки запятых", 2, 1),
            (4, "Подготовить анализ стихотворения", 2, 1),
            (8, "Записать новые слова", 3, 0),
            (9, "Подписать рисунок в тетради", 4, 1),
            (10, "Проверить программу на трёх примерах", 7, 0)
        ]
        for (subject, text, offset, priority) in examples {
            diary.homework.append(Homework(id: diary.nextID, subjectId: subject, text: text,
                                           due: today + offset, priority: priority))
        }
        diary.homework.append(Homework(id: diary.nextID, subjectId: 7, text: "Составить план параграфа",
                                       due: today - 1, done: true))
        let abbreviations = ["Алг", "Геом", "Рус", "Лит", "Физ", "Хим", "Ист", "Англ", "Био", "Инф", "Физ-ра", "Общ"]
        for index in diary.subjects.indices { diary.subjects[index].short = abbreviations[index] }
        diary.manualMarks = [
            Mark(subject: "Алгебра", value: "5", date: today-1, form: "Самостоятельная работа", manual: true),
            Mark(subject: "Алгебра", value: "4", date: today-4, manual: true),
            Mark(subject: "Литература", value: "5", date: today-1, form: "Устный ответ", manual: true),
            Mark(subject: "Физика", value: "4", date: today-2, form: "Лабораторная работа", manual: true)
        ]
        diary.notes.append(Note(id: diary.nextID, text: "На олимпиаду взять паспорт"))
        return diary
    }

    static func imported(_ data: Data) throws -> Diary {
        guard data.count <= 12_000_000, let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              ["subjects", "lessons", "bells", "homework", "notes"].allSatisfy({ root[$0] is [[String: Any]] }) else {
            throw DiaryError.message("Это не файл дневника")
        }
        var normalized = root
        normalized["useParity"] = root["useParity"] ?? false
        let defaults: [String: [String: Any]] = [
            "subjects": ["short": "", "room": "", "teacher": "", "bring": ""],
            "lessons": ["room": "", "parity": 0], "homework": ["priority": 1, "done": false]
        ]
        for (key, values) in defaults {
            let records = root[key] as? [[String: Any]] ?? []
            normalized[key] = records.map { values.merging($0) { _, value in value } }
        }
        let diary = try JSONDecoder().decode(Diary.self, from: JSONSerialization.data(withJSONObject: normalized))
        let ids = diary.subjects.map(\.id)
        let validIDs = Set(ids)
        guard [ids, diary.lessons.map(\.id), diary.homework.map(\.id), diary.notes.map(\.id)]
                .allSatisfy({ Set($0).count == $0.count && $0.allSatisfy { (1...9_000_000_000_000_000).contains($0) } }),
              Set(diary.bells.map(\.num)).count == diary.bells.count,
              diary.bells.allSatisfy({ (1...48).contains($0.num) && (0..<1440).contains($0.start) && ($0.start..<1440).contains($0.end) }),
              diary.lessons.allSatisfy({ (1...7).contains($0.day) && (1...48).contains($0.num) && (0...2).contains($0.parity) && validIDs.contains($0.subjectId) }),
              diary.homework.allSatisfy({ (-25_567...84_005).contains($0.due) && (0...2).contains($0.priority) }) else {
            throw DiaryError.message("В файле есть некорректные записи")
        }
        return diary
    }
}

enum DiaryError: LocalizedError {
    case message(String)
    case http(Int)
    var errorDescription: String? {
        switch self {
        case .message(let value): return value
        case .http(401), .http(403): return "Доступ отклонён. Проверьте сессию и войдите снова."
        case .http(404): return "Метод сервера недоступен (HTTP 404)."
        case .http(429): return "Слишком много запросов. Попробуйте позже."
        case .http(let code): return "Ошибка сервера (HTTP \(code))."
        }
    }
}

extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    func or(_ fallback: @autoclosure () -> String) -> String { isEmpty ? fallback() : self }
}

extension Array where Element: Identifiable {
    mutating func upsert(_ value: Element) {
        if let index = firstIndex(where: { $0.id == value.id }) { self[index] = value }
        else { append(value) }
    }
}
