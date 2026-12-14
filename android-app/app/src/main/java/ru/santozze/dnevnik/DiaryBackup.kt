package ru.santozze.dnevnik

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import ru.santozze.dnevnik.data.Lesson
import ru.santozze.dnevnik.data.ScheduleRules
import java.nio.charset.StandardCharsets
import java.time.LocalDate

data class BackupValidation(
    val valid: Boolean,
    val message: String
)

data class BackupImportResult(
    val success: Boolean,
    val message: String
)

/** Strict format validation before an import can touch the user's existing data. */
object DiaryBackupFormat {
    const val FORMAT = "dnevnik-backup"
    const val VERSION = 1

    fun validate(root: JSONObject): BackupValidation {
        if (root.optString("format") != FORMAT) return BackupValidation(false, "Это не резервная копия Dnevnik.")
        if (root.optInt("version", -1) != VERSION) return BackupValidation(false, "Версия резервной копии не поддерживается.")

        val homework = root.optJSONArray("homework") ?: return BackupValidation(false, "В копии отсутствует список домашних заданий.")
        val grades = root.optJSONArray("grades") ?: return BackupValidation(false, "В копии отсутствует список оценок.")
        val history = root.optJSONArray("gradeHistory") ?: JSONArray()
        val lessons = root.optJSONArray("lessons") ?: JSONArray()
        val scaleId = root.optString("gradeScale", GradeScale.FIVE.id)
        if (GradeScale.entries.none { it.id == scaleId }) return BackupValidation(false, "Неизвестная шкала оценивания.")

        val homeworkIds = mutableSetOf<String>()
        for (index in 0 until homework.length()) {
            val row = homework.optJSONObject(index) ?: return BackupValidation(false, "Повреждена запись домашнего задания №${index + 1}.")
            val id = row.optString("id")
            val subject = row.optString("subject")
            val due = row.optString("due")
            if (id.isBlank() || !homeworkIds.add(id) || subject.isBlank() ||
                runCatching { LocalDate.parse(due) }.isFailure) {
                return BackupValidation(false, "Некорректная запись домашнего задания №${index + 1}.")
            }
            val attachments = row.optJSONArray("attachments")
            if (attachments != null && (0 until attachments.length()).any { attachments.optString(it).isBlank() }) {
                return BackupValidation(false, "Некорректное вложение в задании «$subject».")
            }
        }

        val gradeIds = mutableSetOf<String>()
        for (index in 0 until grades.length()) {
            val row = grades.optJSONObject(index) ?: return BackupValidation(false, "Повреждена запись оценки №${index + 1}.")
            val id = row.optString("id")
            val subject = row.optString("subject")
            val date = row.optString("date")
            val gradeScaleId = row.optString("scaleId", scaleId)
            val weight = row.optInt("weight", 1)
            if (id.isBlank() || !gradeIds.add(id) || subject.isBlank() ||
                runCatching { LocalDate.parse(date) }.isFailure ||
                weight !in 1..4 ||
                GradeScale.fromId(gradeScaleId).parse(row.optString("value")) == null) {
                return BackupValidation(false, "Некорректная запись оценки №${index + 1}.")
            }
        }

        for (index in 0 until history.length()) {
            val row = history.optJSONObject(index) ?: return BackupValidation(false, "Повреждена запись истории оценок №${index + 1}.")
            val type = runCatching { GradeChangeType.valueOf(row.optString("type")) }.getOrNull()
                ?: return BackupValidation(false, "Неизвестный тип события в истории оценок.")
            val gradeId = row.optString("gradeId")
            if (gradeId.isBlank()) return BackupValidation(false, "В истории оценок отсутствует идентификатор.")
            val before = row.optJSONObject("before")
            val after = row.optJSONObject("after")
            val validSnapshots = when (type) {
                GradeChangeType.CREATED, GradeChangeType.RESTORED -> after != null
                GradeChangeType.UPDATED -> before != null && after != null
                GradeChangeType.DELETED -> before != null
            }
            if (!validSnapshots) return BackupValidation(false, "В истории оценок отсутствует снимок записи.")
        }

        val lessonIds = mutableSetOf<String>()
        val lessonSlots = mutableSetOf<String>()
        for (index in 0 until lessons.length()) {
            val row = lessons.optJSONObject(index) ?: return BackupValidation(false, "Повреждена запись расписания №${index + 1}.")
            val lesson = Lesson(
                id = row.optString("id"),
                weekday = row.optInt("weekday", 0),
                number = row.optInt("number", 0),
                subject = row.optString("subject"),
                start = row.optString("start"),
                end = row.optString("end"),
                room = row.optString("room"),
                teacher = row.optString("teacher"),
                colorHex = row.optLong("colorHex", 0xFF9BDCCB)
            )
            val slot = "${lesson.weekday}:${lesson.number}"
            if (!ScheduleRules.isValid(lesson) || !lessonIds.add(lesson.id) || !lessonSlots.add(slot)) {
                return BackupValidation(false, "Некорректный или дублирующийся урок в расписании.")
            }
        }

        return BackupValidation(true, "Резервная копия проверена.")
    }
}

