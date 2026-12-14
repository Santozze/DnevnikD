package ru.santozze.dnevnik

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import ru.santozze.dnevnik.data.Lesson
import ru.santozze.dnevnik.data.LessonPlan
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.cos
import kotlin.math.sin

private val Night = Color(0xFF151A18)
private val Panel = Color(0xFF202724)
private val Raised = Color(0xFF2A322E)
private val Mint = Color(0xFF9BDCCB)
private val Muted = Color(0xFFA8B2AC)
private val Blue = Color(0xFF8DB7FF)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { DnevnikTheme { DnevnikApp() } }
    }
}

private enum class AppTab(val title: String, val symbol: String) {
    HOME("Стена", "◈"), HOMEWORK("ДЗ", "☷"), LESSONS("Уроки", "▦"), GRADES("Оценки", "▥")
}

private data class HomeworkItem(
    val id: Int,
    val subject: String,
    val due: String,
    val details: String,
    val done: Boolean = false
)

private data class GradeItem(val date: String, val subject: String, val grade: String, val note: String)

private object DemoData {
    val homework = listOf(
        HomeworkItem(1, "Математика", "сегодня", "Номера 214 и 216"),
        HomeworkItem(2, "Обществознание", "сегодня", "Подготовить ответы"),
        HomeworkItem(3, "Химия", "через 1 дн.", "Повторить параграф"),
        HomeworkItem(4, "Информатика", "через 1 дн.", "Практическая работа"),
        HomeworkItem(5, "Физика", "через 1 дн.", "Задачи по теме"),
        HomeworkItem(6, "Математика", "через 2 дн.", "Домашняя работа"),
        HomeworkItem(7, "ОБЗР", "через 2 дн.", "Прочитать материал"),
        HomeworkItem(8, "Обществознание", "через 2 дн.", "Выучить определения"),
        HomeworkItem(9, "Литература", "через 2 дн.", "Подготовить пересказ")
    )
    val grades = listOf(
        GradeItem("Сегодня", "Обществознание", "5", "Ответ на уроке"),
        GradeItem("Вчера", "Математика", "4", "Самостоятельная работа"),
        GradeItem("Пятница", "Русский язык", "5", "Упражнение")
    )
}

@Composable
private fun DnevnikTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = Mint,
            secondary = Blue,
            background = Night,
            surface = Panel,
            onBackground = Color.White,
            onSurface = Color.White
        ),
        content = content
    )
}

@Composable
private fun DnevnikApp() {
    var selectedTab by remember { mutableStateOf(AppTab.HOME) }
    var tasks by remember { mutableStateOf(DemoData.homework) }
    var showSettings by remember { mutableStateOf(false) }

    Scaffold(
        containerColor = Night,
        bottomBar = {
            NavigationBar(containerColor = Panel, contentColor = Color.White) {
                AppTab.values().forEach { tab ->
                    NavigationBarItem(
                        selected = selectedTab == tab,
                        onClick = { selectedTab = tab },
                        icon = { Text(tab.symbol, fontSize = 21.sp, fontWeight = FontWeight.Bold) },
                        label = { Text(tab.title, fontWeight = FontWeight.SemiBold) }
                    )
                }
            }
        }
    ) { inset ->
        when (selectedTab) {
            AppTab.HOME -> HomeScreen(
                tasks = tasks,
                onToggleTask = { id -> tasks = tasks.map { if (it.id == id) it.copy(done = !it.done) else it } },
                onOpenSettings = { showSettings = true },
                modifier = Modifier.padding(inset)
            )
            AppTab.HOMEWORK -> HomeworkScreen(
                tasks = tasks,
                onToggleTask = { id -> tasks = tasks.map { if (it.id == id) it.copy(done = !it.done) else it } },
                modifier = Modifier.padding(inset)
            )
            AppTab.LESSONS -> LessonsScreen(Modifier.padding(inset))
            AppTab.GRADES -> GradesScreen(Modifier.padding(inset))
        }
    }

    if (showSettings) {
        AlertDialog(
            onDismissRequest = { showSettings = false },
            containerColor = Panel,
            title = { Text("Настройки Dnevnik") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Android-прототип")
                    Text("Расписание сейчас демонстрационное. Редактирование класса, кабинетов и времени уроков добавим в настройках.")
                    Text("Виджет обновляет ближайшие уроки по этому же расписанию.", color = Muted)
                }
            },
            confirmButton = { TextButton(onClick = { showSettings = false }) { Text("Понятно") } }
        )
    }
}

