package ru.santozze.dnevnik

import android.os.Bundle
import android.content.Context
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.foundation.layout.*
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.painterResource
import androidx.compose.foundation.Image
import androidx.compose.foundation.horizontalScroll
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.glance.appwidget.GlanceAppWidgetManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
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
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import ru.santozze.dnevnik.data.Lesson
import ru.santozze.dnevnik.data.ScheduleRepository
import ru.santozze.dnevnik.data.ScheduleRules
import ru.santozze.dnevnik.widget.NextLessonsWidget
import java.time.LocalDate
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

private val Night = Color(0xFF080808)
private val Muted = Color(0xFFC9C9C9)
private val Blue = Color(0xFFD4D4D4)
private val Panel = Color(0xFF171717)
private val Raised = Color(0xFF303030)
private val Mint = Color(0xFFF4F4F4)
private val Tile = Panel
private val rim: BorderStroke? = null

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            EsyDTheme {
                Box(Modifier.fillMaxSize()) {
                    EsyDApp()
                    if (savedInstanceState == null) EsyDIntro()
                }
            }
        }
    }
}

@Composable
private fun EsyDIntro() {
    val progress = remember { androidx.compose.animation.core.Animatable(0f) }
    var finished by remember { mutableStateOf(false) }
    androidx.compose.runtime.LaunchedEffect(Unit) {
        if (android.animation.ValueAnimator.areAnimatorsEnabled()) {
            progress.animateTo(1f, androidx.compose.animation.core.tween(1340,easing=LinearEasing))
        }
        finished = true
    }
    if (!finished) Box(Modifier.fillMaxSize().graphicsLayer {
        alpha = ((1f - progress.value) * 8).coerceIn(0f, 1f)
    }.background(Color.Black).clickable { finished = true }, contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(24.dp)) {
            MorphingSymbol(Modifier.size(124.dp)) { (progress.value*1.15f).coerceAtMost(1f) }
            Text("EsyD", fontSize=23.sp,letterSpacing=4.sp,color=Color.White,fontWeight=FontWeight.Bold,
                modifier=Modifier.graphicsLayer { alpha=((progress.value-.6f)*4).coerceIn(0f,1f) })
        }
    }
}

@Composable
private fun WeekStrip(selected: Int, onDay: (Int) -> Unit) {
    val monday = LocalDate.now().with(java.time.DayOfWeek.MONDAY)
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        (1..7).forEach { day ->
            val date = monday.plusDays(day.toLong() - 1)
            val chosen = day == selected
            val color = if (chosen) Night else Color.White
            Column(Modifier.weight(1f).clip(RoundedCornerShape(18.dp))
                .background(if (chosen) Mint else Color.Transparent)
                .clickable { onDay(day) }.padding(vertical = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                Text(date.format(DateTimeFormatter.ofPattern("EE", Locale("ru"))).uppercase(),
                    fontSize = 10.sp, fontWeight = FontWeight.Bold, color = color)
                Text(date.dayOfMonth.toString(), fontSize = 17.sp, fontWeight = FontWeight.Bold, color = color)
            }
        }
    }
}

private enum class AppTab(val title: String, val symbol: String) {
    HOME("Сегодня", "◈"), HOMEWORK("ДЗ", "☷"), LESSONS("Уроки", "▦"), GRADES("Оценки", "▥")
}

private fun dueLabel(value: String): String {
    val due = runCatching { LocalDate.parse(value) }.getOrNull() ?: return value
    val days = java.time.temporal.ChronoUnit.DAYS.between(LocalDate.now(), due).toInt()
    return when (days) {
        -1 -> "вчера"
        0 -> "сегодня"
        1 -> "завтра"
        else -> if (days < 0) "просрочено · ${due.format(DateTimeFormatter.ofPattern("d MMM", Locale("ru")))}"
                else "через ${days} дн. · ${due.format(DateTimeFormatter.ofPattern("d MMM", Locale("ru")))}"
    }
}

private fun gradeDateLabel(value: String): String =
    runCatching { LocalDate.parse(value).format(DateTimeFormatter.ofPattern("d MMM yyyy", Locale("ru"))) }
        .getOrDefault(value)

private fun attachmentDisplayName(context: android.content.Context, raw: String): String {
    val uri = Uri.parse(raw)
    val projection = arrayOf(OpenableColumns.DISPLAY_NAME)
    return runCatching {
        context.contentResolver.query(uri, projection, null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (index >= 0) cursor.getString(index)?.takeIf { it.isNotBlank() } else null
            } else null
        }
    }.getOrNull() ?: uri.lastPathSegment?.substringAfterLast('/')?.takeIf { it.isNotBlank() } ?: "Файл"
}

private fun openHomeworkAttachment(context: android.content.Context, raw: String) {
    val uri = Uri.parse(raw)
    val mime = runCatching { context.contentResolver.getType(uri) }.getOrNull() ?: "*/*"
    val intent = Intent(Intent.ACTION_VIEW).setDataAndType(uri, mime)
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    runCatching { context.startActivity(intent) }
        .onFailure { Toast.makeText(context, "Не удалось открыть файл: ${it.localizedMessage}", Toast.LENGTH_LONG).show() }
}

private fun refreshScheduleWidget(context: android.content.Context) {
    CoroutineScope(Dispatchers.IO).launch {
        runCatching {
            val manager = GlanceAppWidgetManager(context)
            manager.getGlanceIds(NextLessonsWidget::class.java).forEach { id ->
                NextLessonsWidget().update(context, id)
            }
        }
    }
}

@Composable
private fun EsyDTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = Mint, primaryContainer=Raised,onPrimaryContainer=Mint,
            onSecondary=Night,tertiary=Muted,onTertiary=Night,tertiaryContainer=Raised,onTertiaryContainer=Mint,
            surfaceTint=Color.White,outline=Muted,outlineVariant=Raised,
            surfaceContainer=Panel,surfaceContainerHigh=Raised,surfaceContainerHighest=Raised,
            surfaceContainerLow=Panel,surfaceContainerLowest=Night,surfaceBright=Raised,surfaceDim=Night,
            inverseSurface=Mint,inverseOnSurface=Night,inversePrimary=Panel,
            error=Color.White,onError=Night,errorContainer=Raised,onErrorContainer=Color.White,
            secondary = Blue,
            secondaryContainer = Raised,
            onSecondaryContainer = Mint,
            onPrimary = Night,
            surfaceVariant = Raised,
            onSurfaceVariant = Muted,
            background = Night,
            surface = Panel,
            onBackground = Color.White,
            onSurface = Color.White
        ),
        shapes=Shapes(small=RoundedCornerShape(14.dp),medium=RoundedCornerShape(18.dp),large=RoundedCornerShape(26.dp)),
        typography=Typography().let { it.copy(
            labelLarge=it.labelLarge.copy(fontFamily=FontFamily.Monospace),
            titleLarge=it.titleLarge.copy(fontWeight=FontWeight.Bold,letterSpacing=(-.6).sp)) },
        content = { androidx.compose.runtime.CompositionLocalProvider(androidx.compose.material3.LocalContentColor provides Color.White) { content() } }
    )
}

