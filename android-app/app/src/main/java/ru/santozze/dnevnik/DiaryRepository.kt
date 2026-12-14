package ru.santozze.dnevnik

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.util.UUID
import kotlin.math.ceil
import kotlin.math.roundToInt

data class HomeworkItem(
    val id: String = UUID.randomUUID().toString(),
    val subject: String,
    val due: String,
    val details: String,
    val done: Boolean = false,
    val priority: Int = 1,
    val deletedAt: Long? = null,
    val attachments: List<String> = emptyList()
)

object HomeworkLifecycle {
    fun moveToTrash(item: HomeworkItem, deletedAt: Long = System.currentTimeMillis()): HomeworkItem =
        item.copy(deletedAt = deletedAt)

    fun restore(item: HomeworkItem): HomeworkItem = item.copy(deletedAt = null)
}

data class GradeRecord(
    val id: String = UUID.randomUUID().toString(),
    val date: String = LocalDate.now().toString(),
    val subject: String,
    val value: String,
    val note: String = "",
    val weight: Int = 1,
    val scaleId: String = GradeScale.FIVE.id,
    val updatedAt: Long = System.currentTimeMillis()
)

enum class GradeChangeType { CREATED, UPDATED, DELETED, RESTORED }

data class GradeChange(
    val id: String = UUID.randomUUID().toString(),
    val gradeId: String,
    val type: GradeChangeType,
    val changedAt: Long = System.currentTimeMillis(),
    val before: GradeRecord? = null,
    val after: GradeRecord? = null
)

/** Pure change detector; updatedAt alone does not count as a grade edit. */
object GradeHistory {
    fun diff(
        previous: List<GradeRecord>,
        current: List<GradeRecord>,
        changedAt: Long = System.currentTimeMillis()
    ): List<GradeChange> {
        val oldById = previous.distinctBy { it.id }.associateBy { it.id }
        val newById = current.distinctBy { it.id }.associateBy { it.id }
        val changes = mutableListOf<GradeChange>()

        previous.distinctBy { it.id }.forEach { old ->
            val next = newById[old.id]
            when {
                next == null -> changes += GradeChange(
                    gradeId = old.id, type = GradeChangeType.DELETED,
                    changedAt = changedAt, before = old
                )
                !sameGradeContent(old, next) -> changes += GradeChange(
                    gradeId = old.id, type = GradeChangeType.UPDATED,
                    changedAt = changedAt, before = old, after = next
                )
            }
        }
        current.distinctBy { it.id }.forEach { item ->
            if (item.id !in oldById) {
                changes += GradeChange(
                    gradeId = item.id, type = GradeChangeType.CREATED,
                    changedAt = changedAt, after = item
                )
            }
        }
        return changes
    }

    private fun sameGradeContent(a: GradeRecord, b: GradeRecord): Boolean =
        a.date == b.date &&
            a.subject == b.subject &&
            a.value == b.value &&
            a.note == b.note &&
            a.weight == b.weight &&
            a.scaleId == b.scaleId
}

