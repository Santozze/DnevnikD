package ru.santozze.dnevnik

import org.junit.Assert.assertEquals
import org.junit.Test

class HomeworkQueryTest {
    private val tasks = listOf(
        HomeworkItem(id = "1", subject = "Физика", due = "2026-12-17", details = "Формулы"),
        HomeworkItem(id = "2", subject = "Алгебра", due = "2026-12-15", details = "Параграф 4"),
        HomeworkItem(id = "3", subject = "Физика", due = "2026-12-14", details = "Лабораторная", attachments = listOf("content://school/worksheet.pdf")),
        HomeworkItem(id = "4", subject = "Биология", due = "2026-12-16", details = "Конспект", done = true)
    )

    @Test
    fun searchesBySubjectAndDetailsCaseInsensitively() {
        assertEquals(
            listOf("1", "3"),
            HomeworkQuery.filterAndSort(tasks, "фИзИк", HomeworkSort.DUE_DATE).map { it.id }
        )
        assertEquals(
            listOf("2"),
            HomeworkQuery.filterAndSort(tasks, "параграф", HomeworkSort.DUE_DATE).map { it.id }
        )
    }

    @Test
    fun searchesAttachmentReferences() {
        assertEquals(
            listOf("3"),
            HomeworkQuery.filterAndSort(tasks, "worksheet", HomeworkSort.DUE_DATE).map { it.id }
        )
    }

    @Test
    fun sortsByDueDateWithStableSecondaryOrder() {
        assertEquals(
            listOf("3", "2", "4", "1"),
            HomeworkQuery.filterAndSort(tasks, "", HomeworkSort.DUE_DATE).map { it.id }
        )
    }

    @Test
    fun sortsBySubjectThenDueDate() {
        assertEquals(
            listOf("2", "4", "3", "1"),
            HomeworkQuery.filterAndSort(tasks, "", HomeworkSort.SUBJECT).map { it.id }
        )
    }
}
