package ru.santozze.dnevnik.data

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.UUID

data class Lesson(
    val number: Int,
    val subject: String,
    val start: String,
    val end: String,
    val room: String,
    val colorHex: Long,
    val weekday: Int = 1,
    val teacher: String = "",
    val id: String = UUID.randomUUID().toString()
)

data class UpcomingLesson(
    val lesson: Lesson,
    val daysUntil: Int,
    val following: Lesson?
) {
    val isTomorrow: Boolean get() = daysUntil == 1
}

object ScheduleRules {
    fun parseTime(value: String): Int? {
        val parts = value.trim().split(":")
        if (parts.size != 2) return null
        val hour = parts[0].toIntOrNull() ?: return null
        val minute = parts[1].toIntOrNull() ?: return null
        if (hour !in 0..23 || minute !in 0..59) return null
        return hour * 60 + minute
    }

    fun isValid(lesson: Lesson): Boolean {
        val start = parseTime(lesson.start) ?: return false
        val end = parseTime(lesson.end) ?: return false
        return lesson.id.isNotBlank() &&
            lesson.weekday in 1..7 &&
            lesson.number in 1..20 &&
            lesson.subject.isNotBlank() &&
            end > start
    }

    fun normalize(lessons: List<Lesson>): List<Lesson> =
        lessons.filter(::isValid)
            .distinctBy { it.id }
            .sortedWith(compareBy<Lesson> { it.weekday }.thenBy { it.number }.thenBy { it.start })

    fun forWeekday(lessons: List<Lesson>, weekday: Int): List<Lesson> =
        normalize(lessons).filter { it.weekday == weekday }

    fun upcoming(lessons: List<Lesson>, now: LocalDateTime = LocalDateTime.now()): UpcomingLesson? {
        val normalized = normalize(lessons)
        if (normalized.isEmpty()) return null
        val today = now.dayOfWeek.value
        val minuteNow = now.hour * 60 + now.minute

        for (offset in 0..7) {
            val weekday = ((today - 1 + offset) % 7) + 1
            val dayLessons = normalized.filter { it.weekday == weekday }
            val index = dayLessons.indexOfFirst { lesson ->
                val start = parseTime(lesson.start) ?: return@indexOfFirst false
                offset > 0 || start >= minuteNow
            }
            if (index >= 0) {
                return UpcomingLesson(
                    lesson = dayLessons[index],
                    daysUntil = offset,
                    following = dayLessons.getOrNull(index + 1)
                )
            }
        }
        return null
    }

    fun dateLabel(daysUntil: Int, today: LocalDate = LocalDate.now()): String {
        val date = today.plusDays(daysUntil.coerceAtLeast(0).toLong())
        val dayName = date.format(DateTimeFormatter.ofPattern("EE", Locale("ru"))).uppercase(Locale("ru"))
        val relative = when (daysUntil) {
            0 -> "Сегодня"
            1 -> "Завтра"
            else -> date.format(DateTimeFormatter.ofPattern("d MMMM", Locale("ru")))
        }
        return "$relative · $dayName ${date.format(DateTimeFormatter.ofPattern("dd.MM", Locale("ru")))}"
    }

    fun finishTime(lessons: List<Lesson>, weekday: Int): String =
        forWeekday(lessons, weekday).lastOrNull()?.end ?: "—"
}

/** Local, offline-first timetable storage. Existing installations with no schedule decode as empty. */
class ScheduleRepository(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("dnevnik_schedule_v1", Context.MODE_PRIVATE)

    fun load(): List<Lesson> {
        val raw = preferences.getString("lessons", "[]") ?: "[]"
        return runCatching {
            val array = JSONArray(raw)
            ScheduleRules.normalize((0 until array.length()).mapNotNull { index ->
                decode(array.optJSONObject(index))
            })
        }.getOrDefault(emptyList())
    }

    fun save(lessons: List<Lesson>) {
        val normalized = ScheduleRules.normalize(lessons)
        val array = JSONArray()
        normalized.forEach { array.put(encode(it)) }
        preferences.edit().putString("lessons", array.toString()).apply()
    }

    fun forWeekday(weekday: Int): List<Lesson> = ScheduleRules.forWeekday(load(), weekday)

    fun upcoming(now: LocalDateTime = LocalDateTime.now()): UpcomingLesson? =
        ScheduleRules.upcoming(load(), now)

    private fun encode(lesson: Lesson): JSONObject =
        JSONObject()
            .put("id", lesson.id)
            .put("weekday", lesson.weekday)
            .put("number", lesson.number)
            .put("subject", lesson.subject)
            .put("start", lesson.start)
            .put("end", lesson.end)
            .put("room", lesson.room)
            .put("teacher", lesson.teacher)
            .put("colorHex", lesson.colorHex)

    private fun decode(row: JSONObject?): Lesson? = runCatching {
        if (row == null) return null
        Lesson(
            id = row.optString("id").ifBlank { UUID.randomUUID().toString() },
            weekday = row.optInt("weekday", 1),
            number = row.optInt("number", 0),
            subject = row.optString("subject"),
            start = row.optString("start"),
            end = row.optString("end"),
            room = row.optString("room"),
            teacher = row.optString("teacher"),
            colorHex = row.optLong("colorHex", 0xFF9BDCCB)
        ).takeIf(ScheduleRules::isValid)
    }.getOrNull()
}

object LessonPlan {
    fun dateLabel(daysUntil: Int): String = ScheduleRules.dateLabel(daysUntil)

    fun dateLabel(tomorrow: Boolean): String = dateLabel(if (tomorrow) 1 else 0)
}
