package ru.santozze.dnevnik.widget

import android.content.Context
import androidx.compose.ui.graphics.Color
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.action.actionStartActivity
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.action.clickable
import androidx.glance.appwidget.cornerRadius
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import ru.santozze.dnevnik.MainActivity
import ru.santozze.dnevnik.data.ScheduleRepository
import ru.santozze.dnevnik.data.ScheduleRules

class NextLessonsWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val upcoming = ScheduleRepository(context).upcoming()
            Column(
                modifier = GlanceModifier
                    .fillMaxSize()
                    .background(ColorProvider(Color(0xFF202522)))
                    .cornerRadius(24.dp)
                    .padding(14.dp)
                    .clickable(actionStartActivity<MainActivity>()),
                verticalAlignment = Alignment.Vertical.Top,
                horizontalAlignment = Alignment.Horizontal.Start
            ) {
                if (upcoming == null) {
                    Text(
                        text = "РАСПИСАНИЕ",
                        style = TextStyle(color = ColorProvider(Color(0xFF9BDCCB)), fontSize = 11.sp, fontWeight = FontWeight.Bold)
                    )
                    Spacer(modifier = GlanceModifier.height(9.dp))
                    Text(
                        text = "Нет подключённых уроков",
                        style = TextStyle(color = ColorProvider(Color.White), fontSize = 17.sp, fontWeight = FontWeight.Bold)
                    )
                    Text(
                        text = "Открой Dnevnik и подключи школьное расписание",
                        style = TextStyle(color = ColorProvider(Color(0xFFB5BDB8)), fontSize = 12.sp)
                    )
                } else {
                    val lesson = upcoming.lesson
                    Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                        Text(
                            text = "ДАЛЕЕ · ${lesson.number}",
                            style = TextStyle(color = ColorProvider(Color(0xFF9BDCCB)), fontSize = 11.sp, fontWeight = FontWeight.Bold)
                        )
                        Spacer(modifier = GlanceModifier.defaultWeight())
                        Text(
                            text = when (upcoming.daysUntil) {
                                0 -> "Сегодня"
                                1 -> "Завтра"
                                else -> "Через ${upcoming.daysUntil} дн."
                            },
                            style = TextStyle(color = ColorProvider(Color(0xFFB9C2BC)), fontSize = 11.sp)
                        )
                    }
                    Spacer(modifier = GlanceModifier.height(7.dp))
                    Text(
                        text = lesson.subject,
                        style = TextStyle(color = ColorProvider(Color.White), fontSize = 19.sp, fontWeight = FontWeight.Bold)
                    )
                    Text(
                        text = "${lesson.start}–${lesson.end}   ·   каб. ${lesson.room}",
                        style = TextStyle(color = ColorProvider(Color(0xFFB5BDB8)), fontSize = 12.sp)
                    )
                    upcoming.following?.let { next ->
                        Spacer(modifier = GlanceModifier.height(9.dp))
                        Text(
                            text = "СЛЕДОМ · ${next.subject} · ${next.start}",
                            style = TextStyle(color = ColorProvider(Color(0xFFDEE4DF)), fontSize = 12.sp, fontWeight = FontWeight.Medium)
                        )
                    }
                    Text(
                        text = ScheduleRules.dateLabel(upcoming.daysUntil),
                        style = TextStyle(color = ColorProvider(Color(0xFF8E9992)), fontSize = 10.sp)
                    )
                }
            }
        }
    }
}

class NextLessonsWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = NextLessonsWidget()
}
