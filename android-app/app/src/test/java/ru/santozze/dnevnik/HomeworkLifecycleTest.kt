package ru.santozze.dnevnik

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class HomeworkLifecycleTest {
    @Test
    fun movingTaskToTrashKeepsItsContentAndTimestamp() {
        val task = HomeworkItem(
            id = "task-1",
            subject = "Физика",
            due = "2026-12-15",
            details = "Выучить формулы",
            done = false,
            priority = 2
        )

        val trashed = HomeworkLifecycle.moveToTrash(task, deletedAt = 123456L)

        assertEquals(task.id, trashed.id)
        assertEquals(task.subject, trashed.subject)
        assertEquals(task.due, trashed.due)
        assertEquals(task.details, trashed.details)
        assertEquals(task.priority, trashed.priority)
        assertEquals(123456L, trashed.deletedAt)
    }

    @Test
    fun restoringTaskOnlyClearsTrashMarker() {
        val original = HomeworkItem(
            id = "task-2",
            subject = "Химия",
            due = "2026-12-16",
            details = "Карточки",
            done = true,
            priority = 1,
            deletedAt = 123456L
        )

        val restored = HomeworkLifecycle.restore(original)

        assertNull(restored.deletedAt)
        assertEquals(original.copy(deletedAt = null), restored)
    }
}
