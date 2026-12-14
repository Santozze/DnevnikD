package ru.santozze.dnevnik

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import ru.santozze.dnevnik.data.Lesson
import ru.santozze.dnevnik.data.ScheduleRules
import java.time.LocalDateTime

class ScheduleRulesTest {
    private fun lesson(
        id: String,
        day: Int,
        number: Int,
        subject: String,
        start: String,
        end: String
    ) = Lesson(
        id = id,
        weekday = day,
        number = number,
        subject = subject,
        start = start,
        end = end,
        room = "204",
        colorHex = 0xFF9BDCCB
    )

    @Test
    fun validatesTimeAndLessonRange() {
        assertEquals(8 * 60 + 35, ScheduleRules.parseTime("08:35"))
        assertNull(ScheduleRules.parseTime("24:00"))
        assertNull(ScheduleRules.parseTime("08:60"))
        assertNull(ScheduleRules.parseTime("8.30"))
        assertFalse(ScheduleRules.isValid(lesson("bad", 1, 1, "Физика", "09:00", "08:40")))
        assertFalse(ScheduleRules.isValid(lesson("bad-day", 8, 1, "Физика", "08:00", "08:40")))
    }

    @Test
    fun normalizesDayAndLessonOrderAndDeduplicatesIds() {
        val late = lesson("b", 1, 2, "Химия", "09:00", "09:40")
        val early = lesson("a", 1, 1, "Физика", "08:00", "08:40")
        val duplicate = late.copy(subject = "Дубликат")
        val otherDay = lesson("c", 2, 1, "Алгебра", "08:00", "08:40")

        assertEquals(
            listOf("a", "b", "c"),
            ScheduleRules.normalize(listOf(late, duplicate, otherDay, early)).map { it.id }
        )
    }

    @Test
    fun selectsNextLessonAndItsFollowingLessonToday() {
        val lessons = listOf(
            lesson("1", 1, 1, "Физика", "08:00", "08:40"),
            lesson("2", 1, 2, "Химия", "09:00", "09:40"),
            lesson("3", 1, 3, "Алгебра", "10:00", "10:40")
        )
        val now = LocalDateTime.of(2026, 12, 14, 8, 45)

        val upcoming = ScheduleRules.upcoming(lessons, now)

        assertNotNull(upcoming)
        assertEquals("2", upcoming!!.lesson.id)
        assertEquals("3", upcoming.following?.id)
        assertEquals(0, upcoming.daysUntil)
    }

    @Test
    fun rollsForwardToNextConfiguredWeekdayWhenTodayIsFinished() {
        val lessons = listOf(
            lesson("today", 1, 1, "Физика", "08:00", "08:40"),
            lesson("tomorrow", 2, 1, "Химия", "09:00", "09:40"),
            lesson("wednesday", 3, 1, "История", "10:00", "10:40")
        )
        val mondayAfterLessons = LocalDateTime.of(2026, 12, 14, 18, 30)

        val upcoming = ScheduleRules.upcoming(lessons, mondayAfterLessons)

        assertNotNull(upcoming)
        assertEquals("tomorrow", upcoming!!.lesson.id)
        assertEquals(1, upcoming.daysUntil)
        assertTrue(upcoming.isTomorrow)
    }

    @Test
    fun returnsNullWithoutAConfiguredLesson() {
        assertNull(ScheduleRules.upcoming(emptyList(), LocalDateTime.of(2026, 12, 14, 8, 0)))
    }

    @Test
    fun onlyConfiguredDayRepeatsNextWeek() {
        val monday = lesson("weekly", 1, 1, "Физика", "08:00", "08:40")
        val afterSchool = LocalDateTime.of(2026, 12, 14, 18, 30)
        assertEquals(7, ScheduleRules.upcoming(listOf(monday), afterSchool)?.daysUntil)
    }
}