@Composable
private fun EsyDApp() {
    val context = LocalContext.current
    val repository = remember(context) { DiaryRepository(context) }
    val scheduleRepository = remember(context) { ScheduleRepository(context) }
    val backupManager = remember(context) { DiaryBackupManager(context) }
    var lessons by remember { mutableStateOf(scheduleRepository.load()) }
    var pendingBackup by remember { mutableStateOf<ByteArray?>(null) }
    var showBackupConfirmation by remember { mutableStateOf(false) }
    var backupStatus by remember { mutableStateOf("") }
    val exportBackup = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("application/json")
    ) { uri ->
        if (uri != null) {
            val result = runCatching {
                val bytes = backupManager.export()
                val output = context.contentResolver.openOutputStream(uri)
                    ?: error("Не удалось открыть файл для записи.")
                output.use { it.write(bytes) }
            }
            backupStatus = result.fold(
                onSuccess = { "Резервная копия сохранена." },
                onFailure = { "Не удалось создать копию: ${it.localizedMessage}" }
            )
        }
    }
    val importBackup = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) {
            val result = runCatching {
                val input = context.contentResolver.openInputStream(uri)
                    ?: error("Не удалось открыть выбранный файл.")
                input.use { it.readBytes() }
            }
            result.fold(
                onSuccess = { bytes ->
                    val validation = backupManager.validate(bytes)
                    if (validation.valid) {
                        pendingBackup = bytes
                        showBackupConfirmation = true
                        backupStatus = validation.message
                    } else {
                        backupStatus = validation.message
                    }
                },
                onFailure = { backupStatus = "Не удалось прочитать файл: ${it.localizedMessage}" }
            )
        }
    }
    var editingLesson by remember { mutableStateOf<Lesson?>(null) }
    var editingWeekday by remember { mutableStateOf(LocalDate.now().dayOfWeek.value) }
    var showLessonEditor by remember { mutableStateOf(false) }
    var selectedTab by rememberSaveable { mutableStateOf(AppTab.HOME) }
    var tasks by remember { mutableStateOf(repository.loadHomework()) }
    var trashTasks by remember { mutableStateOf(repository.loadTrash()) }
    var grades by remember { mutableStateOf(repository.loadGrades()) }
    var gradeScale by remember { mutableStateOf(repository.loadGradeScale()) }
    var gradeHistory by remember { mutableStateOf(repository.loadGradeHistory()) }
    var showGradeHistory by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }
    var showSchool by rememberSaveable { mutableStateOf(false) }
    var showOnboarding by rememberSaveable { mutableStateOf(!context.getSharedPreferences("appearance", Context.MODE_PRIVATE).getBoolean("onboarding_complete", false)) }
    var onboardingPage by rememberSaveable { mutableIntStateOf(0) }
    var onboardingSchoolStep by rememberSaveable { mutableStateOf(false) }
    var checkSchool by remember { mutableStateOf(false) }
    androidx.compose.runtime.LaunchedEffect(Unit) { checkSchool=needsSchoolAttention(context) }
    var showTaskEditor by remember { mutableStateOf(false) }
    var editingTask by remember { mutableStateOf<HomeworkItem?>(null) }
    var showGradeEditor by remember { mutableStateOf(false) }
    var editingGrade by remember { mutableStateOf<GradeRecord?>(null) }
    var showAssistant by remember { mutableStateOf(false) }
    var selectedDay by rememberSaveable { mutableStateOf(LocalDate.now().dayOfWeek.value) }

    fun openTask(task: HomeworkItem?) {
        editingTask = task
        showTaskEditor = true
    }
    fun openGrade(grade: GradeRecord?) {
        editingGrade = grade
        showGradeEditor = true
    }
    fun openLesson(lesson: Lesson?, weekday: Int) {
        editingLesson = lesson
        editingWeekday = weekday
        showLessonEditor = true
    }
    fun saveLesson(updated: Lesson) {
        val next = lessons.filterNot {
            it.id == updated.id || (it.weekday == updated.weekday && it.number == updated.number)
        } + updated
        lessons = ScheduleRules.normalize(next)
        scheduleRepository.save(lessons)
        showLessonEditor = false
        refreshScheduleWidget(context)
    }
    fun deleteLesson(id: String) {
        lessons = lessons.filterNot { it.id == id }
        scheduleRepository.save(lessons)
        showLessonEditor = false
        refreshScheduleWidget(context)
    }
    fun copyPreviousDay(targetDay: Int) {
        if (targetDay !in 2..7) return
        val source = ScheduleRules.forWeekday(lessons, targetDay - 1)
        if (source.isEmpty()) return
        val copies = source.map { it.copy(weekday = targetDay, id = java.util.UUID.randomUUID().toString()) }
        lessons = ScheduleRules.normalize(lessons.filterNot { it.weekday == targetDay } + copies)
        scheduleRepository.save(lessons)
        refreshScheduleWidget(context)
    }

    androidx.activity.compose.BackHandler(enabled=showSchool) {
        showSchool=false
        if (onboardingSchoolStep) { onboardingSchoolStep=false; showOnboarding=true }
    }
    Scaffold(
        modifier = Modifier.background(Night),
        containerColor = Color.Transparent,
        contentColor = Color.White,
        bottomBar = {
            Row(Modifier.navigationBarsPadding().padding(horizontal=10.dp,vertical=6.dp).fillMaxWidth(),
                horizontalArrangement=Arrangement.spacedBy(8.dp),verticalAlignment=Alignment.CenterVertically) {
            BoxWithConstraints(Modifier.weight(1f).clip(RoundedCornerShape(32.dp)).background(Panel).padding(4.dp)) {
                val slot = maxWidth/4
                val x by animateDpAsState(slot*selectedTab.ordinal,spring(dampingRatio=.82f),label="Morphing Navigation")
                if(!showSchool) Box(Modifier.offset(x=x).width(slot).height(52.dp).clip(CircleShape).background(Mint))
                Row {
                    AppTab.entries.forEach { tab ->
                        val active = tab==selectedTab && !showSchool
                        val ink by animateColorAsState(if(active) Night else Color.White,label="Tab ink")
                        Column(Modifier.width(slot).height(52.dp).clip(CircleShape).clickable {
                            selectedTab=tab
                            showSchool=false
                        }.semantics { selected=active },horizontalAlignment=Alignment.CenterHorizontally,
                            verticalArrangement=Arrangement.Center) {
                            Text(tab.symbol,color=ink,fontSize=18.sp,lineHeight=20.sp)
                            Text(tab.title,color=ink,fontSize=11.sp,lineHeight=15.sp,maxLines=1,overflow=TextOverflow.Ellipsis)
                        }
                    }
                }
            }
            if(!showSchool) FloatingActionButton(
                modifier=Modifier.size(50.dp).semantics { contentDescription="Добавить" },shape=CircleShape,
                onClick={
                    when(selectedTab) {
                        AppTab.GRADES -> openGrade(null)
                        AppTab.LESSONS -> openLesson(null,selectedDay)
                        else -> openTask(null)
                    }
                },containerColor=Mint,contentColor=Night
            ) { Text("+",fontSize=27.sp) }
            }
        }
    ) { inset ->
        Crossfade(targetState=if(showSchool) null else selectedTab, animationSpec=tween(220),label="Flow Transition") { route ->
        if (route==null) {
            MySchoolScreen(onBack = {
                showSchool = false
                if (onboardingSchoolStep) { onboardingSchoolStep=false; showOnboarding=true }
            }, modifier = Modifier.padding(inset))
        } else when (route) {
            AppTab.HOME -> HomeScreen(
                tasks = tasks,
                grades = grades,
                lessons = lessons,
                onOpenTask = ::openTask,
                onEditGrade = ::openGrade,
                onOpenSettings = { showSettings = true },
                schoolWarning=checkSchool,
                onSchool={checkSchool=false;showSchool=true},
                onDay = { selectedDay = it; selectedTab = AppTab.LESSONS },
                onTasks = { selectedTab = AppTab.HOMEWORK },
                onGrades = { selectedTab = AppTab.GRADES },
                onOpenAssistant = { showAssistant = true },
                modifier = Modifier.padding(inset)
            )
            AppTab.HOMEWORK -> HomeworkScreen(
                tasks = tasks,
                trash = trashTasks,
                onOpenTask = ::openTask,
                onRestoreTask = { id ->
                    if (repository.restoreHomework(id)) {
                        tasks = repository.loadHomework()
                        trashTasks = repository.loadTrash()
                    }
                },
                onPurgeTask = { id ->
                    if (repository.permanentlyDeleteHomework(id)) {
                        trashTasks = repository.loadTrash()
                    }
                },
                modifier = Modifier.padding(inset)
            )
            AppTab.LESSONS -> LessonsScreen(
                lessons = lessons,
                onEditLesson = ::openLesson,
                onCopyPreviousDay = ::copyPreviousDay,
                selectedDay = selectedDay, onDay = { selectedDay = it },
                modifier = Modifier.padding(inset)
            )
            AppTab.GRADES -> GradesScreen(
                grades = grades,
                scale = gradeScale,
                onScaleChange = { gradeScale = it; repository.saveGradeScale(it) },
                onOpenGrade = ::openGrade,
                onOpenHistory = {
                    gradeHistory = repository.loadGradeHistory()
                    showGradeHistory = true
                },
                modifier = Modifier.padding(inset)
            )
        }
    }

    }
    if (showSettings) {
        AlertDialog(
            onDismissRequest = { showSettings = false },
            containerColor = Panel,
            icon = { MorphingSymbol(Modifier.size(27.dp)) },
            title = { Text("Настройки EsyD", fontWeight = FontWeight.Bold) },
            text = {
                Column(
                    Modifier.fillMaxWidth().heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Box(Modifier.fillMaxWidth().height(78.dp).clip(RoundedCornerShape(18.dp))) {
                        FlowBackground()
                        Text("RADIAL FLOW   /   1.0",fontFamily=FontFamily.Monospace,modifier=Modifier.padding(12.dp),fontSize=11.sp)
                    }
                    Text("Оформление", fontWeight = FontWeight.SemiBold)
                    Text("Единый стиль EsyD · чёткие поверхности и плавная навигация.", color = Muted)
                    Text("Моя школа", fontWeight = FontWeight.SemiBold)
                    Text("Подключите профиль «Сетевого города» в разделе «Моя школа».", color = Muted)
                    Text("Расписание хранится на устройстве. Подключение школьной синхронизации ещё не настроено.", color = Muted)
                    Divider(color = Muted.copy(alpha = 0.18f))
                    Text("Резервные копии", fontWeight = FontWeight.SemiBold)
                    Text(
                        "Копия включает оценки, историю, домашние задания, корзину и расписание. Файл содержит личные школьные данные — храни его в безопасном месте.",
                        color = Muted,
                        fontSize = 12.sp
                    )
                    TextButton(onClick = {
                        exportBackup.launch("EsyD-backup-${LocalDate.now()}.json")
                    }) { Text("Экспортировать резервную копию") }
                    TextButton(onClick = {
                        importBackup.launch(arrayOf("application/json", "text/plain"))
                    }) { Text("Восстановить из файла") }
                    if (backupStatus.isNotBlank()) {
                        Text(backupStatus, color = Mint, fontSize = 11.sp)
                    }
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
                repository.saveHomework(tasks)
                tasks = repository.loadHomework()
                trashTasks = repository.loadTrash()
                showTaskEditor = false
            },
            onDelete = { id ->
                repository.moveHomeworkToTrash(id)
                tasks = repository.loadHomework()
                trashTasks = repository.loadTrash()
                showTaskEditor = false
            }
        )
    }

    if (showLessonEditor) {
        LessonEditorDialog(
            lesson = editingLesson,
            weekday = editingWeekday,
            onDismiss = { showLessonEditor = false },
            onSave = ::saveLesson,
            onDelete = { lesson -> deleteLesson(lesson.id) }
        )
    }

    if (showGradeEditor) {
        GradeEditorDialog(
            grade = editingGrade,
            onDismiss = { showGradeEditor = false },
            onSave = { updated ->
                grades = if (editingGrade == null) grades + updated else grades.map { if (it.id == updated.id) updated else it }
                repository.saveGrades(grades)
                showGradeEditor = false
            },
            onDelete = { id ->
                grades = grades.filterNot { it.id == id }
                repository.saveGrades(grades)
                showGradeEditor = false
            }
        )
    }

    if (showBackupConfirmation && pendingBackup != null) {
        AlertDialog(
            onDismissRequest = {
                showBackupConfirmation = false
                pendingBackup = null
            },
            containerColor = Panel,
            icon = { MorphingSymbol(Modifier.size(27.dp)) },
            title = { Text("Восстановить резервную копию?") },
            text = {
                Text(
                    "Текущие оценки, задания и расписание будут заменены содержимым выбранной копии. Перед этим файл уже прошёл проверку формата и целостности записей.",
                    color = Muted
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    val bytes = pendingBackup
                    if (bytes != null) {
                        val result = backupManager.restore(bytes)
                        backupStatus = result.message
                        if (result.success) {
                            tasks = repository.loadHomework()
                            trashTasks = repository.loadTrash()
                            grades = repository.loadGrades()
                            gradeScale = repository.loadGradeScale()
                            gradeHistory = repository.loadGradeHistory()
                            lessons = scheduleRepository.load()
                            refreshScheduleWidget(context)
                        }
                    }
                    showBackupConfirmation = false
                    pendingBackup = null
                    showSettings = true
                }) { Text("Восстановить") }
            },
            dismissButton = {
                TextButton(onClick = {
                    showBackupConfirmation = false
                    pendingBackup = null
                }) { Text("Отмена") }
            }
        )
    }

    if (showGradeHistory) {
        GradeHistoryDialog(
            entries = gradeHistory,
            activeGradeIds = grades.mapTo(mutableSetOf()) { it.id },
            onDismiss = { showGradeHistory = false },
            onRestore = { changeId ->
                if (repository.restoreDeletedGrade(changeId)) {
                    grades = repository.loadGrades()
                    gradeHistory = repository.loadGradeHistory()
                }
            }
        )
    }

    if (showOnboarding) {
        EsyDOnboarding(
            page = onboardingPage,
            onConnect = { onboardingPage = 1; onboardingSchoolStep = true; showOnboarding = false; showSchool = true },
            onNext = {
                if (onboardingPage >= 5) {
                    showOnboarding = false
                    context.getSharedPreferences("appearance", Context.MODE_PRIVATE).edit().putBoolean("onboarding_complete", true).apply()
                } else onboardingPage++
            },
            onSkip = {
                showOnboarding = false
                context.getSharedPreferences("appearance", Context.MODE_PRIVATE).edit().putBoolean("onboarding_complete", true).apply()
            }
        )
    }

    if (showAssistant) {
        AlertDialog(
            onDismissRequest = { showAssistant = false },
            containerColor = Panel,
            icon = { MorphingSymbol(Modifier.size(27.dp)) },
            title = { Text("Ассистент") },
            text = {
                Column(verticalArrangement=Arrangement.spacedBy(12.dp)) {
                    Box(Modifier.fillMaxWidth().height(90.dp).clip(RoundedCornerShape(18.dp))) {
                        FlowBackground()
                        Text("EsyD",modifier=Modifier.padding(16.dp),fontSize=21.sp)
                    }
                    Text("Ассистент на Android пока недоступен. Данные дневника не отправляются.")
                }
            },
            confirmButton = { TextButton(onClick = { showAssistant = false }) { Text("Понятно") } }
        )
    }
}