/**
 * JSON backup for the local offline stores.
 * Both stores are validated before writes. If the second preference commit fails,
 * the timetable preference is rolled back to its previous value.
 */
class DiaryBackupManager(context: Context) {
    private val appContext = context.applicationContext
    private val diaryPreferences = appContext.getSharedPreferences("dnevnik_local_v1", Context.MODE_PRIVATE)
    private val schedulePreferences = appContext.getSharedPreferences("dnevnik_schedule_v1", Context.MODE_PRIVATE)

    fun export(): ByteArray {
        val root = JSONObject()
            .put("format", DiaryBackupFormat.FORMAT)
            .put("version", DiaryBackupFormat.VERSION)
            .put("createdAt", System.currentTimeMillis())
            .put("homework", readArray(diaryPreferences.getString("homework", "[]")))
            .put("grades", readArray(diaryPreferences.getString("grades", "[]")))
            .put("gradeHistory", readArray(diaryPreferences.getString("gradeHistory", "[]")))
            .put("gradeScale", diaryPreferences.getString("gradeScale", GradeScale.FIVE.id) ?: GradeScale.FIVE.id)
            .put("lessons", readArray(schedulePreferences.getString("lessons", "[]")))
        return root.toString(2).toByteArray(StandardCharsets.UTF_8)
    }

    fun validate(data: ByteArray): BackupValidation {
        val root = runCatching { JSONObject(String(data, StandardCharsets.UTF_8)) }.getOrElse {
            return BackupValidation(false, "Файл не является корректным JSON.")
        }
        return DiaryBackupFormat.validate(root)
    }

    fun restore(data: ByteArray): BackupImportResult {
        val root = runCatching { JSONObject(String(data, StandardCharsets.UTF_8)) }.getOrElse {
            return BackupImportResult(false, "Файл не является корректным JSON.")
        }
        val validation = DiaryBackupFormat.validate(root)
        if (!validation.valid) return BackupImportResult(false, validation.message)

        val oldLessons = schedulePreferences.getString("lessons", "[]") ?: "[]"
        val newLessons = root.optJSONArray("lessons")?.toString() ?: "[]"
        val diaryEditor = diaryPreferences.edit()
            .putString("homework", root.getJSONArray("homework").toString())
            .putString("grades", root.getJSONArray("grades").toString())
            .putString("gradeHistory", root.optJSONArray("gradeHistory")?.toString() ?: "[]")
            .putString("gradeScale", root.optString("gradeScale", GradeScale.FIVE.id))

        if (!schedulePreferences.edit().putString("lessons", newLessons).commit()) {
            return BackupImportResult(false, "Не удалось записать расписание. Текущие данные дневника не изменены.")
        }
        if (!diaryEditor.commit()) {
            schedulePreferences.edit().putString("lessons", oldLessons).commit()
            return BackupImportResult(false, "Не удалось восстановить дневник. Расписание возвращено к предыдущему состоянию.")
        }
        return BackupImportResult(true, "Резервная копия успешно восстановлена.")
    }

    private fun readArray(raw: String?): JSONArray = runCatching {
        JSONArray(raw ?: "[]")
    }.getOrDefault(JSONArray())
}
