package ru.santozze.dnevnik

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class GradeMathTest {
    @Test
    fun weightedAverageUsesGradeWeights() {
        val grades = listOf(
            GradeRecord(subject = "Алгебра", value = "5", weight = 2),
            GradeRecord(subject = "Алгебра", value = "3", weight = 1)
        )
        val average = GradeMath.averagePercent(grades)
        assertEquals(77.777777, average!!, 0.001)
        assertEquals("4,33", GradeScale.FIVE.formatAverage(average))
        assertEquals("4", GradeScale.FIVE.forecast(average))
    }

    @Test
    fun supportsDifferentScalesInNormalizedAverage() {
        val grades = listOf(
            GradeRecord(subject = "История", value = "8", scaleId = GradeScale.TEN.id),
            GradeRecord(subject = "История", value = "4", scaleId = GradeScale.FIVE.id)
        )
        assertEquals(72.222222, GradeMath.averagePercent(grades)!!, 0.001)
    }

    @Test
    fun invertedScaleTreatsOneAsBest() {
        assertEquals(100.0, GradeScale.SIX_INVERTED.parse("1")!!, 0.0001)
        assertEquals(0.0, GradeScale.SIX_INVERTED.parse("6")!!, 0.0001)
    }

    @Test
    fun letterScaleParsesAndForecasts() {
        assertEquals(100.0, GradeScale.LETTERS.parse("A")!!, 0.0001)
        assertEquals("B", GradeScale.LETTERS.forecast(82.0))
    }

    @Test
    fun requiredMarksCalculatesBestFutureMarks() {
        val grades = listOf(GradeRecord(subject = "Физика", value = "3"))
        assertEquals(2, GradeMath.requiredBestMarks(grades, "4", GradeScale.FIVE))
    }

    @Test
    fun rejectsInvalidGradesAndUnreachableTarget() {
        assertNull(GradeScale.FIVE.parse("10"))
        val perfect = listOf(GradeRecord(subject = "Химия", value = "5"))
        assertEquals(0, GradeMath.requiredBestMarks(perfect, "4", GradeScale.FIVE))
        assertNull(GradeMath.requiredBestMarks(listOf(GradeRecord(subject = "Химия", value = "2")), "5", GradeScale.FIVE))
    }
}