enum class GradeScale(
    val id: String,
    val title: String,
    val min: Int,
    val max: Int,
    val inverted: Boolean = false
) {
    FIVE("five", "5-балльная", 2, 5),
    TEN("ten", "10-балльная", 1, 10),
    TWELVE("twelve", "12-балльная", 1, 12),
    HUNDRED("hundred", "100-балльная", 1, 100),
    TWENTY("twenty", "20-балльная", 1, 20),
    SIX_INVERTED("six_inverted", "6-балльная (1 — отлично)", 1, 6, true),
    LETTERS("letters", "Буквенная", 0, 5);

    fun parse(raw: String): Double? {
        val value = raw.trim().uppercase()
        if (this == LETTERS) {
            val score = when (value) {
                "A", "A+" -> 5.0
                "B", "B+" -> 4.0
                "C", "C+" -> 3.0
                "D", "D+" -> 2.0
                "E" -> 1.0
                "F" -> 0.0
                else -> return null
            }
            return score / 5.0 * 100.0
        }
        val match = Regex("^([0-9]{1,3})([+-])?$").matchEntire(value) ?: return null
        val base = match.groupValues[1].toIntOrNull() ?: return null
        if (base !in min..max) return null
        val modifier = when (match.groupValues[2]) {
            "+" -> 0.25
            "-" -> -0.25
            else -> 0.0
        }
        val adjusted = (base + modifier).coerceIn(min.toDouble(), max.toDouble())
        val fraction = (adjusted - min) / (max - min).toDouble()
        return (if (inverted) 1.0 - fraction else fraction) * 100.0
    }

    fun valueAt(percent: Double): Double {
        val fraction = (percent.coerceIn(0.0, 100.0) / 100.0)
        val directed = if (inverted) 1.0 - fraction else fraction
        return min + directed * (max - min)
    }

    fun formatAverage(percent: Double?): String {
        if (percent == null) return "—"
        if (this == LETTERS) return letterAt(percent)
        return String.format(java.util.Locale("ru"), "%.2f", valueAt(percent))
    }

    fun forecast(percent: Double?): String {
        if (percent == null) return "—"
        if (this == LETTERS) return letterAt(percent)
        val value = valueAt(percent).roundToInt().coerceIn(min, max)
        return value.toString()
    }

    private fun letterAt(percent: Double): String = when {
        percent >= 90 -> "A"
        percent >= 80 -> "B"
        percent >= 70 -> "C"
        percent >= 60 -> "D"
        percent >= 50 -> "E"
        else -> "F"
    }

    companion object {
        fun fromId(id: String): GradeScale = entries.firstOrNull { it.id == id } ?: FIVE
    }
}

object GradeMath {
    fun averagePercent(grades: List<GradeRecord>): Double? {
        val valid = grades.mapNotNull { grade ->
            val scale = GradeScale.fromId(grade.scaleId)
            val score = scale.parse(grade.value) ?: return@mapNotNull null
            score to grade.weight.coerceIn(1, 4)
        }
        val weight = valid.sumOf { it.second }
        if (weight == 0) return null
        return valid.sumOf { it.first * it.second } / weight
    }

    fun averageFor(grades: List<GradeRecord>, scale: GradeScale): String =
        scale.formatAverage(averagePercent(grades))

    fun forecastFor(grades: List<GradeRecord>, scale: GradeScale): String =
        scale.forecast(averagePercent(grades))

    /** Minimum number of future marks at the scale's highest value to reach target. */
    fun requiredBestMarks(grades: List<GradeRecord>, target: String, targetScale: GradeScale): Int? {
        val targetPercent = targetScale.parse(target) ?: return null
        val current = grades.mapNotNull { grade ->
            val score = GradeScale.fromId(grade.scaleId).parse(grade.value) ?: return@mapNotNull null
            score to grade.weight.coerceIn(1, 4)
        }
        val totalWeight = current.sumOf { it.second }
        if (totalWeight == 0) return null
        val currentSum = current.sumOf { it.first * it.second }
        val currentAverage = currentSum / totalWeight
        if (currentAverage >= targetPercent) return 0
        if (targetPercent >= 100.0) return null
        val count = ceil((targetPercent * totalWeight - currentSum) / (100.0 - targetPercent))
        return count.toInt().coerceAtLeast(1).takeIf { it <= 1000 }
    }
}

enum class HomeworkSort { DUE_DATE, SUBJECT }

object HomeworkQuery {
    fun filterAndSort(items: List<HomeworkItem>, query: String, sort: HomeworkSort): List<HomeworkItem> {
        val term = query.trim().lowercase(java.util.Locale.ROOT)
        val filtered = if (term.isEmpty()) items else items.filter { item ->
            item.subject.contains(term, ignoreCase = true) ||
                item.details.contains(term, ignoreCase = true) ||
                item.attachments.any { it.contains(term, ignoreCase = true) }
        }
        return when (sort) {
            HomeworkSort.DUE_DATE -> filtered.sortedWith(
                compareBy<HomeworkItem> { it.due }
                    .thenBy { it.done }
                    .thenBy { it.subject.lowercase(java.util.Locale.ROOT) }
            )
            HomeworkSort.SUBJECT -> filtered.sortedWith(
                compareBy<HomeworkItem> { it.subject.lowercase(java.util.Locale.ROOT) }
                    .thenBy { it.due }
            )
        }
    }
}

