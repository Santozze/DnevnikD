package ru.santozze.dnevnik.data

import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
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

object LessonPlan {
    // Demo timetable; editable schedule settings will replace this sample data.
    val weekdayLessons = listOf(
        Lesson(1, "Физика", "08:00", "08:40", "204", 0xFF8DE0D0),
        Lesson(2, "Химия", "08:50", "09:30", "202", 0xFF9BD49A),
        Lesson(3, "Русский язык", "09:40", "10:20", "304", 0xFFF08AA9),
        Lesson(4, "Математика", "10:30", "11:10", "407", 0xFF82AFFF),
        Lesson(5, "Английский", "11:20", "12:00", "306", 0xFFE9C47A),
        Lesson(6, "Информатика", "12:10", "12:50", "212", 0xFFB29BE8),
        Lesson(7, "Физкультура", "13:00", "13:40", "спортзал", 0xFF8BC5EE)
    )

    fun upcoming(now: LocalDateTime = LocalDateTime.now()): UpcomingLesson {
        val todayIndex = weekdayLessons.indexOfFirst {
            LocalTime.parse(it.start).isAfter(now.toLocalTime())
        }
        if (todayIndex >= 0) {
            return UpcomingLesson(weekdayLessons[todayIndex], false, weekdayLessons.getOrNull(todayIndex + 1))
        }
        return UpcomingLesson(weekdayLessons.first(), true, weekdayLessons.getOrNull(1))
    }

    fun dateLabel(tomorrow: Boolean): String {
        val day = if (tomorrow) LocalDate.now().plusDays(1) else LocalDate.now()
        val dayName = day.format(DateTimeFormatter.ofPattern("EE", Locale("ru"))).uppercase(Locale("ru"))
        return "$dayName  ${day.format(DateTimeFormatter.ofPattern("dd.MM", Locale("ru")))}"
    }

    fun finishTime(): String = weekdayLessons.last().end
}