@Composable
private fun EsyDOnboarding(
    page: Int,
    onConnect: () -> Unit,
    onNext: () -> Unit,
    onSkip: () -> Unit
) {
    val titles = listOf("Твой школьный день — в одном месте.", "Главный экран", "Домашние задания", "Расписание", "Оценки и история", "Моя школа и настройки")
    val descriptions = listOf(
        "Подключи школьный аккаунт, чтобы получать расписание, оценки и задания. Вход проходит через официальный экран школьной системы.",
        "Здесь собраны ближайший урок, важные дела и быстрые переходы к разделам.",
        "Создавай задания, указывай срок, отмечай выполнение и открывай материалы.",
        "Смотри уроки по дням, редактируй расписание и кабинеты.",
        "Добавляй оценки, следи за средним баллом и открывай историю изменений.",
        "В «Моей школе» подключается аккаунт и обновляются школьные данные. Настройки и резервные копии находятся в меню."
    )
    androidx.compose.ui.window.Dialog(onDismissRequest = {}, properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)) {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = 18.dp).clip(RoundedCornerShape(30.dp))
                .background(Panel).border(1.dp, Color.White.copy(alpha = .16f), RoundedCornerShape(30.dp))
                .padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                MorphingSymbol(Modifier.size(34.dp))
                Spacer(Modifier.width(10.dp))
                Text("EsyD", fontSize = 22.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.weight(1f))
                Text("НАЧАЛО", color = Muted, fontSize = 10.sp, fontFamily = FontFamily.Monospace)
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                repeat(6) { index ->
                    Box(Modifier.weight(1f).height(4.dp).clip(CircleShape)
                        .background(if (index == page) Mint else Color.White.copy(alpha = .18f)))
                }
            }
            Text(titles[page], fontSize = 29.sp, lineHeight = 34.sp, fontWeight = FontWeight.Bold)
            Text(descriptions[page], color = Muted, fontSize = 15.sp, lineHeight = 22.sp)
            if (page == 0) {
                Button(onClick = onConnect, modifier = Modifier.fillMaxWidth().height(52.dp)) { Text("Подключить школьный аккаунт") }
                TextButton(onClick = onNext, modifier = Modifier.fillMaxWidth()) { Text("Сначала посмотреть приложение") }
            } else {
                Button(onClick = onNext, modifier = Modifier.fillMaxWidth().height(52.dp)) {
                    Text(if (page == 5) "Начать работу" else "Далее")
                }
                TextButton(onClick = onSkip, modifier = Modifier.fillMaxWidth()) { Text("Пропустить обучение") }
            }
        }
    }
}

