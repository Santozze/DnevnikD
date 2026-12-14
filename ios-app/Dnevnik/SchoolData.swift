import Foundation

struct SchoolPermissionRequired: Error {
    var studentID: String
}

extension SchoolAPI {
    func syncRegional(today: Int) async throws -> (SchoolSnapshot, [SchoolHomework]) {
        let (school, profileID, student, guid) = try await regionalProfile()
        let marks = try await call("/api/family/web/v1/subject_marks", query: ["student_id": student], profile: profileID)
        let (grades, periods) = try Self.regionalMarks(marks, today: today)
        let homework = try await call("/api/family/web/v1/homeworks", query: [
            "student_id": student, "from": SchoolCalendar.iso(today - 7), "to": SchoolCalendar.iso(today + 21)
        ], profile: profileID)
        let tasks = try HTTP.rows(homework, keys: ["payload"]).compactMap { row -> SchoolHomework? in
            guard let due = SchoolCalendar.parse(row.text("date")) else { return nil }
            let materials = row.rows("materials").compactMap { material in
                Material(material.text("title"), material.rows("urls").first?.text("url") ?? "")
            }
            return SchoolHomework(id: row.text("homework_entry_id", "homework_id"), subject: row.text("subject_name").or("Предмет"),
                                  text: row.text("description", "homework"), due: due,
                                  done: row.flag("is_done"), materials: materials)
        }
        let days = Self.scheduleDays(today)
        let lessons = try await regionalSchedule(days: days, profileID: profileID, student: student, guid: guid)
        return (SchoolSnapshot(profile: school, marks: grades, periods: periods, lessons: lessons,
                               coveredDays: Set(days), updated: .now), tasks)
    }

    private func regionalProfile() async throws -> (SchoolProfile, String, String, String) {
        let claims = HTTP.jwt(session.access)
        var profileID = session.profileID
        if profileID.isEmpty,
           let acl = try? await call("/api/ej/acl/v1/mod-acl/users/profile_info"),
           let profiles = try? HTTP.rows(acl, keys: ["profiles"]) {
            profileID = (profiles.first { $0.text("type").lowercased().contains("student") } ?? profiles.first)?.text("id") ?? ""
        }
        profileID = profileID.or(claims.text("prf"))
        let response = (try? await call("/api/family/mobile/v1/profile", profile: profileID, mobile: true)) as? JSON ?? [:]
        let profile: JSON
        if response["children"] != nil || response["profile"] != nil { profile = response }
        else { profile = try await call("/api/family/web/v1/profile", profile: profileID) as? JSON ?? [:] }
        let owner = profile.object("profile")
        let pupil = profile.rows("children").first ?? owner
        profileID = owner.text("id").or(profileID)
        let student = pupil.text("id").or(profileID)
        guard !student.isEmpty else { throw DiaryError.message("В профиле отсутствует идентификатор ученика.") }
        let school = SchoolProfile(name: [pupil.text("first_name"), pupil.text("last_name")].joined(separator: " ").clean,
                                   className: pupil.text("class_name"), school: pupil.object("school").text("short_name", "name"))
        return (school, profileID, student, pupil.text("contingent_guid").or(claims.text("msh", "person_id", "contingent_guid", "person_guid")))
    }

    private func regionalSchedule(days: ClosedRange<Int>, profileID: String, student: String, guid: String) async throws -> [TimedLesson] {
        var lessons: [TimedLesson]?
        if !guid.isEmpty {
            do {
                let events = try await call("/api/eventcalendar/v1/api/events", query: [
                    "person_ids": guid, "begin_date": SchoolCalendar.iso(days.lowerBound), "end_date": SchoolCalendar.iso(days.upperBound),
                    "expand": "homework,marks", "source_types": "PLAN,AE,EC,EVENTS,AFISHA,ORGANIZER,OLYMPIAD,PROF"
                ], profile: profileID, student: student, calendar: true)
                lessons = try HTTP.rows(events, keys: ["response"]).enumerated().compactMap { index, event in
                    guard let day = SchoolCalendar.parse(event.text("start_at")) else { return nil }
                    return Self.timed(event, index: index, day: day)
                }
            } catch DiaryError.http(401) { throw DiaryError.http(401) }
            catch DiaryError.http(403) { throw DiaryError.http(403) }
            catch { lessons = nil }
        }
        if lessons == nil {
            var fallback: [TimedLesson] = []
            for day in days where SchoolCalendar.weekday(day) != 7 {
                let value = try await call("/api/family/web/v1/schedule",
                    query: ["student_id": student, "date": SchoolCalendar.iso(day)], profile: profileID)
                let events = try HTTP.rows(value, keys: ["activities"])
                fallback += events.enumerated().compactMap { Self.timed($0.element, index: $0.offset, day: day) }
            }
            lessons = fallback
        }
        return lessons ?? []
    }

