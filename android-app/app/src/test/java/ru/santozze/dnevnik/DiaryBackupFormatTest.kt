package ru.santozze.dnevnik

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DiaryBackupFormatTest {
    private fun emptyBackup() = JSONObject()
        .put("format", DiaryBackupFormat.FORMAT)
        .put("version", DiaryBackupFormat.VERSION)
        .put("createdAt", 1_000L)
        .put("homework", JSONArray())
        .put("grades", JSONArray())
        .put("gradeHistory", JSONArray())
        .put("gradeScale", GradeScale.FIVE.id)
        .put("lessons", JSONArray())

    @Test
    fun acceptsValidEmptyOfflineBackup() {
        assertTrue(DiaryBackupFormat.validate(emptyBackup()).valid)
    }

    @Test
    fun rejectsUnknownFormatAndVersion() {
        assertFalse(DiaryBackupFormat.validate(emptyBackup().put("format", "other")).valid)
        assertFalse(DiaryBackupFormat.validate(emptyBackup().put("version", 99)).valid)
    }

    @Test
    fun rejectsHomeworkWithInvalidDateOrDuplicateId() {
        val invalidDate = emptyBackup().put(
            "homework",
            JSONArray().put(
                JSONObject().put("id", "h1").put("subject", "Физика").put("due", "15/12/2026")
            )
        )
        assertFalse(DiaryBackupFormat.validate(invalidDate).valid)

        val row = JSONObject().put("id", "h1").put("subject", "Физика").put("due", "2026-12-15")
        val duplicate = emptyBackup().put("homework", JSONArray().put(row).put(JSONObject(row.toString())))
        assertFalse(DiaryBackupFormat.validate(duplicate).valid)
    }

    @Test
    fun rejectsInvalidGradeScaleValueAndDate() {
        val invalidGrade = JSONObject()
            .put("id", "g1")
            .put("date", "2026-12-14")
            .put("subject", "Алгебра")
            .put("value", "15")
            .put("weight", 1)
            .put("scaleId", GradeScale.FIVE.id)
        assertFalse(DiaryBackupFormat.validate(emptyBackup().put("grades", JSONArray().put(invalidGrade))).valid)

        val invalidScale = emptyBackup().put("gradeScale", "made-up")
        assertFalse(DiaryBackupFormat.validate(invalidScale).valid)
    }

    @Test
    fun rejectsScheduleWithOverlappingSlotIdentityOrBadTime() {
        val first = JSONObject()
            .put("id", "l1").put("weekday", 1).put("number", 1)
            .put("subject", "Физика").put("start", "08:00").put("end", "08:40")
            .put("room", "204").put("colorHex", 0xFF9BDCCB)
        val duplicateSlot = JSONObject(first.toString()).put("id", "l2").put("subject", "Химия")
        assertFalse(DiaryBackupFormat.validate(emptyBackup().put("lessons", JSONArray().put(first).put(duplicateSlot))).valid)

        val invalidTime = JSONObject(first.toString()).put("start", "09:00").put("end", "08:40")
        assertFalse(DiaryBackupFormat.validate(emptyBackup().put("lessons", JSONArray().put(invalidTime))).valid)
    }
}