@Composable
private fun ScreenColumn(
    modifier: Modifier = Modifier,
    content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit
) {
    Column(
        modifier = modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 18.dp, vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
        content = content
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun HomeScreen(
    tasks: List<HomeworkItem>,
    onToggleTask: (Int) -> Unit,
    onOpenSettings: () -> Unit,
    modifier: Modifier = Modifier
) {
    val activeCount = tasks.count { !it.done }
    ScreenColumn(modifier) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column {
                Text(
                    LocalDate.now().format(DateTimeFormatter.ofPattern("EEEE, d MMMM", Locale("ru")))
                        .replaceFirstChar { it.uppercase(Locale("ru")) },
                    color = Muted,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = 1.2.sp
                )
                Text("Твой дневник", fontSize = 27.sp, fontWeight = FontWeight.Bold)
            }
            Spacer(Modifier.weight(1f))
            Box(
                Modifier
                    .clip(CircleShape)
                    .background(Raised)
                    .clickable(onClick = onOpenSettings)
                    .padding(13.dp)
            ) { Text("⚙", fontSize = 20.sp) }
        }

        Row(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            SummaryPill("МОЖНО СДЕЛАТЬ", activeCount.toString(), Modifier.weight(1f))
            SummaryPill("УРОКИ", "7", Modifier.weight(1f))
        }

        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SectionTitle("ДОМАШНИЕ ЗАДАНИЯ", "${tasks.size} ЗАДАНИЙ")
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
                verticalArrangement = Arrangement.spacedBy(9.dp),
                maxItemsInEachRow = 3
            ) {
                tasks.forEachIndexed { index, task ->
                    HomeworkBlob(task = task, index = index, onClick = { onToggleTask(task.id) })
                }
            }
            Text("Нажми на форму, чтобы отметить задание выполненным", color = Muted, fontSize = 11.sp)
        }

        WeekProgress()

        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SectionTitle("ОЦЕНКИ · СВЕЖИЕ", "${DemoData.grades.size} НОВЫЕ")
            DemoData.grades.take(2).forEach { GradeCard(it) }
        }

        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SectionTitle("БЛИЖАЙШИЕ УРОКИ", "РАСПИСАНИЕ")
            LessonPlan.weekdayLessons.take(3).forEach { LessonRow(it) }
        }

        AssistantFooter()
    }
}

@Composable
private fun SummaryPill(label: String, value: String, modifier: Modifier = Modifier) {
    Card(
        modifier = modifier,
        shape = RoundedCornerShape(18.dp),
        colors = CardDefaults.cardColors(containerColor = Panel)
    ) {
        Column(Modifier.padding(horizontal = 15.dp, vertical = 12.dp)) {
            Text(label, color = Muted, fontSize = 9.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp)
            Text(value, fontSize = 22.sp, fontWeight = FontWeight.Bold, color = Mint)
        }
    }
}

