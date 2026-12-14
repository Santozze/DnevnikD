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
    val priority: Int = 1
)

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

class DiaryRepository(context: Context) {
    private val preferences = context.applicationContext.getSharedPreferences("dnevnik_local_v1", Context.MODE_PRIVATE)

    fun loadHomework(): List<HomeworkItem> = readArray("homework").mapNotNull { row ->
        runCatching {
            HomeworkItem(
                id = row.getString("id"),
                subject = row.getString("subject"),
                due = row.getString("due"),
                details = row.optString("details"),
                done = row.optBoolean("done"),
                priority = row.optInt("priority", 1).coerceIn(0, 2)
            ).takeIf { it.subject.isNotBlank() && runCatching { LocalDate.parse(it.due) }.isSuccess }
        }.getOrNull()
    }

    fun saveHomework(items: List<HomeworkItem>) {
        val array = JSONArray()
        items.distinctBy { it.id }.forEach { item ->
            array.put(JSONObject().put("id", item.id).put("subject", item.subject)
                .put("due", item.due).put("details", item.details)
                .put("done", item.done).put("priority", item.priority.coerceIn(0, 2)))
        }
        preferences.edit().putString("homework", array.toString()).apply()
    }

    fun loadGrades(): List<GradeRecord> = readArray("grades").mapNotNull { row ->
        runCatching {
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
                it.subject.isNotBlank() && it.value.isNotBlank() &&
                    runCatching { LocalDate.parse(it.date) }.isSuccess
            }
        }.getOrNull()
    }.distinctBy { it.id }

    fun saveGrades(items: List<GradeRecord>) {
        val array = JSONArray()
        items.distinctBy { it.id }.forEach { item ->
            array.put(JSONObject().put("id", item.id).put("date", item.date)
                .put("subject", item.subject).put("value", item.value)
                .put("note", item.note).put("weight", item.weight.coerceIn(1, 4))
                .put("scaleId", GradeScale.fromId(item.scaleId).id)
                .put("updatedAt", item.updatedAt))
        }
        preferences.edit().putString("grades", array.toString()).apply()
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
