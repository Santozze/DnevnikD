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
import androidx.compose.foundation.BorderStroke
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
import androidx.compose.material3.Button
import androidx.compose.material3.Divider
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.graphics.Brush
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
    var showSchool by remember { mutableStateOf(false) }
    var showTaskEditor by remember { mutableStateOf(false) }
    var editingTask by remember { mutableStateOf<HomeworkItem?>(null) }
    var showAssistant by remember { mutableStateOf(false) }

    fun openTask(task: HomeworkItem?) {
        editingTask = task
        showTaskEditor = true
    }

    Scaffold(
        containerColor = Night,
        floatingActionButton = {
            FloatingActionButton(
                onClick = { openTask(null) },
                containerColor = Mint,
                contentColor = Night
            ) { Text("+", fontSize = 28.sp, fontWeight = FontWeight.Bold) }
        },
        bottomBar = {
            NavigationBar(containerColor = Panel, contentColor = Color.White) {
                AppTab.values().forEach { tab ->
                    NavigationBarItem(
                        selected = selectedTab == tab && !showSchool,
                        onClick = { selectedTab = tab; showSchool = false },
                        icon = { Text(tab.symbol, fontSize = 21.sp, fontWeight = FontWeight.Bold) },
                        label = { Text(tab.title, fontWeight = FontWeight.SemiBold) }
                    )
                }
            }
        }
    ) { inset ->
        if (showSchool) {
            MySchoolScreen(onBack = { showSchool = false }, modifier = Modifier.padding(inset))
        } else when (selectedTab) {
            AppTab.HOME -> HomeScreen(
                tasks = tasks,
                onOpenTask = ::openTask,
                onOpenSettings = { showSettings = true },
                onOpenAssistant = { showAssistant = true },
                modifier = Modifier.padding(inset)
            )
            AppTab.HOMEWORK -> HomeworkScreen(
                tasks = tasks,
                onOpenTask = ::openTask,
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
            title = { Text("Настройки Dnevnik", fontWeight = FontWeight.Bold) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text("Моя школа", fontWeight = FontWeight.SemiBold)
                    Text("Подключение и синхронизация с электронным дневником ещё не реализованы в Android-версии.", color = Muted)
                    Text("Расписание в этой сборке демонстрационное.", color = Muted)
                }
            },
            confirmButton = {
                TextButton(onClick = { showSettings = false; showSchool = true }) { Text("Моя школа") }
            },
            dismissButton = { TextButton(onClick = { showSettings = false }) { Text("Закрыть") } }
        )
    }

    if (showTaskEditor) {
        TaskEditorDialog(
            task = editingTask,
            onDismiss = { showTaskEditor = false },
            onSave = { updated ->
                tasks = if (editingTask == null) tasks + updated else tasks.map { if (it.id == updated.id) updated else it }
                showTaskEditor = false
            },
            onDelete = { id ->
                tasks = tasks.filterNot { it.id == id }
                showTaskEditor = false
            }
        )
    }

    if (showAssistant) {
        AlertDialog(
            onDismissRequest = { showAssistant = false },
            containerColor = Panel,
            title = { Text("Ассистент") },
            text = { Text("Экран ассистента пока не подключён в Android-версии. Контекстное оформление и место для него подготовлены.") },
            confirmButton = { TextButton(onClick = { showAssistant = false }) { Text("Понятно") } }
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
    onOpenTask: (HomeworkItem) -> Unit,
    onOpenSettings: () -> Unit,
    onOpenAssistant: () -> Unit,
    modifier: Modifier = Modifier
) {
    val active = tasks.filterNot { it.done }
    val overdue = active.count { it.due.contains("просроч") }
    val tomorrow = active.count { it.due.contains("1 дн") || it.due.contains("завтра") }
    val upcoming = LessonPlan.upcoming()
    ScreenColumn(modifier) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column {
                Text(
                    LocalDate.now().format(DateTimeFormatter.ofPattern("EEEE, d MMMM", Locale("ru")))
                        .replaceFirstChar { it.uppercase(Locale("ru")) },
                    color = Muted, fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.1.sp
                )
                Text("Твой дневник", fontSize = 29.sp, fontWeight = FontWeight.Bold)
            }
            Spacer(Modifier.weight(1f))
            androidx.compose.material3.IconButton(onClick = onOpenSettings) {
                Text("⚙", fontSize = 21.sp)
            }
        }

        LessonStatusCard(upcoming)
        AssistantFeatureCard(onClick = onOpenAssistant)

        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SectionTitle("ДОМАШНИЕ ЗАДАНИЯ", "${active.size} АКТИВНЫХ")
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(9.dp, Alignment.CenterHorizontally),
                verticalArrangement = Arrangement.spacedBy(10.dp),
                maxItemsInEachRow = 3
            ) {
                active.take(9).forEachIndexed { index, task ->
                    HomeworkBlob(task = task, index = index, onClick = { onOpenTask(task) })
                }
            }
            Text("Открой форму, чтобы изменить задание", color = Muted, fontSize = 11.sp)
        }

        DashboardStats(activeCount = active.size, tomorrowCount = tomorrow, overdueCount = overdue)
        NextDayCard(upcoming)
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SectionTitle("ОЦЕНКИ · СВЕЖИЕ", "${DemoData.grades.size} ЗАПИСИ")
            DemoData.grades.take(2).forEach { GradeCard(it) }
        }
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
            animation = tween(durationMillis = 4200 + index * 190, easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse
        ),
        label = "sway"
    )
    val shape = RoundedCornerShape(
        topStart = (27 + index % 3 * 5).dp,
        topEnd = (35 - index % 3 * 3).dp,
        bottomEnd = (28 + index % 4 * 4).dp,
        bottomStart = (36 - index % 4 * 2).dp
    )
    Column(
        modifier = Modifier
            .width(100.dp)
            .graphicsLayer {
                translationX = sin(sway + index) * 1.2f
                translationY = cos(sway + index) * 1.5f
            }
            .clip(shape)
            .background(
                if (task.done) Brush.linearGradient(listOf(Color(0xFF363D3A), Color(0xFF272E2B)))
                else Brush.linearGradient(listOf(Mint, Color(0xFF6FAEAA)))
            )
            .clickable(onClick = onClick)
            .padding(horizontal = 9.dp, vertical = 17.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Text(
            task.subject,
            color = if (task.done) Muted else Night,
            fontSize = 12.sp,
            fontWeight = FontWeight.ExtraBold,
            textAlign = TextAlign.Center,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
        Spacer(Modifier.height(5.dp))
        Text(
            if (task.done) "готово" else task.due,
            color = if (task.done) Muted else Night.copy(alpha = 0.78f),
            fontSize = 10.sp,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center
        )
    }
}

@Composable
private fun WeekProgress() {
    val today = LocalDate.now()
    val days = (0..6).map { today.with(java.time.DayOfWeek.MONDAY).plusDays(it.toLong()) }
    Card(colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(24.dp)) {
        Column(Modifier.fillMaxWidth().padding(17.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column {
                    Text("НЕДЕЛЯ", color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.4.sp)
                    Text("Ритм недели", fontSize = 17.sp, fontWeight = FontWeight.Bold)
                }
                Spacer(Modifier.weight(1f))
                Text("${today.format(DateTimeFormatter.ofPattern("w", Locale("ru")))} нед.", color = Mint, fontWeight = FontWeight.Bold)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                days.forEach { day ->
                    val current = day == today
                    Column(
                        Modifier.weight(1f).clip(RoundedCornerShape(15.dp))
                            .background(if (current) Mint else Raised).padding(vertical = 9.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Text(day.format(DateTimeFormatter.ofPattern("EE", Locale("ru"))).uppercase(Locale("ru")),
                            color = if (current) Night else Muted, fontSize = 9.sp, fontWeight = FontWeight.Bold)
                        Text(day.dayOfMonth.toString(), color = if (current) Night else Color.White, fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
    }
}

@Composable
private fun GradeCard(item: GradeItem) {
    Card(colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(20.dp)) {
        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(item.date.uppercase(Locale("ru")), color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp)
                Text(item.subject, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                Text(item.note, color = Muted, fontSize = 12.sp)
            }
            Box(
                Modifier.size(48.dp).clip(RoundedCornerShape(16.dp))
                    .background(Mint.copy(alpha = 0.16f)), contentAlignment = Alignment.Center
            ) { Text(item.grade, color = Mint, fontWeight = FontWeight.ExtraBold, fontSize = 22.sp) }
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
private fun AssistantFeatureCard(onClick: () -> Unit) {
    Card(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick),
        colors = CardDefaults.cardColors(containerColor = Raised),
        shape = RoundedCornerShape(24.dp),
        border = BorderStroke(1.dp, Mint.copy(alpha = 0.24f))
    ) {
        Row(Modifier.fillMaxWidth().padding(17.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(48.dp).clip(CircleShape).background(Brush.linearGradient(listOf(Mint, Blue))), contentAlignment = Alignment.Center) {
                Text("✳", color = Night, fontSize = 25.sp, fontWeight = FontWeight.Bold)
            }
            Spacer(Modifier.width(13.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text("Ассистент", fontSize = 17.sp, fontWeight = FontWeight.Bold)
                Text("Помощник для учёбы и заданий", color = Muted, fontSize = 11.sp)
            }
            Text("↗", color = Night, fontSize = 19.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.clip(CircleShape).background(Mint).padding(horizontal = 12.dp, vertical = 7.dp))
        }
    }
}

@Composable
private fun HomeworkScreen(
    tasks: List<HomeworkItem>,
    onOpenTask: (HomeworkItem) -> Unit,
    modifier: Modifier = Modifier
) {
    var filter by remember { mutableStateOf("Активные") }
    val visible = when (filter) {
        "Готово" -> tasks.filter { it.done }
        "Все" -> tasks
        else -> tasks.filterNot { it.done }
    }
    ScreenColumn(modifier) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column {
                Text("ЗАДАНИЯ", color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.5.sp)
                Text("Домашка", fontSize = 30.sp, fontWeight = FontWeight.Bold)
            }
            Spacer(Modifier.weight(1f))
            Text("${visible.size}", color = Mint, fontSize = 28.sp, fontWeight = FontWeight.Bold)
        }
        Text("${tasks.count { !it.done }} осталось выполнить", color = Muted)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("Активные", "Все", "Готово").forEach { option ->
                FilterChip(selected = filter == option, onClick = { filter = option }, label = { Text(option) })
            }
        }
        if (visible.isEmpty()) {
            EmptyStateCard("Здесь пока пусто", "Добавь задание кнопкой «+»", "checklist")
        } else {
            visible.groupBy { it.due }.forEach { (due, items) ->
                Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(due.uppercase(Locale("ru")), color = Muted, fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.1.sp)
                        Spacer(Modifier.weight(1f))
                        Text(items.size.toString(), color = Mint, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    }
                    items.forEach { task -> HomeworkListCard(task, onClick = { onOpenTask(task) }) }
                }
            }
        }
    }
}

@Composable
private fun LessonsScreen(modifier: Modifier = Modifier) {
    ScreenColumn(modifier) {
        Text("РАСПИСАНИЕ", color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.5.sp)
        Text("Уроки", fontSize = 30.sp, fontWeight = FontWeight.Bold)
        Card(colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(22.dp)) {
            Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Text("Демонстрационное расписание", color = Mint, fontWeight = FontWeight.Bold)
                Text("Время и кабинеты приведены как пример. Подключение школьного расписания ещё не настроено.", color = Muted, fontSize = 12.sp)
            }
        }
        LessonPlan.weekdayLessons.forEachIndexed { index, lesson ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.width(34.dp).height(34.dp).clip(RoundedCornerShape(11.dp)).background(Raised), contentAlignment = Alignment.Center) {
                    Text((index + 1).toString(), color = Mint, fontWeight = FontWeight.Bold)
                }
                Spacer(Modifier.width(9.dp))
                LessonRow(lesson)
            }
        }
    }
}

@Composable
private fun GradesScreen(modifier: Modifier = Modifier) {
    var grouping by remember { mutableStateOf("По предметам") }
    val numeric = DemoData.grades.mapNotNull { it.grade.toDoubleOrNull() }
    val average = if (numeric.isNotEmpty()) numeric.average() else 0.0
    ScreenColumn(modifier) {
        Text("ОЦЕНКИ", color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.5.sp)
        Text("Успеваемость", fontSize = 30.sp, fontWeight = FontWeight.Bold)
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            SummaryTile("Записей", DemoData.grades.size.toString(), Modifier.weight(1f))
            SummaryTile("Средний балл", String.format(Locale("ru"), "%.2f", average), Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("По предметам", "По датам").forEach { option ->
                FilterChip(selected = grouping == option, onClick = { grouping = option }, label = { Text(option) })
            }
        }
        val ordered = if (grouping == "По датам") DemoData.grades.sortedBy { it.date } else DemoData.grades.sortedBy { it.subject }
        ordered.forEach { GradeCard(it) }
    }
}


@Composable
private fun LessonStatusCard(upcoming: ru.santozze.dnevnik.data.UpcomingLesson) {
    Card(colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(24.dp)) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(8.dp).clip(CircleShape).background(Mint))
                Spacer(Modifier.width(8.dp))
                Text(if (upcoming.isTomorrow) "Уроки на сегодня завершены" else "Следующий урок", color = Mint, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.weight(1f))
                Text(if (upcoming.isTomorrow) "ЗАВТРА" else upcoming.lesson.start, color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold)
            }
            Text(upcoming.lesson.subject, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Text("${upcoming.lesson.start}–${upcoming.lesson.end}  ·  каб. ${upcoming.lesson.room}", color = Muted, fontSize = 12.sp)
        }
    }
}