@Composable
private fun SectionTitle(title: String, detail: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(title, fontSize = 11.sp, letterSpacing = 1.5.sp, fontWeight = FontWeight.Bold, color = Color.White)
        Spacer(Modifier.weight(1f))
        Text(detail, color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun HomeworkBlob(task: HomeworkItem, index: Int, onClick: () -> Unit) {
    val transition = rememberInfiniteTransition(label = "homework-${task.id}")
    val sway by transition.animateFloat(
        initialValue = -1f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 2500 + (index * 170), easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse
        ),
        label = "sway"
    )
    val blobShape = RoundedCornerShape(
        topStart = (39 + index % 4 * 3).dp,
        topEnd = (43 - index % 3 * 3).dp,
        bottomEnd = (38 + index % 4 * 3).dp,
        bottomStart = (45 - index % 3 * 2).dp
    )
    Column(
        modifier = Modifier
            .width(96.dp)
            .graphicsLayer {
                translationX = sin(sway + index) * 2.6f
                translationY = cos(sway + index) * 3.2f
                rotationZ = sway * 1.4f
            }
            .clip(blobShape)
            .background(if (task.done) Color(0xFF656B67) else Color(0xFF9A9C9A))
            .clickable(onClick = onClick)
            .padding(horizontal = 8.dp, vertical = 18.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Text(
            task.subject,
            color = Color(0xFF111614),
            fontSize = 13.sp,
            fontWeight = FontWeight.ExtraBold,
            textAlign = TextAlign.Center,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
        Spacer(Modifier.height(4.dp))
        Text(
            if (task.done) "готово" else task.due,
            color = Color(0xFF202522),
            fontSize = 10.sp,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center
        )
    }
}

@Composable
private fun WeekProgress() {
    Card(
        colors = CardDefaults.cardColors(containerColor = Panel),
        shape = RoundedCornerShape(20.dp)
    ) {
        Column(Modifier.fillMaxWidth().padding(15.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("УЧЕБНЫЕ НЕДЕЛИ", fontWeight = FontWeight.Bold, fontSize = 10.sp, letterSpacing = 1.4.sp)
                Spacer(Modifier.weight(1f))
                Text("12 осталось · пример", color = Mint, fontSize = 11.sp, fontWeight = FontWeight.Bold)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                repeat(17) { index ->
                    val dotTransition = rememberInfiniteTransition(label = "week-dot-$index")
                    val alpha by dotTransition.animateFloat(
                        initialValue = 0.42f,
                        targetValue = if (index % 3 == 0) 1f else 0.76f,
                        animationSpec = infiniteRepeatable(tween(1400 + index * 75), RepeatMode.Reverse),
                        label = "dot-alpha"
                    )
                    Box(
                        Modifier
                            .weight(1f)
                            .height(7.dp)
                            .clip(CircleShape)
                            .background(if (index < 5) Mint.copy(alpha = alpha) else Muted.copy(alpha = 0.22f))
                    )
                }
            }
        }
    }
}

@Composable
private fun GradeCard(item: GradeItem) {
    Card(
        colors = CardDefaults.cardColors(containerColor = Panel),
        shape = RoundedCornerShape(18.dp)
    ) {
        Row(
            Modifier.fillMaxWidth().padding(15.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(item.date.uppercase(Locale("ru")), color = Muted, fontSize = 9.sp, letterSpacing = 1.sp)
                Text(item.subject, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                Text(item.note, color = Muted, fontSize = 12.sp)
            }
            Text(item.grade, color = Mint, fontWeight = FontWeight.ExtraBold, fontSize = 28.sp)
        }
    }
}

@Composable
private fun LessonRow(lesson: Lesson) {
    Card(
        colors = CardDefaults.cardColors(containerColor = Panel),
        shape = RoundedCornerShape(16.dp)
    ) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(Modifier.size(4.dp, 32.dp).clip(CircleShape).background(Color(lesson.colorHex)))
            Spacer(Modifier.width(10.dp))
            Text(lesson.start, color = Muted, fontSize = 12.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.width(10.dp))
            Text(lesson.subject, color = Color.White, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            Text(lesson.room, color = Blue, fontWeight = FontWeight.Bold, fontSize = 12.sp)
        }
    }
}

@Composable
private fun AssistantFooter() {
    Card(
        colors = CardDefaults.cardColors(containerColor = Raised),
        shape = RoundedCornerShape(24.dp)
    ) {
        Row(
            Modifier.fillMaxWidth().padding(17.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(Modifier.size(42.dp).clip(CircleShape).background(Panel), contentAlignment = Alignment.Center) {
                Text("✳", color = Mint, fontSize = 23.sp)
            }
            Spacer(Modifier.width(12.dp))
            Column {
                Text("Ассистент", fontSize = 17.sp, fontWeight = FontWeight.Bold)
                Text("Помощник появится в одном из следующих обновлений", color = Muted, fontSize = 10.sp)
            }
        }
    }
}

@Composable
private fun HomeworkScreen(
    tasks: List<HomeworkItem>,
    onToggleTask: (Int) -> Unit,
    modifier: Modifier = Modifier
) {
    ScreenColumn(modifier) {
        Text("Домашние задания", fontSize = 26.sp, fontWeight = FontWeight.Bold)
        Text("${tasks.count { !it.done }} осталось выполнить", color = Mint)
        tasks.forEach { task ->
            Card(
                modifier = Modifier.fillMaxWidth().clickable { onToggleTask(task.id) },
                colors = CardDefaults.cardColors(containerColor = Panel),
                shape = RoundedCornerShape(18.dp)
            ) {
                Row(Modifier.padding(15.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        Modifier.size(12.dp).clip(CircleShape)
                            .background(if (task.done) Muted else Mint)
                    )
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(task.subject, fontWeight = FontWeight.Bold)
                        Text(task.details, color = Muted, fontSize = 12.sp)
                    }
                    Text(if (task.done) "✓" else task.due, color = Mint, fontSize = 12.sp)
                }
            }
        }
    }
}

@Composable
private fun LessonsScreen(modifier: Modifier = Modifier) {
    ScreenColumn(modifier) {
        Text("Расписание", fontSize = 26.sp, fontWeight = FontWeight.Bold)
        Text("Демонстрационное расписание · 7 уроков", color = Muted, fontSize = 12.sp)
        LessonPlan.weekdayLessons.forEach { LessonRow(it) }
        Text("Время уроков и кабинеты можно будет настроить в параметрах расписания.", color = Muted, fontSize = 12.sp)
    }
}

@Composable
private fun GradesScreen(modifier: Modifier = Modifier) {
    ScreenColumn(modifier) {
        Text("Оценки", fontSize = 26.sp, fontWeight = FontWeight.Bold)
        Text("Последние результаты", color = Muted, fontSize = 12.sp)
        DemoData.grades.forEach { GradeCard(it) }
    }
}