    private static func timed(_ row: JSON, index: Int, day: Int) -> TimedLesson? {
        guard let start = SchoolCalendar.minutes(row.text("start_at", "begin_time")),
              let end = SchoolCalendar.minutes(row.text("finish_at", "end_time")) else { return nil }
        let lesson = row.object("lesson")
        let subject = row.text("subject_name").or(lesson.text("subject_name"))
        let rawTeacher = row.object("teacher").isEmpty ? lesson.object("teacher") : row.object("teacher")
        let source = row.text("source")
        return TimedLesson(id: "\(day)-\(index)-\(row.text("id"))", date: day, subject: subject.or(row.text("title").or("Урок")),
                           start: start, end: end, room: row.text("room_number", "room_name"),
                           teacher: teacher(rawTeacher), cancelled: row.flag("cancelled") || lesson.flag("is_cancelled"),
                           replaced: row.flag("replaced"), event: subject.isEmpty || !["PLAN", "AE", "EC", ""].contains(source),
                           homework: (row.object("homework")["descriptions"] as? [String] ?? []).joined(separator: "\n"),
                           marks: row.rows("marks").map { $0.text("value") }.filter { !$0.isEmpty })
    }

    private static func teacher(_ row: JSON) -> String {
        row.text("full_name", "name").or([row.text("last_name", "lastname"), row.text("first_name", "firstname"),
                                        row.text("middle_name", "patronymic")].filter { !$0.isEmpty }.joined(separator: " "))
    }

    private static func regionalMarks(_ raw: Any, today: Int) throws -> ([Mark], [String: MarkPeriod]) {
        var marks: [Mark] = []
        var summaries: [String: MarkPeriod] = [:]
        for subject in try HTTP.rows(raw, keys: ["payload"]) {
            let name = subject.text("subject_name").or("Предмет")
            let periods = subject.rows("periods")
            let current = periods.lastIndex {
                ($0.text("start").isEmpty ? Int.max : (SchoolCalendar.parse($0.text("start")) ?? Int.max)) <= today &&
                today <= (SchoolCalendar.parse($0.text("end")) ?? Int.min)
            } ?? periods.indices.last
            var summary = MarkPeriod(yearMark: subject.text("year_mark"), average: subject.text("average"), currentMarkIDs: [])
            for (index, period) in periods.enumerated() {
                let title = period.text("title")
                let active = index == current
                if active { summary.title = title; summary.periodMark = period.text("value") }
                for (offset, row) in period.rows("marks").enumerated() {
                    let value = row.text("value")
                    guard !value.isEmpty else { continue }
                    let mark = Mark(id: "mesh|\(name)|\(index)|\(row.text("id", "mark_id").or(String(offset)))|\(row.text("date"))|\(value)",
                                    subject: name, value: value, weight: weight(row.text("weight")),
                                    date: SchoolCalendar.parse(row.text("date")) ?? today, form: row.text("control_form_name"),
                                    comment: row.text("comment"), period: title, exam: row.flag("is_exam"))
                    marks.append(mark)
                    if active { summary.currentMarkIDs?.append(mark.id) }
                }
            }
            summaries[name] = summary
        }
        return (marks, summaries)
    }