@Composable
private fun DashboardStats(activeCount: Int, tomorrowCount: Int, overdueCount: Int) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Card(Modifier.weight(1f), colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(22.dp)) {
            Column(Modifier.fillMaxWidth().padding(15.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                Text("АКТИВНО", color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp)
                Text(activeCount.toString(), color = Mint, fontSize = 34.sp, fontWeight = FontWeight.Bold)
                Text("заданий", color = Muted, fontSize = 11.sp)
            }
        }
        Card(Modifier.weight(1f), colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(22.dp)) {
            Column(Modifier.fillMaxWidth().padding(15.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                StatLine("К следующему дню", tomorrowCount)
                Divider(color = Muted.copy(alpha = 0.18f))
                StatLine("Просрочено", overdueCount)
            }
        }
    }
}

@Composable
private fun StatLine(label: String, value: Int) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = Muted, fontSize = 11.sp, modifier = Modifier.weight(1f))
        Text(value.toString(), color = Color.White, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun NextDayCard(upcoming: ru.santozze.dnevnik.data.UpcomingLesson) {
    Card(colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(22.dp)) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(11.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("БЛИЖАЙШИЙ УЧЕБНЫЙ ДЕНЬ", color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp)
                Spacer(Modifier.weight(1f))
                Text(if (upcoming.isTomorrow) "Завтра" else "Сегодня", color = Mint, fontWeight = FontWeight.Bold, fontSize = 11.sp)
            }
            Text(upcoming.lesson.subject + (upcoming.following?.let { " · ${it.subject}" } ?: ""), fontSize = 16.sp, fontWeight = FontWeight.Bold)
            Row(horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                LessonPlan.weekdayLessons.take(4).forEach { lesson ->
                    Text("${lesson.number} · ${lesson.subject.take(4)}", color = Muted, fontSize = 10.sp,
                        modifier = Modifier.clip(RoundedCornerShape(10.dp)).background(Raised).padding(horizontal = 8.dp, vertical = 6.dp))
                }
            }
        }
    }
}

