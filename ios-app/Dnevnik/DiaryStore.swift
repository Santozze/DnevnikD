import Foundation
import Combine
import Security
import UserNotifications

enum Secrets {
    private static let service = "org.dnevnik.ios.local"

    private static func query(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: name]
    }

    static func get(_ name: String) -> Data? {
        var request = query(name)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    static func set(_ name: String, _ value: Data?) throws {
        let request = query(name)
        var status: OSStatus
        if let value {
            let attributes = [kSecValueData as String: value] as CFDictionary
            status = SecItemUpdate(request as CFDictionary, attributes)
            if status == errSecItemNotFound {
                var item = request
                item[kSecValueData as String] = value
                item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                status = SecItemAdd(item as CFDictionary, nil)
            }
        } else {
            status = SecItemDelete(request as CFDictionary)
        }
        guard status == errSecSuccess || (value == nil && status == errSecItemNotFound) else {
            throw DiaryError.message("Не удалось обновить Keychain (\(status)).")
        }
    }
}

struct PendingHomework: Codable {
    var id: String
    var subject: String
    var text: String
    var due: Int
    var done: Bool
    var materials: [Material]
}

enum MarkChangeType: String, Codable {
    case created
    case updated
    case deleted
    case restored
}

struct MarkChange: Codable, Identifiable {
    var id = UUID().uuidString
    var markID: String
    var type: MarkChangeType
    var changedAt = Int(Date.now.timeIntervalSince1970 * 1000)
    var before: Mark?
    var after: Mark?
}

enum MarkHistory {
    static func diff(before: [Mark], after: [Mark], changedAt: Int = Int(Date.now.timeIntervalSince1970 * 1000)) -> [MarkChange] {
        var oldByID: [String: Mark] = [:]
        var newByID: [String: Mark] = [:]
        before.forEach { oldByID[$0.id] = $0 }
        after.forEach { newByID[$0.id] = $0 }
        var changes: [MarkChange] = []
        for mark in before where newByID[mark.id] == nil {
            changes.append(MarkChange(markID: mark.id, type: .deleted, changedAt: changedAt, before: mark))
        }
        for mark in after {
            guard let previous = oldByID[mark.id] else {
                changes.append(MarkChange(markID: mark.id, type: .created, changedAt: changedAt, after: mark))
                continue
            }
            if previous != mark {
                changes.append(MarkChange(markID: mark.id, type: .updated, changedAt: changedAt, before: previous, after: mark))
            }
        }
        return changes
    }
}

struct DiaryState: Codable {
    var diary = Diary()
    var school = SchoolSnapshot()
    var pendingHomework: [PendingHomework] = []
    var schoolSchedule = false
    // Optional so existing diary-state.json files decode without migration.
    var markHistory: [MarkChange]? = nil
}

@MainActor
final class DiaryStore: ObservableObject {
    static let shared = DiaryStore()
    @Published private(set) var state = DiaryState()
    @Published private(set) var session: SchoolSession?
    @Published private(set) var syncing = false
    @Published var error: String?
    @Published var schoolError: String?
    @Published var openSchool = false
    @Published private(set) var permissionStudent: String?

    private let file: URL
    private var lastAttempt: Date?
    private var revision = 0

