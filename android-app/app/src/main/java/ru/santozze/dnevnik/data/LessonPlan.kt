package ru.santozze.dnevnik.data

import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale

data class Lesson(
    val number: Int,
    val subject: String,
    val start: String,
    val end: String,
    val room: String,
    val colorHex: Long
)

data class UpcomingLesson(
    val lesson: Lesson,
    val isTomorrow: Boolean,
    val following: Lesson?
)

/**
 * The Android shell does not yet have a connected school account or a local
 * schedule editor. Never show a fabricated timetable as if it were the user's.
 * The schedule repository/editor will populate this model in the next stage.
 */
object LessonPlan {
    val weekdayLessons: List<Lesson> = emptyList()

    fun upcoming(now: LocalDateTime = LocalDateTime.now()): UpcomingLesson? = null

    fun dateLabel(tomorrow: Boolean): String {
        val day = if (tomorrow) LocalDate.now().plusDays(1) else LocalDate.now()
        val dayName = day.format(DateTimeFormatter.ofPattern("EE", Locale("ru"))).uppercase(Locale("ru"))
        return "$dayName  ${day.format(DateTimeFormatter.ofPattern("dd.MM", Locale("ru")))}"
    }

    fun finishTime(): String = weekdayLessons.lastOrNull()?.end ?: "—"
}