@Composable
private fun ScreenColumn(
    modifier: Modifier = Modifier,
    content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit
) {
    Column(
        modifier = modifier
            .fillMaxSize().imePadding()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 18.dp, vertical = 16.dp).padding(bottom = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        content = content
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun HomeScreen(
    tasks: List<HomeworkItem>,
    grades: List<GradeRecord>,
    lessons: List<Lesson>,
    onOpenTask: (HomeworkItem?) -> Unit,
    onEditGrade: (GradeRecord) -> Unit,
    onOpenSettings: () -> Unit,
    schoolWarning:Boolean,
    onSchool:()->Unit,
    onDay: (Int) -> Unit,
    onTasks: () -> Unit,
    onGrades: () -> Unit,
    onOpenAssistant: () -> Unit,
    modifier: Modifier = Modifier
) {
    val active = tasks.filterNot { it.done }.sortedBy { it.due }
    var now by remember { mutableStateOf(java.time.LocalDateTime.now()) }
    androidx.compose.runtime.LaunchedEffect(Unit) {
        while (true) {
            kotlinx.coroutines.delay(60000L - System.currentTimeMillis() % 60000L)
            now = java.time.LocalDateTime.now()
        }
    }
    val today = now.toLocalDate()
    val upcoming = ScheduleRules.upcoming(lessons, now)
    val current = ScheduleRules.forWeekday(lessons, today.dayOfWeek.value).firstOrNull {
        val minute = now.hour * 60 + now.minute
        minute >= (ScheduleRules.parseTime(it.start) ?: 1440) && minute < (ScheduleRules.parseTime(it.end) ?: 0)
    }
    ScreenColumn(modifier) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment=Alignment.CenterVertically,horizontalArrangement=Arrangement.spacedBy(9.dp)) {
                    MorphingSymbol(Modifier.size(25.dp))
                    Text("EsyD",fontSize=29.sp,fontWeight=FontWeight.Bold,letterSpacing=(-1).sp)
                }
                Text(today.format(DateTimeFormatter.ofPattern("EEEE, d MMMM", Locale("ru")))
                    .replaceFirstChar { it.uppercase(Locale("ru")) }, color = Muted, fontSize = 13.sp)
            }
            androidx.compose.material3.IconButton(onClick=onSchool,modifier=Modifier.semantics { contentDescription="Моя школа" }) {
                Text("◎",fontSize=24.sp)
            }
            androidx.compose.material3.IconButton(onClick = onOpenSettings,
                modifier = Modifier.clip(CircleShape).background(Raised).semantics { contentDescription = "Настройки EsyD" }) {
                Text("⚙", fontSize = 23.sp)
            }
        }
        if(schoolWarning) TextButton(onClick=onSchool) { Text("Проверить подключение школы  ↗") }
        LessonStatusCard(upcoming, current) { onDay(current?.weekday ?: upcoming?.lesson?.weekday ?: today.dayOfWeek.value) }
        WeekStrip(today.dayOfWeek.value, onDay)
        Row(Modifier.fillMaxWidth().clickable(onClick = onTasks).padding(vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Text("Задания", fontSize = 19.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            Text("Все  ·  " + active.size + "   ›", color = Mint, fontWeight = FontWeight.Bold)
        }
        if(active.isEmpty()) TextButton(onClick={ onOpenTask(null) },modifier=Modifier.fillMaxWidth()) {
            Text("＋  Добавить задание")
        } else OrganicHomework(active,true) { task -> HomeworkListCard(task) { onOpenTask(task) } }
        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(21.dp)).background(Tile)
            .clickable(onClick = onGrades).padding(14.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(7.dp)) {
            Text("Оценки", fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            grades.sortedByDescending { it.date }.take(3).forEach { mark ->
                Box(Modifier.size(36.dp).clip(RoundedCornerShape(12.dp)).background(Color(0xFFD3D3D3))
                    .clickable { onEditGrade(mark) }.semantics { contentDescription = mark.subject }, contentAlignment = Alignment.Center) {
                    Text(mark.value, color = Night, fontWeight = FontWeight.Bold, maxLines = 1, fontSize = 14.sp)
                }
            }
            Text("›", fontSize = 21.sp)
        }
        TextButton(onClick = onOpenAssistant) { Text("✦  Ассистент") }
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
private fun GradeCard(item: GradeRecord, onClick: () -> Unit = {}) {
    Card(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick),
        colors = CardDefaults.cardColors(containerColor = Tile),
        shape = RoundedCornerShape(20.dp)
    ) {
        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(gradeDateLabel(item.date).uppercase(Locale("ru")), color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp)
                Text(item.subject, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                Text(item.note.ifBlank { "Оценка" } + if (item.weight > 1) " · ×${item.weight}" else "", color = Muted, fontSize = 12.sp)
            }
            Box(
                Modifier.size(48.dp).clip(RoundedCornerShape(16.dp))
                    .background(Mint.copy(alpha = 0.16f)), contentAlignment = Alignment.Center
            ) { Text(item.value, color = Color(0xFFD3D3D3), fontWeight = FontWeight.ExtraBold, fontSize = 22.sp) }
        }
    }
}