@Composable
private fun HomeworkListCard(task: HomeworkItem, onClick: () -> Unit) {
    Card(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick),
        colors = CardDefaults.cardColors(containerColor = Panel),
        shape = RoundedCornerShape(20.dp),
        border = BorderStroke(1.dp, Muted.copy(alpha = 0.12f))
    ) {
        Row(Modifier.fillMaxWidth().padding(15.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(38.dp).clip(RoundedCornerShape(13.dp)).background(if (task.done) Raised else Mint.copy(alpha = 0.15f)), contentAlignment = Alignment.Center) {
                Text(if (task.done) "✓" else "•", color = if (task.done) Muted else Mint, fontSize = 19.sp, fontWeight = FontWeight.Bold)
            }
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(task.subject, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                Text(task.details, color = Muted, fontSize = 12.sp, maxLines = 3, overflow = TextOverflow.Ellipsis)
                Text(if (task.done) "ВЫПОЛНЕНО" else task.due.uppercase(Locale("ru")), color = Mint, fontSize = 9.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.8.sp)
            }
            Text("›", color = Muted, fontSize = 25.sp)
        }
    }
}

@Composable
private fun SummaryTile(title: String, value: String, modifier: Modifier = Modifier) {
    Card(modifier, colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(20.dp)) {
        Column(Modifier.padding(15.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            Text(title, color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold)
            Text(value, color = Mint, fontSize = 23.sp, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun EmptyStateCard(title: String, detail: String, symbol: String) {
    Card(colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(22.dp)) {
        Column(Modifier.fillMaxWidth().padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(symbol, color = Mint, fontSize = 25.sp)
            Text(title, fontWeight = FontWeight.Bold)
            Text(detail, color = Muted, fontSize = 12.sp, textAlign = TextAlign.Center)
        }
    }
}

@Composable
private fun TaskEditorDialog(
    task: HomeworkItem?,
    onDismiss: () -> Unit,
    onSave: (HomeworkItem) -> Unit,
    onDelete: (Int) -> Unit
) {
    var subject by remember(task?.id) { mutableStateOf(task?.subject ?: "Математика") }
    var details by remember(task?.id) { mutableStateOf(task?.details ?: "") }
    var due by remember(task?.id) { mutableStateOf(task?.due ?: "сегодня") }
    var done by remember(task?.id) { mutableStateOf(task?.done ?: false) }
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = Panel,
        title = { Text(task?.let { "Изменить задание" } ?: "Новое задание", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedTextField(value = subject, onValueChange = { subject = it }, label = { Text("Предмет") }, singleLine = true)
                OutlinedTextField(value = details, onValueChange = { details = it }, label = { Text("Что задали") }, minLines = 2)
                Text("Срок", color = Muted, fontWeight = FontWeight.Bold)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("сегодня", "завтра", "через 2 дн.").forEach { value ->
                        FilterChip(selected = due == value, onClick = { due = value }, label = { Text(value, fontSize = 10.sp) })
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Отметить выполненным", modifier = Modifier.weight(1f))
                    androidx.compose.material3.Switch(checked = done, onCheckedChange = { done = it })
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                val id = task?.id ?: (System.currentTimeMillis() % Int.MAX_VALUE).toInt()
                onSave(HomeworkItem(id, subject.trim().ifEmpty { "Предмет" }, due, details.trim(), done))
            }, enabled = subject.isNotBlank()) { Text("Сохранить") }
        },
        dismissButton = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (task != null) TextButton(onClick = { onDelete(task.id) }) { Text("Удалить", color = Color(0xFFFF9A9A)) }
                TextButton(onClick = onDismiss) { Text("Отмена") }
            }
        }
    )
}

@Composable
private fun MySchoolScreen(onBack: () -> Unit, modifier: Modifier = Modifier) {
    ScreenColumn(modifier) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            androidx.compose.material3.IconButton(onClick = onBack) { Text("‹", fontSize = 30.sp) }
            Text("Моя школа", fontSize = 28.sp, fontWeight = FontWeight.Bold)
        }
        Card(colors = CardDefaults.cardColors(containerColor = Panel), shape = RoundedCornerShape(22.dp)) {
            Column(Modifier.fillMaxWidth().padding(18.dp), verticalArrangement = Arrangement.spacedBy(9.dp)) {
                Text("Школьный профиль", color = Mint, fontWeight = FontWeight.Bold)
                Text("Пока не подключён", fontSize = 20.sp, fontWeight = FontWeight.Bold)
                Text("Android-версия ещё не синхронизируется с Госуслугами или МЭШ. Здесь появятся профиль, класс и время последнего обновления после подключения.", color = Muted, fontSize = 12.sp)
            }
        }
        EmptyStateCard("Данные школы ещё не подключены", "Оценки, домашние задания и расписание будут отображаться здесь после реализации авторизации.", "school")
    }
}