class DiaryRepository(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("dnevnik_local_v1", Context.MODE_PRIVATE)

    /** Active tasks; trashed rows are deliberately not exposed to regular screens. */
    fun loadHomework(): List<HomeworkItem> = loadAllHomework().filter { it.deletedAt == null }

    fun loadTrash(): List<HomeworkItem> = loadAllHomework()
        .filter { it.deletedAt != null }
        .sortedByDescending { it.deletedAt }

    /** Replace the active task snapshot but retain items already in the trash. */
    fun saveHomework(items: List<HomeworkItem>) {
        val retainedTrash = loadTrash()
        writeHomework(items.filter { it.deletedAt == null } + retainedTrash)
    }

    fun moveHomeworkToTrash(id: String): Boolean {
        val all = loadAllHomework()
        if (all.none { it.id == id && it.deletedAt == null }) return false
        writeHomework(all.map { if (it.id == id) HomeworkLifecycle.moveToTrash(it) else it })
        return loadTrash().any { it.id == id }
    }

    fun restoreHomework(id: String): Boolean {
        val all = loadAllHomework()
        val target = all.firstOrNull { it.id == id && it.deletedAt != null } ?: return false
        writeHomework(all.map { if (it.id == target.id) HomeworkLifecycle.restore(it) else it })
        return loadHomework().any { it.id == id }
    }

    fun permanentlyDeleteHomework(id: String): Boolean {
        val all = loadAllHomework()
        if (all.none { it.id == id && it.deletedAt != null }) return false
        writeHomework(all.filterNot { it.id == id })
        return loadTrash().none { it.id == id }
    }

    private fun loadAllHomework(): List<HomeworkItem> = readArray("homework")
        .mapNotNull(::decodeHomework)
        .distinctBy { it.id }

    private fun decodeHomework(row: JSONObject): HomeworkItem? = runCatching {
        val deletedAt = if (row.isNull("deletedAt")) null else row.optLong("deletedAt").takeIf { it > 0L }
        val attachments = row.optJSONArray("attachments")?.let { values ->
            (0 until values.length()).mapNotNull { index -> values.optString(index).takeIf { it.isNotBlank() } }
        }.orEmpty()
        HomeworkItem(
            id = row.getString("id"),
            subject = row.getString("subject"),
            due = row.getString("due"),
            details = row.optString("details"),
            done = row.optBoolean("done"),
            priority = row.optInt("priority", 1).coerceIn(0, 2),
            deletedAt = deletedAt,
            attachments = attachments.distinct()
        ).takeIf {
            it.id.isNotBlank() && it.subject.isNotBlank() &&
                runCatching { LocalDate.parse(it.due) }.isSuccess
        }
    }.getOrNull()

    private fun encodeHomework(item: HomeworkItem): JSONObject {
        val attachments = JSONArray()
        item.attachments.distinct().forEach { attachments.put(it) }
        return JSONObject()
            .put("id", item.id)
            .put("subject", item.subject)
            .put("due", item.due)
            .put("details", item.details)
            .put("done", item.done)
            .put("priority", item.priority.coerceIn(0, 2))
            .put("deletedAt", item.deletedAt ?: JSONObject.NULL)
            .put("attachments", attachments)
    }

    private fun writeHomework(items: List<HomeworkItem>) {
        val array = JSONArray()
        items.distinctBy { it.id }.forEach { array.put(encodeHomework(it)) }
        preferences.edit().putString("homework", array.toString()).apply()
    }

    fun loadGrades(): List<GradeRecord> = readArray("grades")
        .mapNotNull(::decodeGrade)
        .distinctBy { it.id }

    fun saveGrades(items: List<GradeRecord>) {
        val previous = loadGrades()
        val normalized = items.distinctBy { it.id }.map { it.copy(weight = it.weight.coerceIn(1, 4)) }
        val existingHistory = loadGradeHistory()
        val detected = GradeHistory.diff(previous, normalized)
        val changes = detected.map { change ->
            if (
                change.type == GradeChangeType.CREATED &&
                existingHistory.lastOrNull { it.gradeId == change.gradeId }?.type == GradeChangeType.DELETED
            ) change.copy(type = GradeChangeType.RESTORED) else change
        }
        val history = (existingHistory + changes).takeLast(MAX_GRADE_HISTORY)

        val gradeArray = JSONArray()
        normalized.forEach { gradeArray.put(encodeGrade(it)) }
        val historyArray = JSONArray()
        history.forEach { historyArray.put(encodeGradeChange(it)) }

        // Both records and their audit trail are committed together.
        preferences.edit()
            .putString("grades", gradeArray.toString())
            .putString("gradeHistory", historyArray.toString())
            .apply()
    }

    fun loadGradeHistory(): List<GradeChange> = readArray("gradeHistory")
        .mapNotNull(::decodeGradeChange)
        .sortedBy { it.changedAt }

    /** Restore a deleted grade from its exact pre-deletion snapshot. */
    fun restoreDeletedGrade(changeId: String): Boolean {
        val deletion = loadGradeHistory().firstOrNull {
            it.id == changeId && it.type == GradeChangeType.DELETED && it.before != null
        } ?: return false
        if (loadGrades().any { it.id == deletion.gradeId }) return false
        val restored = deletion.before!!.copy(updatedAt = System.currentTimeMillis())
        saveGrades(loadGrades() + restored)
        return loadGrades().any { it.id == restored.id }
    }

    private fun encodeGrade(grade: GradeRecord): JSONObject =
        JSONObject()
            .put("id", grade.id)
            .put("date", grade.date)
            .put("subject", grade.subject)
            .put("value", grade.value)
            .put("note", grade.note)
            .put("weight", grade.weight.coerceIn(1, 4))
            .put("scaleId", GradeScale.fromId(grade.scaleId).id)
            .put("updatedAt", grade.updatedAt)

    private fun decodeGrade(row: JSONObject): GradeRecord? = runCatching {
        GradeRecord(
            id = row.getString("id"),
            date = row.getString("date"),
            subject = row.getString("subject"),
            value = row.getString("value"),
            note = row.optString("note"),
            weight = row.optInt("weight", 1).coerceIn(1, 4),
            scaleId = GradeScale.fromId(row.optString("scaleId")).id,
            updatedAt = row.optLong("updatedAt", 0L)
        ).takeIf {
            it.id.isNotBlank() && it.subject.isNotBlank() &&
                GradeScale.fromId(it.scaleId).parse(it.value) != null &&
                runCatching { LocalDate.parse(it.date) }.isSuccess
        }
    }.getOrNull()

    private fun encodeGradeChange(change: GradeChange): JSONObject =
        JSONObject()
            .put("id", change.id)
            .put("gradeId", change.gradeId)
            .put("type", change.type.name)
            .put("changedAt", change.changedAt)
            .put("before", change.before?.let(::encodeGrade) ?: JSONObject.NULL)
            .put("after", change.after?.let(::encodeGrade) ?: JSONObject.NULL)

    private fun decodeGradeChange(row: JSONObject): GradeChange? = runCatching {
        val type = GradeChangeType.valueOf(row.getString("type"))
        val before = row.optJSONObject("before")?.let(::decodeGrade)
        val after = row.optJSONObject("after")?.let(::decodeGrade)
        GradeChange(
            id = row.getString("id"),
            gradeId = row.getString("gradeId"),
            type = type,
            changedAt = row.optLong("changedAt", 0L),
            before = before,
            after = after
        ).takeIf {
            it.id.isNotBlank() && it.gradeId.isNotBlank() &&
                when (it.type) {
                    GradeChangeType.CREATED, GradeChangeType.RESTORED -> it.after != null
                    GradeChangeType.UPDATED -> it.before != null && it.after != null
                    GradeChangeType.DELETED -> it.before != null
                }
        }
    }.getOrNull()

    private companion object {
        const val MAX_GRADE_HISTORY = 500
    }

    fun loadGradeScale(): GradeScale = GradeScale.fromId(preferences.getString("gradeScale", GradeScale.FIVE.id) ?: GradeScale.FIVE.id)

    fun saveGradeScale(scale: GradeScale) {
        preferences.edit().putString("gradeScale", scale.id).apply()
    }

    private fun readArray(key: String): List<JSONObject> {
        val raw = preferences.getString(key, "[]") ?: "[]"
        return runCatching {
            val array = JSONArray(raw)
            (0 until array.length()).mapNotNull { array.optJSONObject(it) }
        }.getOrDefault(emptyList())
    }
}