@Composable
private fun LessonRow(lesson: Lesson, onClick: () -> Unit = {}) {
    Card(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick),
        colors = CardDefaults.cardColors(containerColor = Tile),
        shape = RoundedCornerShape(16.dp)
    ) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(lesson.start+"\n"+lesson.end,color=Muted,fontFamily=FontFamily.Monospace,fontSize=12.sp)
            Box(Modifier.padding(start=10.dp).size(8.dp,39.dp),contentAlignment=Alignment.TopCenter) {
                Box(Modifier.width(1.dp).fillMaxHeight().background(Muted.copy(.4f)))
                Box(Modifier.size(8.dp).clip(CircleShape).background(Color.White))
            }
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("${lesson.number}. ${lesson.subject}", color = Color.White, fontWeight = FontWeight.SemiBold)
                val details = listOf(
                    lesson.room.takeIf { it.isNotBlank() }?.let { "каб. $it" },
                    lesson.teacher.takeIf { it.isNotBlank() }
                ).filterNotNull().joinToString(" · ")
                if (details.isNotBlank()) Text(details, color = Muted, fontSize = 10.sp)
            }
            Text("›", color = Blue, fontSize = 22.sp)
        }
    }
}

@Composable
private fun HomeworkScreen(
    tasks: List<HomeworkItem>,
    trash: List<HomeworkItem>,
    onOpenTask: (HomeworkItem) -> Unit,
    onRestoreTask: (String) -> Unit,
    onPurgeTask: (String) -> Unit,
    modifier: Modifier = Modifier
) {
    var filter by remember { mutableStateOf("Активные") }
    var search by remember { mutableStateOf("") }
    var sort by remember { mutableStateOf(HomeworkSort.DUE_DATE) }
    var purgeCandidate by remember { mutableStateOf<HomeworkItem?>(null) }
    val baseItems = when (filter) {
        "Готово" -> tasks.filter { it.done }
        "Все" -> tasks
        "Корзина" -> trash
        else -> tasks.filterNot { it.done }
    }
    val visible = HomeworkQuery.filterAndSort(baseItems, search, sort)
    ScreenColumn(modifier) {
        FlowTitle("02","Задания",visible.size.toString())
        Text("${tasks.count { !it.done }} осталось выполнить · ${trash.size} в корзине", color = Muted)
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(7.dp)) {
            listOf("Активные", "Все", "Готово", "Корзина").forEach { option ->
                FilterChip(selected = filter == option, onClick = { filter = option }, label = { Text(option, fontSize = 11.sp) })
            }
        }
        OutlinedTextField(
            value = search,
            onValueChange = { search = it },
            modifier = Modifier.fillMaxWidth(),
            singleLine = true,
            label = { Text("Поиск по предмету и заданию") },
            leadingIcon = { Text("⌕", color = Muted, fontSize = 20.sp) }
        )
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(7.dp)
        ) {
            Text("Сортировка", color = Muted, fontSize = 11.sp)
            FilterChip(
                selected = sort == HomeworkSort.DUE_DATE,
                onClick = { sort = HomeworkSort.DUE_DATE },
                label = { Text("По сроку", fontSize = 11.sp) }
            )
            FilterChip(
                selected = sort == HomeworkSort.SUBJECT,
                onClick = { sort = HomeworkSort.SUBJECT },
                label = { Text("По предмету", fontSize = 11.sp) }
            )
        }
        if (visible.isEmpty()) {
            EmptyStateCard(
                if (filter == "Корзина") "Корзина пуста" else "Здесь пока пусто",
                if (filter == "Корзина") "Удалённые задания можно будет восстановить здесь." else "Добавь задание кнопкой «+»",
                if (filter == "Корзина") "delete" else "checklist"
            )
        } else if (filter == "Корзина") {
            visible.forEach { task ->
                TrashHomeworkCard(
                    task = task,
                    onRestore = { onRestoreTask(task.id) },
                    onPurge = { purgeCandidate = task }
                )
            }
        } else {
            var listMode by rememberSaveable { mutableStateOf(false) }
            val largeText = androidx.compose.ui.platform.LocalDensity.current.fontScale>1.35f
            if(!largeText) TextButton(onClick={listMode=!listMode}) { Text(if(listMode) "По предметам" else "Список по датам") }
            if(!listMode && !largeText) OrganicHomework(visible,false) { task -> HomeworkListCard(task) { onOpenTask(task) } }
            else visible.groupBy { it.due }.forEach { (due, items) ->
                Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(dueLabel(due).uppercase(Locale("ru")), color = Muted, fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.1.sp)
                        Spacer(Modifier.weight(1f))
                        Text(items.size.toString(), color = Mint, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    }
                    items.forEach { task -> HomeworkListCard(task, onClick = { onOpenTask(task) }) }
                }
            }
        }
    }

    purgeCandidate?.let { task ->
        AlertDialog(
            onDismissRequest = { purgeCandidate = null },
            containerColor = Panel,
            icon = { MorphingSymbol(Modifier.size(27.dp)) },
            title = { Text("Удалить навсегда?") },
            text = { Text("«${task.subject}» будет удалено без возможности восстановления.", color = Muted) },
            confirmButton = {
                TextButton(onClick = {
                    onPurgeTask(task.id)
                    purgeCandidate = null
                }) { Text("Удалить навсегда", color = Color(0xFFB8B8B8)) }
            },
            dismissButton = { TextButton(onClick = { purgeCandidate = null }) { Text("Отмена") } }
        )
    }
}

