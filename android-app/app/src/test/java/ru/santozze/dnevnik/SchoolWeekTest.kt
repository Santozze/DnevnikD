package ru.santozze.dnevnik

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class SchoolWeekTest {
    @Test fun emptyWeek() {
        assertTrue(schoolWeek(JSONObject("""{"weekDays":[]}""")).isEmpty())
    }

    @Test fun preserveLessonAndAssignment() {
        val response = JSONObject("""{"weekDays":[{"date":"2026-01-19T00:00:00","lessons":[
            {"subjectName":"X","startTime":"09:00:00","room":"1","assignments":[
                {"typeId":3,"assignmentName":"Y","mark":{"mark":"5"}},
                {"typeId":2,"assignmentName":"Z","mark":{"mark":null}}]}]}]}""")
        assertEquals(listOf("2026-01-19  ·  09:00\nX  1\nОценка  5\nДЗ  Y"),schoolWeek(response))
    }

    @Test fun directoryIsRestrictedToHttps() {
        assertTrue(regions.isNotEmpty())
        assertTrue(regions.values.all { java.net.URI(it).scheme=="https" })
        assertTrue(runCatching { NetSchool.Session("https://example.invalid") }.isFailure)
    }
}