    private init() {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Dnevnik", isDirectory: true)
        file = folder.appendingPathComponent("diary-state.json")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) {
                state = try JSONDecoder().decode(DiaryState.self, from: Data(contentsOf: file))
            }
        } catch { self.error = "Не удалось открыть хранилище. " + error.localizedDescription }
        if let value = Secrets.get("school-session") {
            session = try? JSONDecoder().decode(SchoolSession.self, from: value)
        }
    }

    var diary: Diary { state.diary }
    var markHistory: [MarkChange] { state.markHistory ?? [] }
    var marks: [Mark] {
        let manual = (diary.manualMarks ?? []).map { value -> Mark in
            var mark = value
            mark.subject = state.school.periods.keys.first { $0.caseInsensitiveCompare(value.subject) == .orderedSame } ?? value.subject
            return mark
        }
        return state.school.marks + manual
    }

    var autoSync: Bool {
        get { UserDefaults.standard.object(forKey: "autoSync") as? Bool ?? true }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue, forKey: "autoSync")
        }
    }

    var notifications: Bool {
        get { UserDefaults.standard.bool(forKey: "gradeNotifications") }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue, forKey: "gradeNotifications")
        }
    }

    private func persist(_ next: DiaryState) throws {
        let encoded = try JSONEncoder().encode(next)
        try encoded.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        state = next
        publishWidget()
    }

    func publishWidget() {
        #if DNEVNIK_WIDGETS
        let today = SchoolCalendar.day()
        let lessons = (today...(today + 13)).flatMap { schedule($0) }.filter { !$0.event && !$0.cancelled }
        let moments = lessons.compactMap { lesson -> WidgetLesson? in
            let calendar = SchoolCalendar.local
            let base = SchoolCalendar.date(lesson.date)
            guard let start = calendar.date(bySettingHour: lesson.start / 60, minute: lesson.start % 60, second: 0, of: base),
                  let end = calendar.date(bySettingHour: lesson.end / 60, minute: lesson.end % 60, second: 0, of: base), end > start else { return nil }
            return WidgetLesson(title: lesson.subject, date: start, end: end, room: lesson.room)
        }
        WidgetSnapshot.save(moments.sorted { $0.date < $1.date })
        #endif
    }

    func edit(_ update: (inout Diary) -> Void) {
        var updated = state
        let previousMarks = state.diary.manualMarks ?? []
        update(&updated.diary)
        let currentMarks = updated.diary.manualMarks ?? []
        let detected = MarkHistory.diff(before: previousMarks, after: currentMarks)
        if !detected.isEmpty {
            let existing = updated.markHistory ?? []
            let changes = detected.map { change -> MarkChange in
                if change.type == .created,
                   existing.last(where: { $0.markID == change.markID })?.type == .deleted {
                    var restored = change
                    restored.type = .restored
                    return restored
                }
                return change
            }
            updated.markHistory = Array((existing + changes).suffix(500))
        }
        do { try persist(updated) }
        catch { self.error = "Не удалось сохранить дневник. " + error.localizedDescription }
    }

    func restoreMarkChange(_ changeID: String) -> Bool {
        guard let entry = markHistory.first(where: { $0.id == changeID && $0.type == .deleted }),
              let snapshot = entry.before else { return false }
        let current = diary.manualMarks ?? []
        guard !current.contains(where: { $0.id == snapshot.id }) else { return false }
        edit { value in
            var marks = value.manualMarks ?? []
            marks.append(snapshot)
            value.manualMarks = marks
        }
        return (diary.manualMarks ?? []).contains(where: { $0.id == snapshot.id })
    }

    func replaceDiary(_ diary: Diary) { edit { $0 = diary } }

    func applyCompletion(day: Int = SchoolCalendar.day()) {
        guard diary.homework.contains(where: { !$0.done && $0.due < day && $0.completionOverride == nil }) else { return }
        edit { diary in
            for index in diary.homework.indices where diary.homework[index].due < day && diary.homework[index].completionOverride == nil {
                diary.homework[index].done = true
            }
        }
    }

    func setDone(_ task: Homework) {
        edit { diary in
            guard let index = diary.homework.firstIndex(where: { $0.id == task.id }) else { return }
            diary.homework[index].done.toggle()
            diary.homework[index].completionOverride = diary.homework[index].done
        }
    }

    func removeHomework(_ task: Homework) {
        edit { diary in
            if let sourceID = task.sourceID { diary.hiddenSchoolHomework = (diary.hiddenSchoolHomework ?? []).union([sourceID]) }
            diary.homework.removeAll { $0.id == task.id }
        }
    }

    func schedule(_ date: Int) -> [TimedLesson] {
        guard state.schoolSchedule && state.school.coveredDays.contains(date) else { return diary.lessons(on: date) }
        return schoolSchedule(date)
    }

    func schoolSchedule(_ date: Int) -> [TimedLesson] {
        state.school.lessons.filter { $0.date == date }.sorted { $0.start < $1.start }
    }

    func saveSession(_ value: SchoolSession) throws {
        try Secrets.set("school-session", JSONEncoder().encode(value))
        session = value
    }

    func signIn(_ value: SchoolSession) async {
        do {
            if session != nil { try disconnect() }
            try saveSession(value)
            revision += 1
            _ = await sync(force: true)
        } catch { schoolError = error.localizedDescription }
    }

    func disconnect() throws {
        try Secrets.set("school-session", nil)
        revision += 1
        session = nil
        schoolError = nil
        permissionStudent = nil
        lastAttempt = nil
        var next = state
        next.school = SchoolSnapshot()
        next.schoolSchedule = false
        next.pendingHomework = []
        next.diary.homework.removeAll { $0.sourceID != nil }
        next.diary.hiddenSchoolHomework = nil
        try persist(next)
    }

    func setSchoolSchedule(_ enabled: Bool) {
        var next = state
        next.schoolSchedule = enabled
        do { try persist(next) }
        catch { self.error = error.localizedDescription }
    }

    func loadWeek(_ day: Int) async {
        let monday = SchoolCalendar.monday(day)
        let days = Set(monday...(monday + 6))
        guard let session, !syncing, !days.isSubset(of: state.school.coveredDays) else { return }
        syncing = true
        let currentRevision = revision
        let api = SchoolAPI(session: session)
        defer { syncing = false }
        do {
            let lessons = try await api.schedule(weekOf: day)
            try Task.checkCancellation()
            guard currentRevision == revision else { return }
            if session != api.session { try saveSession(api.session) }
            var next = state
            next.school.lessons.removeAll { days.contains($0.date) }
            next.school.lessons += lessons
            next.school.coveredDays.formUnion(days)
            trimSchoolWeeks(&next.school, preferred: monday)
            try persist(next)
            schoolError = nil
        } catch {
            if currentRevision == revision, !Task.isCancelled {
                if session != api.session { try? saveSession(api.session) }
                schoolError = error.localizedDescription
            }
        }
    }

    private func trimSchoolWeeks(_ snapshot: inout SchoolSnapshot, preferred: Int) {
        let weeks = Set(snapshot.coveredDays.map(SchoolCalendar.monday))
        let closest = Set(weeks.sorted { abs(preferred - $0) < abs(preferred - $1) }.prefix(6))
        snapshot.coveredDays = snapshot.coveredDays.filter { closest.contains(SchoolCalendar.monday($0)) }
        snapshot.lessons.removeAll { !snapshot.coveredDays.contains($0.date) }
    }

    private func mergeHomework(_ next: inout DiaryState) {
        let today = SchoolCalendar.day()
        let names = Set(next.school.lessons.filter { !$0.event }.map(\.subject)).union(next.school.periods.keys)
        for name in names.sorted() { _ = next.diary.ensureSubject(name) }
        for row in next.pendingHomework {
            if next.diary.hiddenSchoolHomework?.contains(row.id) == true { continue }
            let subject = next.diary.ensureSubject(row.subject)
            if let index = next.diary.homework.firstIndex(where: { $0.sourceID == row.id }) {
                var record = next.diary.homework[index]
                record.subjectId = subject
                record.text = row.text
                record.due = row.due
                record.materials = row.materials
                record.done = record.completionOverride ?? (row.done || row.due < today)
                next.diary.homework[index] = record
            } else {
                next.diary.homework.append(Homework(id: next.diary.nextID, subjectId: subject, text: row.text,
                    due: row.due, done: row.done || row.due < today, sourceID: row.id, materials: row.materials))
            }
        }
    }

    func applySchool() {
        var next = state
        next.schoolSchedule = true
        mergeHomework(&next)
        do { try persist(next) }
        catch { schoolError = error.localizedDescription }
    }

    func allowSchoolMarks() async {
        guard let session, let permissionStudent, !syncing else { return }
        let currentRevision = revision
        let api = SchoolAPI(session: session)
        syncing = true
        do {
            _ = try await api.call("/api/myschool/v1/auth/prn", body: ["student_id": permissionStudent, "prn_mark": true])
            guard currentRevision == revision else { syncing = false; return }
            if session != api.session { try saveSession(api.session) }
            self.permissionStudent = nil
            syncing = false
            _ = await sync(force: true)
        } catch {
            if currentRevision == revision { schoolError = error.localizedDescription }
            syncing = false
        }
    }

    func sync(force: Bool = false) async -> Bool {
        applyCompletion()
        publishWidget()
        guard let session, !syncing, force || autoSync else { return false }
        if !force, let lastAttempt, Date.now.timeIntervalSince(lastAttempt) < 30 * 60 { return false }
        syncing = true
        lastAttempt = .now
        if force { schoolError = nil }
        let currentRevision = revision
        let api = SchoolAPI(session: session)
        defer { syncing = false }
        do {
            let (snapshot, homework) = try await api.sync(today: SchoolCalendar.day())
            try Task.checkCancellation()
            guard currentRevision == revision else { return false }
            if session != api.session { try saveSession(api.session) }
            let previous = state.school
            var next = state
            next.school = snapshot
            if previous.profile == snapshot.profile {
                next.school.lessons += previous.lessons.filter { !snapshot.coveredDays.contains($0.date) }
                next.school.coveredDays.formUnion(previous.coveredDays)
                trimSchoolWeeks(&next.school, preferred: SchoolCalendar.monday(SchoolCalendar.day()))
            }
            next.pendingHomework = homework.filter { !$0.text.isEmpty || !$0.materials.isEmpty }.map {
                let key = $0.id.or("\($0.subject)|\($0.due)|\($0.text)")
                return PendingHomework(id: session.region.rawValue + "|" + key, subject: $0.subject,
                                       text: $0.text, due: $0.due, done: $0.done, materials: $0.materials)
            }
            if autoSync {
                next.schoolSchedule = true
                mergeHomework(&next)
            }
            try persist(next)
            schoolError = nil
            permissionStudent = nil
            let seen = Set(previous.marks.map(\.id))
            let fresh = snapshot.marks.filter { !seen.contains($0.id) && $0.date >= SchoolCalendar.day() - 3 }
            if notifications, previous.updated != nil, let mark = fresh.first {
                let content = UNMutableNotificationContent()
                content.title = "Новые оценки"
                content.body = fresh.count == 1 ? "\(mark.subject) · \(mark.value)" : "В дневнике новых оценок: \(fresh.count)"
                content.sound = .default
                try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
            }
            return previous.marks != snapshot.marks || previous.lessons != snapshot.lessons ||
                previous.profile != snapshot.profile || !homework.isEmpty
        } catch let error as SchoolPermissionRequired {
            if currentRevision == revision {
                if session != api.session { try? saveSession(api.session) }
                permissionStudent = error.studentID
                schoolError = "Для получения оценок требуется разрешение в «Моей школе»."
            }
            return false
        } catch is CancellationError {
            if currentRevision == revision { lastAttempt = nil }
            return false
        } catch {
            if currentRevision == revision {
                if session != api.session { try? saveSession(api.session) }
                schoolError = error.localizedDescription
            }
            return false
        }
    }
}