@Composable
private fun TrashHomeworkCard(
    task: HomeworkItem,
    onRestore: () -> Unit,
    onPurge: () -> Unit
) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        colors = CardDefaults.cardColors(containerColor = Tile),
        shape = RoundedCornerShape(20.dp),
        border = rim ?: BorderStroke(1.dp, Muted.copy(alpha = 0.12f))
    ) {
        Column(Modifier.fillMaxWidth().padding(15.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(task.subject, fontWeight = FontWeight.Bold)
            Text(task.details.ifBlank { "Без описания" }, color = Muted, fontSize = 12.sp)
            Text("Удалено · ${dueLabel(task.due)}", color = Muted, fontSize = 10.sp)
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                TextButton(onClick = onRestore) { Text("Восстановить") }
                TextButton(onClick = onPurge) { Text("Удалить навсегда", color = Color(0xFFB8B8B8)) }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun LessonsScreen(
    lessons: List<Lesson>,
    onEditLesson: (Lesson?, Int) -> Unit,
    onCopyPreviousDay: (Int) -> Unit,
    selectedDay: Int, onDay: (Int) -> Unit,
    modifier: Modifier = Modifier
) {
    val dayLessons = ScheduleRules.forWeekday(lessons, selectedDay)
    ScreenColumn(modifier) {
        FlowTitle("03","Расписание",dayLessons.size.toString())
        WeekStrip(selectedDay, onDay)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(
                    LocalDate.now().with(java.time.DayOfWeek.of(selectedDay))
                        .format(DateTimeFormatter.ofPattern("EEEE", Locale("ru")))
                        .replaceFirstChar { it.uppercase(Locale("ru")) },
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold
                )
                Text("${dayLessons.size} уроков · до ${ScheduleRules.finishTime(lessons, selectedDay)}", color = Muted, fontSize = 11.sp)
            }
            TextButton(onClick = { onEditLesson(null, selectedDay) }) { Text("Добавить урок") }
        }
        if (dayLessons.isEmpty()) {
            EmptyStateCard(
                "На этот день уроков нет",
                "Добавь урок вручную или скопируй расписание предыдущего дня.",
                "calendar"
            )
        } else {
            dayLessons.forEach { lesson ->
                LessonRow(lesson) { onEditLesson(lesson, selectedDay) }
            }
        }
        if (selectedDay > 1 && ScheduleRules.forWeekday(lessons, selectedDay - 1).isNotEmpty()) {
            TextButton(onClick = { onCopyPreviousDay(selectedDay) }) {
                Text("Скопировать расписание предыдущего дня")
            }
        }
        Text(
            "Изменения сохраняются на устройстве. Синхронизация с электронной школой пока не подключена.",
            color = Muted,
            fontSize = 11.sp
        )
    }
}

@Composable
private fun GradesScreen(
    grades: List<GradeRecord>,
    scale: GradeScale,
    onScaleChange: (GradeScale) -> Unit,
    onOpenGrade: (GradeRecord) -> Unit,
    onOpenHistory: () -> Unit,
    modifier: Modifier = Modifier
) {
    var grouping by remember { mutableStateOf("По предметам") }
    var target by remember { mutableStateOf("") }
    val average = GradeMath.averagePercent(grades)
    val required = GradeMath.requiredBestMarks(grades, target, scale)
    val ordered = if (grouping == "По датам") grades.sortedByDescending { it.date } else grades.sortedWith(compareBy<GradeRecord> { it.subject.lowercase(Locale("ru")) }.thenByDescending { it.date })
    ScreenColumn(modifier) {
        FlowTitle("04","Оценки",grades.size.toString())
        Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(Panel)) {
            FlowBackground()
            Column(Modifier.padding(18.dp)) {
                Text("СРЕДНИЙ БАЛЛ",fontSize=11.sp,letterSpacing=2.sp)
                Text(scale.formatAverage(average),fontSize=38.sp,fontFamily=FontFamily.Monospace)
            }
        }
        TextButton(onClick = onOpenHistory) {
            Text("История изменений оценок")
        }
        Card(border = rim, colors = CardDefaults.cardColors(containerColor = Tile), shape = RoundedCornerShape(20.dp)) {
            Column(Modifier.fillMaxWidth().padding(15.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                Text("ПРОГНОЗ И ЦЕЛЬ", color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.1.sp)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Прогноз итоговой", modifier = Modifier.weight(1f), color = Muted, fontSize = 12.sp)
                    Text(scale.forecast(average), color = Mint, fontSize = 22.sp, fontWeight = FontWeight.Bold)
                }
                OutlinedTextField(value = target, onValueChange = { target = it }, label = { Text("Желаемый средний балл") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                Text(
                    when {
                        grades.isEmpty() -> "Добавь оценки, чтобы рассчитать цель."
                        target.isBlank() -> "Укажи цель в выбранной системе оценивания."
                        required == null -> "Цель недостижима при текущих оценках или значение введено неверно."
                        required == 0 -> "Текущий средний балл уже достигает цели."
                        else -> "Понадобится ещё оценок на максимум: $required"
                    }, color = Muted, fontSize = 12.sp
                )
            }
        }
        Text("СИСТЕМА ОЦЕНИВАНИЯ", color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.1.sp)
        Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
            GradeScale.entries.chunked(2).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                    row.forEach { option ->
                        FilterChip(selected = scale == option, onClick = { onScaleChange(option) }, label = { Text(option.title, fontSize = 10.sp) }, modifier = Modifier.weight(1f))
                    }
                    if (row.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("По предметам", "По датам").forEach { option ->
                FilterChip(selected = grouping == option, onClick = { grouping = option }, label = { Text(option) })
            }
        }
        if (ordered.isEmpty()) {
            EmptyStateCard("Оценок пока нет", "Добавь первую оценку кнопкой «+». Записи будут сохраняться на устройстве.", "chart.bar")
        } else if (grouping == "По предметам") {
            ordered.groupBy { it.subject }.forEach { (subject, items) ->
                val subjectAverage = GradeMath.averagePercent(items)
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(subject, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                        Text(scale.formatAverage(subjectAverage), color = Mint, fontWeight = FontWeight.Bold)
                    }
                    items.forEach { GradeCard(it, onClick = { onOpenGrade(it) }) }
                }
            }
        } else {
            ordered.forEach { GradeCard(it, onClick = { onOpenGrade(it) }) }
        }
    }
}


@Composable
private fun LessonStatusCard(upcoming: ru.santozze.dnevnik.data.UpcomingLesson?, current: Lesson?, onClick: () -> Unit) {
    val lesson = current ?: upcoming?.lesson
    val ink = Color.White
    Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp)).background(Panel)
        .border(1.dp,Color.White.copy(.18f),RoundedCornerShape(26.dp)).clickable(onClick=onClick)) {
        FlowBackground()
        Row(Modifier.fillMaxWidth().heightIn(min=128.dp).padding(16.dp),verticalAlignment=Alignment.CenterVertically) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(if (current != null) "Идёт урок" else upcoming?.let { ScheduleRules.dateLabel(it.daysUntil) } ?: "Сегодня уроков нет",
                color = ink, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            Text(lesson?.subject ?: "Расписание", fontSize = 22.sp, fontWeight = FontWeight.Bold, color = ink, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(lesson?.let { it.start + " – " + it.end + if (it.room.isBlank()) "" else " · каб. " + it.room } ?: "Открыть уроки  ↗", color = ink, fontSize = 14.sp)
        }
        Spacer(Modifier.width(72.dp))
        }
    }
}

@Composable
private fun HomeworkListCard(task: HomeworkItem, onClick: () -> Unit) {
    Card(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick),
        colors = CardDefaults.cardColors(containerColor = Tile),
        shape = RoundedCornerShape(20.dp),
        border = rim ?: BorderStroke(1.dp, Muted.copy(alpha = 0.12f))
    ) {
        Row(Modifier.fillMaxWidth().padding(15.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(38.dp).clip(RoundedCornerShape(13.dp)).background(if (task.done) Raised else Mint.copy(alpha = 0.15f)), contentAlignment = Alignment.Center) {
                Text(if (task.done) "✓" else "•", color = if (task.done) Muted else Mint, fontSize = 19.sp, fontWeight = FontWeight.Bold)
            }
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(task.subject, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                Text(task.details, color = Muted, fontSize = 12.sp, maxLines = 3, overflow = TextOverflow.Ellipsis)
                if (task.attachments.isNotEmpty()) {
                    Text("Прикреплено файлов: ${task.attachments.size}", color = Mint, fontSize = 10.sp)
                }
                Text(if (task.done) "ВЫПОЛНЕНО" else dueLabel(task.due).uppercase(Locale("ru")), color = Mint, fontSize = 9.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.8.sp)
            }
            Text("›", color = Muted, fontSize = 25.sp)
        }
    }
}