    func syncESIA(today: Int) async throws -> (SchoolSnapshot, [SchoolHomework]) {
        let pupil = try await esiaProfile()
        let student = pupil.text("student_id")
        if !pupil.flag("permission_mark", default: true) { throw SchoolPermissionRequired(studentID: student) }
        if pupil.text("mdm_id").isEmpty && !pupil.text("student_region").isEmpty {
            for _ in 0..<8 {
                let answer = try await call("/api/myschool/v1/datamart/welcome", body: [
                    "student_id": student, "region": pupil.text("student_region"), "student_type": "school"
                ], allowPending: true)
                if !(answer is NSNull) { break }
                try await Task.sleep(nanoseconds: 2_500_000_000)
            }
        }
        let dateParts = SchoolCalendar.local.dateComponents([.year, .month], from: SchoolCalendar.date(today))
        let defaultYear = (dateParts.year ?? 2026) - ((dateParts.month ?? 9) < 9 ? 1 : 0)
        let yearData = (try? await call("/api/myschool/v1/current_year")) as? JSON ?? [:]
        let reportedYear = Int(yearData.text("current_year")) ?? defaultYear
        let year = (2000...2200).contains(reportedYear) && abs(reportedYear - defaultYear) <= 1 ? reportedYear : defaultYear
        let start = SchoolCalendar.parse("\(year)-09-01") ?? today
        let days = Self.scheduleDays(today)
        var requests = [("student_classes", String(year)), ("student_pmarks", String(year)), ("student_ymarks", String(year))]
        requests += Self.weeks(min(start, today), max(today, days.upperBound)).map { ("student_marks", $0) }
        requests += Self.weeks(min(today - 7, days.lowerBound), max(today + 21, days.upperBound)).map { ("student_homeworks_materials", $0) }
        requests += Self.weeks(days.lowerBound, days.upperBound).map { ("student_lessons", $0) }
        let data = try await datamart(student: student, requests: requests)
        let pupilClass = data["student_classes"]?.last ?? [:]
        let name = [pupil.text("student_first_name"), pupil.text("student_last_name")].joined(separator: " ").clean
        let className = pupilClass.text("class_num") + pupilClass.text("class_letter")
        let profile = SchoolProfile(name: name, className: className.isEmpty ? "" : className + " класс", school: pupil.text("school_name"))
        let allTasks = data["student_homeworks_materials"] ?? []
        let (grades, summaries) = Self.esiaMarks(data, periods: pupilClass.rows("periods"), student: student, today: today)
        let tasks = allTasks.compactMap { row -> SchoolHomework? in
            guard let due = SchoolCalendar.parse(row.text("plan_ready_date")), (today - 7...today + 21).contains(due) else { return nil }
            let materials = row.rows("materials").compactMap { Material($0.text("name"), $0.text("link")) }
            let links = row.rows("additional_content").compactMap { Material($0.text("material_name"), $0.text("material_url")) }
            return SchoolHomework(id: row.text("homeworks_id"), subject: row.text("subject_name").or("Предмет"),
                                  text: row.text("description"), due: due, done: false, materials: materials + links)
        }
        let lessons = Self.esiaLessons(data: data, days: days, student: student)
        return (SchoolSnapshot(profile: profile, marks: grades, periods: summaries, lessons: lessons,
                               coveredDays: Set(days), updated: .now), tasks)
    }

    func schedule(weekOf day: Int) async throws -> [TimedLesson] {
        let start = SchoolCalendar.monday(day)
        let days = start...(start + 6)
        if session.region == .gosuslugi {
            let student = try await esiaProfile().text("student_id")
            let week = Self.weeks(start, start)[0]
            let data = try await datamart(student: student, requests: [
                ("student_lessons", week), ("student_homeworks_materials", week), ("student_marks", week)
            ])
            return Self.esiaLessons(data: data, days: days, student: student)
        }
        let (_, profileID, student, guid) = try await regionalProfile()
        return try await regionalSchedule(days: days, profileID: profileID, student: student, guid: guid)
    }

    private func esiaProfile() async throws -> JSON {
        let studentPath = "/api/myschool/v2/auth/student"
        var pupil: JSON?
        for role in ["STUDENT", "PARENT"] {
            do {
                pupil = try HTTP.rows(await call(studentPath, query: ["role": role]), keys: ["students"]).first
                if pupil != nil { break }
            } catch DiaryError.http(401) { throw DiaryError.http(401) }
            catch DiaryError.http(403) { throw DiaryError.http(403) }
            catch where role == "STUDENT" { continue }
        }
        guard let pupil, !pupil.text("student_id").isEmpty else {
            throw DiaryError.message("На Госуслугах не найден профиль ученика.")
        }
        return pupil
    }

