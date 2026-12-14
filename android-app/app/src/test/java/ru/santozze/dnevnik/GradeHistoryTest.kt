package ru.santozze.dnevnik

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class GradeHistoryTest {
    @Test
    fun recordsCreationWithAfterSnapshot() {
        val grade = GradeRecord(id = "g1", subject = "Алгебра", value = "5")
        val changes = GradeHistory.diff(emptyList(), listOf(grade), changedAt = 100L)

        assertEquals(1, changes.size)
        assertEquals(GradeChangeType.CREATED, changes.single().type)
        assertEquals("g1", changes.single().gradeId)
        assertNotNull(changes.single().after)
        assertNull(changes.single().before)
        assertEquals(100L, changes.single().changedAt)
    }

    @Test
    fun recordsUpdateWithBothSnapshots() {
        val before = GradeRecord(id = "g1", subject = "Алгебра", value = "4", note = "Контрольная")
        val after = before.copy(value = "5", updatedAt = before.updatedAt + 1_000L)
        val change = GradeHistory.diff(listOf(before), listOf(after)).single()

        assertEquals(GradeChangeType.UPDATED, change.type)
        assertEquals("4", change.before?.value)
        assertEquals("5", change.after?.value)
    }

    @Test
    fun recordsDeletionWithRestorableSnapshot() {
        val before = GradeRecord(id = "g1", subject = "Алгебра", value = "4")
        val change = GradeHistory.diff(listOf(before), emptyList()).single()

        assertEquals(GradeChangeType.DELETED, change.type)
        assertEquals(before.id, change.gradeId)
        assertEquals(before, change.before)
        assertNull(change.after)
    }

    @Test
    fun doesNotCreateChangeWhenOnlyUpdatedAtChanges() {
        val before = GradeRecord(id = "g1", subject = "Алгебра", value = "4", updatedAt = 100L)
        val after = before.copy(updatedAt = 200L)

        assertEquals(emptyList<GradeChange>(), GradeHistory.diff(listOf(before), listOf(after)))
    }

    @Test
    fun deduplicatesRepeatedIdsBeforeComparing() {
        val grade = GradeRecord(id = "g1", subject = "Алгебра", value = "5")

        assertEquals(1, GradeHistory.diff(emptyList(), listOf(grade, grade)).size)
    }
}