@Composable
private fun SummaryTile(title: String, value: String, modifier: Modifier = Modifier) {
    Card(modifier, border = rim, colors = CardDefaults.cardColors(containerColor = Tile), shape = RoundedCornerShape(20.dp)) {
        Column(Modifier.padding(15.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            Text(title, color = Muted, fontSize = 10.sp, fontWeight = FontWeight.Bold)
            Text(value, color = Mint, fontSize = 23.sp, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun EmptyStateCard(title: String, detail: String, symbol: String) {
    Card(border = rim, colors = CardDefaults.cardColors(containerColor = Tile), shape = RoundedCornerShape(22.dp)) {
        Column(Modifier.fillMaxWidth().padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(when (symbol) {
                "calendar" -> "▦"
                "chart.bar" -> "▥"
                "delete" -> "↶"
                "school" -> "⌂"
                else -> "✓"
            }, color = Mint, fontSize = 25.sp)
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
    onDelete: (String) -> Unit
) {
    val context = LocalContext.current
    var subject by remember(task?.id) { mutableStateOf(task?.subject ?: "Математика") }
    var details by remember(task?.id) { mutableStateOf(task?.details ?: "") }
    var due by remember(task?.id) { mutableStateOf(task?.due ?: LocalDate.now().toString()) }
    var done by remember(task?.id) { mutableStateOf(task?.done ?: false) }
    var attachments by remember(task?.id) { mutableStateOf(task?.attachments ?: emptyList()) }
    val attachmentPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenMultipleDocuments()
    ) { selected ->
        selected.forEach { uri ->
            runCatching {
                context.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }
        attachments = (attachments + selected.map(Uri::toString)).distinct()
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = Panel,
        icon = { MorphingSymbol(Modifier.size(27.dp)) },
        title = { Text(task?.let { "Изменить задание" } ?: "Новое задание", fontWeight = FontWeight.Bold) },
        text = {
            Column(
                Modifier.heightIn(max = 470.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                OutlinedTextField(value = subject, onValueChange = { subject = it }, label = { Text("Предмет") }, singleLine = true)
                OutlinedTextField(value = details, onValueChange = { details = it }, label = { Text("Что задали") }, minLines = 2)
                Text("Срок", color = Muted, fontWeight = FontWeight.Bold)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf(LocalDate.now(), LocalDate.now().plusDays(1), LocalDate.now().plusDays(2)).forEach { date ->
                        val value = date.toString()
                        FilterChip(selected = due == value, onClick = { due = value }, label = { Text(dueLabel(value), fontSize = 10.sp) })
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Отметить выполненным", modifier = Modifier.weight(1f))
                    androidx.compose.material3.Switch(checked = done, onCheckedChange = { done = it })
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Вложения", fontWeight = FontWeight.Bold)
                        Text("Файлы и фотографии", color = Muted, fontSize = 11.sp)
                    }
                    TextButton(onClick = { attachmentPicker.launch(arrayOf("*/*")) }) { Text("Добавить") }
                }
                attachments.forEachIndexed { index, raw ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        TextButton(
                            onClick = { openHomeworkAttachment(context, raw) },
                            modifier = Modifier.weight(1f)
                        ) {
                            Text(
                                attachmentDisplayName(context, raw),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        TextButton(onClick = { attachments = attachments.filterIndexed { i, _ -> i != index } }) {
                            Text("Убрать", color = Muted)
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                onSave(HomeworkItem(
                    id = task?.id ?: java.util.UUID.randomUUID().toString(),
                    subject = subject.trim().ifEmpty { "Предмет" },
                    due = due,
                    details = details.trim(),
                    done = done,
                    attachments = attachments
                ))
            }, enabled = subject.isNotBlank()) { Text("Сохранить") }
        },
        dismissButton = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (task != null) TextButton(onClick = { onDelete(task.id) }) { Text("В корзину", color = Color(0xFFC8C8C8)) }
                TextButton(onClick = onDismiss) { Text("Отмена") }
            }
        }
    )
}



@Composable
private fun LessonEditorDialog(
    lesson: Lesson?,
    weekday: Int,
    onDismiss: () -> Unit,
    onSave: (Lesson) -> Unit,
    onDelete: (Lesson) -> Unit
) {
    var number by remember(lesson?.id) { mutableStateOf(lesson?.number?.toString() ?: "1") }
    var subject by remember(lesson?.id) { mutableStateOf(lesson?.subject ?: "") }
    var start by remember(lesson?.id) { mutableStateOf(lesson?.start ?: "") }
    var end by remember(lesson?.id) { mutableStateOf(lesson?.end ?: "") }
    var room by remember(lesson?.id) { mutableStateOf(lesson?.room ?: "") }
    var teacher by remember(lesson?.id) { mutableStateOf(lesson?.teacher ?: "") }
    val candidate = Lesson(
        id = lesson?.id ?: java.util.UUID.randomUUID().toString(),
        number = number.toIntOrNull() ?: 0,
        subject = subject.trim(),
        start = start.trim(),
        end = end.trim(),
        room = room.trim(),
        teacher = teacher.trim(),
        colorHex = lesson?.colorHex ?: 0xFF9BDCCB,
        weekday = weekday
    )
    val valid = ScheduleRules.isValid(candidate)
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = Panel,
        icon = { MorphingSymbol(Modifier.size(27.dp)) },
        title = { Text(if (lesson == null) "Новый урок" else "Изменить урок", fontWeight = FontWeight.Bold) },
        text = {
            Column(
                Modifier.fillMaxWidth().heightIn(max = 440.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                OutlinedTextField(value = number, onValueChange = { number = it.filter(Char::isDigit).take(2) },
                    label = { Text("Номер урока") }, singleLine = true)
                OutlinedTextField(value = subject, onValueChange = { subject = it },
                    label = { Text("Предмет") }, singleLine = true)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(value = start, onValueChange = { start = it }, label = { Text("Начало · ЧЧ:ММ") }, singleLine = true, modifier = Modifier.weight(1f))
                    OutlinedTextField(value = end, onValueChange = { end = it }, label = { Text("Конец · ЧЧ:ММ") }, singleLine = true, modifier = Modifier.weight(1f))
                }
                OutlinedTextField(value = room, onValueChange = { room = it }, label = { Text("Кабинет") }, singleLine = true)
                OutlinedTextField(value = teacher, onValueChange = { teacher = it }, label = { Text("Преподаватель") }, singleLine = true)
                if (!valid && (subject.isNotBlank() || start.isNotBlank() || end.isNotBlank())) {
                    Text("Проверь предмет, номер и время. Конец урока должен быть позже начала.", color = Color(0xFFB8B8B8), fontSize = 11.sp)
                }
                val weekdayLabel = listOf("Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс").getOrElse(weekday - 1) { "—" }
                Text("День: $weekdayLabel", color = Muted, fontSize = 11.sp)
            }
        },
        confirmButton = {
            TextButton(enabled = valid, onClick = { onSave(candidate) }) { Text("Сохранить") }
        },
        dismissButton = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (lesson != null) TextButton(onClick = { onDelete(lesson) }) {
                    Text("Удалить", color = Color(0xFFB8B8B8))
                }
                TextButton(onClick = onDismiss) { Text("Отмена") }
            }
        }
    )
}

@Composable
private fun GradeEditorDialog(
    grade: GradeRecord?,
    onDismiss: () -> Unit,
    onSave: (GradeRecord) -> Unit,
    onDelete: (String) -> Unit
) {
    var subject by remember(grade?.id) { mutableStateOf(grade?.subject ?: "") }
    var value by remember(grade?.id) { mutableStateOf(grade?.value ?: "") }
    var date by remember(grade?.id) { mutableStateOf(grade?.date ?: LocalDate.now().toString()) }
    var note by remember(grade?.id) { mutableStateOf(grade?.note ?: "") }
    var weight by remember(grade?.id) { mutableStateOf(grade?.weight ?: 1) }
    var scale by remember(grade?.id) { mutableStateOf(GradeScale.fromId(grade?.scaleId ?: GradeScale.FIVE.id)) }
    val quickValues = when (scale) {
        GradeScale.FIVE -> listOf("2", "3", "4", "5")
        GradeScale.TEN -> (1..10).map(Int::toString)
        GradeScale.TWELVE -> (1..12).map(Int::toString)
        GradeScale.HUNDRED -> listOf("50", "60", "70", "80", "90", "100")
        GradeScale.TWENTY -> listOf("5", "10", "15", "18", "20")
        GradeScale.SIX_INVERTED -> (1..6).map(Int::toString)
        GradeScale.LETTERS -> listOf("A", "B", "C", "D", "E", "F")
    }
    val valid = subject.isNotBlank() && scale.parse(value) != null && runCatching { LocalDate.parse(date) }.isSuccess
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = Panel,
        icon = { MorphingSymbol(Modifier.size(27.dp)) },
        title = { Text(if (grade == null) "Новая оценка" else "Изменить оценку", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                OutlinedTextField(value = subject, onValueChange = { subject = it }, label = { Text("Предмет") }, singleLine = true)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf(GradeScale.FIVE, GradeScale.TEN, GradeScale.TWELVE, GradeScale.LETTERS).forEach { option ->
                        FilterChip(selected = scale == option, onClick = { scale = option; value = "" }, label = { Text(option.title.take(3)) })
                    }
                }
                OutlinedTextField(value = value, onValueChange = { value = it.trim().uppercase() }, label = { Text("Оценка") }, singleLine = true)
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    quickValues.take(6).forEach { option ->
                        FilterChip(selected = value == option, onClick = { value = option }, label = { Text(option, fontSize = 10.sp) })
                    }
                }
                OutlinedTextField(value = date, onValueChange = { date = it }, label = { Text("Дата · ГГГГ-ММ-ДД") }, singleLine = true)
                OutlinedTextField(value = note, onValueChange = { note = it }, label = { Text("За что / комментарий") }, minLines = 1)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Вес оценки", color = Muted, modifier = Modifier.weight(1f))
                    (1..4).forEach { option -> FilterChip(selected = weight == option, onClick = { weight = option }, label = { Text("×$option") }) }
                }
                if (!valid && value.isNotBlank()) Text("Проверь оценку и дату.", color = Color(0xFFB8B8B8), fontSize = 11.sp)
            }
        },
        confirmButton = {
            TextButton(enabled = valid, onClick = {
                onSave(GradeRecord(
                    id = grade?.id ?: java.util.UUID.randomUUID().toString(),
                    date = date, subject = subject.trim(), value = value.trim().uppercase(),
                    note = note.trim(), weight = weight, scaleId = scale.id
                ))
            }) { Text("Сохранить") }
        },
        dismissButton = {
            Row {
                if (grade != null) TextButton(onClick = { onDelete(grade.id) }) { Text("Удалить", color = Color(0xFFB8B8B8)) }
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
        SchoolLink()
        TextButton(onClick={ onBack() }) { Text("Вернуться в дневник") }

    }
}


@Composable
private fun GradeHistoryDialog(
    entries: List<GradeChange>,
    activeGradeIds: Set<String>,
    onDismiss: () -> Unit,
    onRestore: (String) -> Unit
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = Panel,
        icon = { MorphingSymbol(Modifier.size(27.dp)) },
        title = { Text("История оценок", fontWeight = FontWeight.Bold) },
        text = {
            if (entries.isEmpty()) {
                Text("Изменений пока нет.", color = Muted)
            } else {
                Column(
                    Modifier.fillMaxWidth().heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    entries.asReversed().take(100).forEach { entry ->
                        val snapshot = entry.after ?: entry.before
                        val actionTitle = when (entry.type) {
                            GradeChangeType.CREATED -> "Оценка добавлена"
                            GradeChangeType.UPDATED -> "Оценка изменена"
                            GradeChangeType.DELETED -> "Оценка удалена"
                            GradeChangeType.RESTORED -> "Оценка восстановлена"
                        }
                        val timestamp = Instant.ofEpochMilli(entry.changedAt)
                            .atZone(ZoneId.systemDefault())
                            .format(DateTimeFormatter.ofPattern("dd.MM.yyyy · HH:mm", Locale("ru")))
                        Card(
                            colors = CardDefaults.cardColors(containerColor = Raised),
                            shape = RoundedCornerShape(14.dp)
                        ) {
                            Column(
                                Modifier.fillMaxWidth().padding(12.dp),
                                verticalArrangement = Arrangement.spacedBy(4.dp)
                            ) {
                                Text(actionTitle, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                                if (snapshot != null) {
                                    Text(
                                        "${snapshot.subject} · ${snapshot.value}",
                                        color = Mint,
                                        fontWeight = FontWeight.SemiBold
                                    )
                                    Text(
                                        "${gradeDateLabel(snapshot.date)} · вес ×${snapshot.weight}",
                                        color = Muted,
                                        fontSize = 11.sp
                                    )
                                    if (entry.type == GradeChangeType.UPDATED && entry.before != null && entry.after != null) {
                                        Text(
                                            "${entry.before.value} → ${entry.after.value}",
                                            color = Muted,
                                            fontSize = 11.sp
                                        )
                                    }
                                }
                                Text(timestamp, color = Muted, fontSize = 10.sp)
                                if (entry.type == GradeChangeType.DELETED && entry.gradeId !in activeGradeIds) {
                                    TextButton(
                                        onClick = { onRestore(entry.id) },
                                        contentPadding = PaddingValues(horizontal = 0.dp, vertical = 2.dp)
                                    ) { Text("Восстановить оценку") }
                                }
                            }
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Закрыть") } }
    )
}

@Composable
private fun FlowTitle(number:String,title:String,count:String) {
    Row(Modifier.fillMaxWidth(),verticalAlignment=Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text("ESYD   /   $number",color=Muted,fontFamily=FontFamily.Monospace,fontSize=11.sp,letterSpacing=2.sp)
            Text(title,fontSize=29.sp,fontWeight=FontWeight.Bold,letterSpacing=(-1).sp)
        }
        Text(count,color=Mint,fontSize=26.sp,fontFamily=FontFamily.Monospace)
    }
}
