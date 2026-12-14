package ru.santozze.dnevnik.widget

import android.content.Context
import androidx.compose.ui.graphics.Color
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceAppWidget
import androidx.glance.action.actionStartActivity
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.clickable
import androidx.glance.appwidget.cornerRadius
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.defaultWeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import androidx.glance.unit.dp
import androidx.glance.unit.sp
import ru.santozze.dnevnik.MainActivity
import ru.santozze.dnevnik.data.LessonPlan

class NextLessonsWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val upcoming = LessonPlan.upcoming()
            val lesson = upcoming.lesson
            Column(
                modifier = GlanceModifier
                    .fillMaxSize()
                    .background(ColorProvider(Color(0xFF202522)))
                    .cornerRadius(24.dp)
                    .padding(14.dp)
                    .clickable(actionStartActivity<MainActivity>(context)),
                verticalAlignment = Alignment.Vertical.Top,
                horizontalAlignment = Alignment.Horizontal.Start
            ) {
                Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                    Text(
                        text = "ДАЛЕЕ · ${lesson.number} ИЗ 7",
                        style = TextStyle(
                            color = ColorProvider(Color(0xFF9BDCCB)),
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold
                        )
                    )
                    Spacer(modifier = GlanceModifier.defaultWeight())
                    Text(
                        text = if (upcoming.isTomorrow) "Завтра" else "Сегодня",
                        style = TextStyle(color = ColorProvider(Color(0xFFB9C2BC)), fontSize = 11.sp)
                    )
                }
                Spacer(modifier = GlanceModifier.height(7.dp))
                Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                    Text(
                        text = lesson.subject,
                        style = TextStyle(color = ColorProvider(Color.White), fontSize = 19.sp, fontWeight = FontWeight.Bold)
                    )
                    Spacer(modifier = GlanceModifier.defaultWeight())
                    Text(
                        text = "каб. ${lesson.room}",
                        style = TextStyle(color = ColorProvider(Color(0xFF8DB7FF)), fontSize = 14.sp, fontWeight = FontWeight.Bold)
                    )
                }
                Text(
                    text = "${lesson.start}–${lesson.end}   ·   Домой в ${LessonPlan.finishTime()}",
                    style = TextStyle(color = ColorProvider(Color(0xFFB5BDB8)), fontSize = 12.sp)
                )
                Spacer(modifier = GlanceModifier.height(9.dp))
                val next = upcoming.following
                if (next != null) {
                    Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                        Text(
                            text = "СЛЕДОМ  ·  ${next.subject}",
                            style = TextStyle(color = ColorProvider(Color(0xFFDEE4DF)), fontSize = 12.sp, fontWeight = FontWeight.Medium)
                        )
                        Spacer(modifier = GlanceModifier.defaultWeight())
                        Text(
                            text = "${next.start}  ·  ${next.room}",
                            style = TextStyle(color = ColorProvider(Color(0xFF8DB7FF)), fontSize = 11.sp)
                        )
                    }
                }
                Text(
                    text = LessonPlan.dateLabel(upcoming.isTomorrow),
                    style = TextStyle(color = ColorProvider(Color(0xFF8E9992)), fontSize = 10.sp)
                )
            }
        }
    }
}

class NextLessonsWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = NextLessonsWidget()
}