    private static func esiaLessons(data: [String: [JSON]], days: ClosedRange<Int>, student: String) -> [TimedLesson] {
        let allMarks = data["student_marks"] ?? []
        let allTasks = data["student_homeworks_materials"] ?? []
        let tasksByLesson = Dictionary(grouping: allTasks.filter { !$0.text("ready_lesson_id").isEmpty }) { $0.text("ready_lesson_id") }
        let marksByLesson = Dictionary(grouping: allMarks.filter { !$0.text("lesson_id").isEmpty }) { $0.text("lesson_id") }
        let lessons = (data["student_lessons"] ?? []).enumerated().compactMap { index, row -> TimedLesson? in
            let startText = row.text("start_datetime")
            guard let day = SchoolCalendar.parse(startText), days.contains(day),
                  let start = SchoolCalendar.minutes(startText), let end = SchoolCalendar.minutes(row.text("end_datetime")) else { return nil }
            let id = row.text("lesson_id")
            let location = [row.text("room"), row.flag("is_distant") ? "дистанционно" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
            let teacher = [row.text("firstname"), row.text("patronymic")].joined(separator: " ").clean.or(row.text("lastname"))
            return TimedLesson(id: "\(day)-\(index)-\(id)", date: day, subject: row.text("subject_name").or("Урок"), start: start,
                               end: end, room: location, teacher: teacher, cancelled: !row.flag("active", default: true),
                               homework: (tasksByLesson[id] ?? []).map { $0.text("description") }.joined(separator: "\n"),
                               marks: (marksByLesson[id] ?? []).map { Self.esiaValue($0, student: student) }.filter { !$0.isEmpty })
        }
        return lessons
    }

    private func datamart(student: String, requests: [(String, String)]) async throws -> [String: [JSON]] {
        var data: [String: [String: JSON]] = [:]
        var failures: [String] = []
        for offset in stride(from: 0, to: requests.count, by: 25) {
            let batch: [JSON] = requests[offset..<min(offset + 25, requests.count)].map {
                ["obj_type": $0.0, "student_id": student, "interval_id": $0.1, "hash": NSNull()]
            }
            var value: Any = NSNull()
            for attempt in 0..<12 {
                value = try await call("/api/myschool/v1/datamart", body: batch, allowPending: true)
                if !(value is NSNull) { break }
                if attempt < 11 { try await Task.sleep(nanoseconds: 2_500_000_000) }
            }
            if value is NSNull { throw DiaryError.message("«Моя школа» готовит данные. Обновите через минуту.") }
            for response in try HTTP.rows(value, keys: ["data"]) {
                let type = response.text("obj_type")
                if response.text("data_status").lowercased() == "error" {
                    failures.append(type)
                    continue
                }
                for (index, entry) in response.rows("data").enumerated() {
                    let id = entry.text("marks_id", "object_id", "homeworks_id")
                        .or(type == "student_lessons" ? entry.text("lesson_id") : "")
                        .or("\(response.text("interval_id"))|\(offset)|\(index)|\(entry.text("subject_name", "period_id"))")
                    if entry.text("obj_action").lowercased() == "delete" { data[type, default: [:]].removeValue(forKey: id) }
                    else { data[type, default: [:]][id] = entry }
                }
            }
        }
        if !failures.isEmpty && data.isEmpty { throw DiaryError.message("«Моя школа» не предоставила данные ученика.") }
        if failures.contains("student_lessons") && data["student_lessons"] == nil {
            throw DiaryError.message("«Моя школа» не предоставила расписание.")
        }
        return data.mapValues { rows in rows.sorted { $0.key < $1.key }.map(\.value) }
    }

    private static func esiaValue(_ row: JSON, student: String) -> String {
        let entries = row.rows("students_test")
        let test = entries.first { $0.text("student_id") == student } ?? entries.first
        return row.text("mark_value1").or(test?.text("mark_value1") ?? "").or(row.text("mark_value2"))
    }

    private static func esiaMarks(_ data: [String: [JSON]], periods: [JSON], student: String, today: Int) -> ([Mark], [String: MarkPeriod]) {
        let entries = data["student_marks"] ?? []
        func title(_ item: JSON) -> String {
            let suffix = item.text("period_id").split(separator: "-").last.map(String.init) ?? ""
            if suffix.range(of: "[А-Яа-яЁё]", options: .regularExpression) != nil { return suffix.clean }
            let number = item.text("period_num")
            let kind = item.text("period_type_code", "period_type_description", "period_type_descrioption", "period_type_value").lowercased()
            let names = [("quarter", "четверть"), ("четв", "четверть"), ("trimester", "триместр"), ("триместр", "триместр"),
                         ("semester", "полугодие"), ("half", "полугодие"), ("полуг", "полугодие"), ("modul", "модуль")]
            if let match = names.first(where: { kind.contains($0.0) }) { return (number + " " + match.1).clean }
            return ("Период " + number).clean
        }
        let counts = Dictionary(grouping: entries.filter { !esiaValue($0, student: student).isEmpty }) { $0.text("period_id") }
        let active = periods.filter {
            (SchoolCalendar.parse($0.text("period_start_date")) ?? Int.max) <= today &&
            today <= (SchoolCalendar.parse($0.text("period_end_date")) ?? Int.min)
        }.max { left, right in
            let a = counts[left.text("period_id"), default: []].count
            let b = counts[right.text("period_id"), default: []].count
            if a != b { return a < b }
            let lengthA = (SchoolCalendar.parse(left.text("period_end_date")) ?? 0) - (SchoolCalendar.parse(left.text("period_start_date")) ?? 0)
            let lengthB = (SchoolCalendar.parse(right.text("period_end_date")) ?? 0) - (SchoolCalendar.parse(right.text("period_start_date")) ?? 0)
            return lengthA < lengthB
        }
        let currentID = active?.text("period_id") ?? ""
        let currentTitle = active.map(title) ?? ""
        var result: [Mark] = []
        var summaries: [String: MarkPeriod] = [:]
        for (index, row) in entries.enumerated() {
            let value = esiaValue(row, student: student)
            guard !value.isEmpty else { continue }
            let subject = row.text("subject_name").or("Предмет")
            let periodID = row.text("period_id")
            let period = periods.first { $0.text("period_id") == periodID }.map(title) ?? ""
            let date = SchoolCalendar.parse(row.text("mark_date")) ?? today
            let id = row.text("marks_id", "object_id").or("\(subject)|\(date)|\(value)|\(index)")
            let mark = Mark(id: "epgu|\(id)", subject: subject, value: value, weight: weight(row.text("weight")), date: date,
                            form: row.text("work_name", "work_kind"), comment: row.text("comment"), period: period)
            result.append(mark)
            var summary = summaries[subject] ?? MarkPeriod(title: currentTitle, currentMarkIDs: [])
            if currentID.isEmpty || periodID.isEmpty || periodID == currentID { summary.currentMarkIDs?.append(mark.id) }
            summaries[subject] = summary
        }
        for row in (data["student_pmarks"] ?? []).flatMap({ $0.rows("periods") }) {
            let subject = row.text("subject_name")
            guard !subject.isEmpty, currentID.isEmpty || row.text("period_id") == currentID else { continue }
            summaries[subject, default: MarkPeriod(title: currentTitle, currentMarkIDs: [])].periodMark = row.text("fact")
        }
        for row in data["student_ymarks"] ?? [] {
            let subject = row.text("subject_name")
            guard !subject.isEmpty else { continue }
            summaries[subject, default: MarkPeriod(title: currentTitle, currentMarkIDs: [])].yearMark = row.text("final_fact", "fact")
        }
        return (result, summaries)
    }

    private static func scheduleDays(_ today: Int) -> ClosedRange<Int> {
        let monday = SchoolCalendar.monday(today)
        return (monday - 7)...(monday + 13)
    }

    private static func weeks(_ from: Int, _ to: Int) -> [String] {
        stride(from: SchoolCalendar.monday(from), through: to, by: 7).map { day in
            let date = SchoolCalendar.date(day)
            let year = SchoolCalendar.local.component(.yearForWeekOfYear, from: date)
            return String(format: "%02d%04d", SchoolCalendar.week(day), year)
        }
    }

    private static func weight(_ value: String) -> Int {
        let number = Double(value.replacingOccurrences(of: ",", with: ".")) ?? 1
        return number.isFinite ? Int(min(1000, max(1, number.rounded()))) : 1
    }
}
