# EsyD 1.0 · карта до редизайна
База esyd-2, c82f7fa. Аудит по исходникам, без подтверждения на устройствах. Репозиторий содержит две независимые реализации. Архив DnevnikDropsNext и ci/redesign.py не являются источником сборки этой ветки.

| Сценарий | SwiftUI, iOS 16+ | Android, Kotlin / Compose Material 3 |
|---|---|---|
| Старт и маршруты | DnevnikApp, DiaryHome, MatrixDisplay, URL и быстрые действия, стена / задания / уроки / оценки, листы и меню | MainActivity, EsyDApp, EsyDIntro, Scaffold, вкладки и редакторы |
| День | DiaryWall, LessonMoment, неделя, текущий и следующий урок, задания, оценки, заметки и быстрые действия | WeekStrip, HomeScreen, LessonStatusCard, GradeCard |
| Задания | Diary.Homework, материалы, приоритет, срок, выполнение и отмена, фильтры, HomeworkDrops, редактор и передача ассистенту | HomeworkItem, HomeworkScreen, поиск, сортировка, фильтры, файлы URI, TaskEditorDialog, выполнение, корзина, восстановление и удаление |
| Расписание | Lesson, TimedLesson, Subject, чётность, звонки, кабинеты, преподаватели, что взять, Editors, загрузка недель | LessonPlan, ScheduleRules, LessonsScreen, LessonEditorDialog, копирование дня |
| Оценки | MarksPanel, Mark/MarkPeriod, предметы, веса, средние, периоды, ручная запись, история и откат | GradesScreen, GradeRecord, шкалы, вес, цель и прогноз, GradeEditorDialog, GradeHistoryDialog |
| Школа и профиль | SchoolScreen, WebKit SchoolWebLogin, SchoolAPI, SchoolLogin/SchoolSession, SchoolRegion, ЕСИА, Москва / область, обновление токенов, SchoolData, SchoolProfile, SchoolSnapshot | MySchoolScreen, только оболочка |
| Синхронизация | DiaryStore, фоновые задачи и активный таймер, PendingHomework, сравнение изменений и локальные уведомления | нет школьного клиента и фонового обмена |
| Ассистент | AssistantScreen, AssistantSettings, AssistantStore, ChatLine, chat.json, совместимый API, модель, адрес, ключ, веб-поиск, действия и отмена | информационный диалог |
| Настройки и бэкап | Editors, DiarySettings, DiaryArchive, импорт / экспорт, сброс, значки, Appearance, MaterialTheme, шрифты, движение, эффекты | настройки, системный выбор документа, DiaryBackup, проверка и восстановление |
| Виджет | WidgetSnapshot, NextLesson, App Group, WidgetKit, глубокие ссылки | NextLessonsWidget, Glance |

## Данные и границы
Сохраняем идентификаторы приложений, JSON Codable DiaryState в Dnevnik/diary-state.json, Keychain org.dnevnik.ios.local, UserDefaults включая diary.appearance.v1. На Android DiaryRepository и ScheduleRepository используют SharedPreferences dnevnik_local_v1 и dnevnik_schedule_v1. Не заменять локальные данные демонстрационными. Отдельных экранов выбора класса и подгруппы в исходниках нет. className приходит из школьного профиля. Образец нового входа отсутствует.

## План проверки
Прогнать шесть наборов Android, проверить восстановление архива, расписание, оценки, историю и фильтры. На iOS отдельного test target нет. Проверить холодный старт, ссылки, вкладки, клавиатуру, переход в редакторы, переключение списка, длинные названия, крупный шрифт, уменьшение движения, фон и повторное открытие. Проверку реального обмена и уведомлений проводить с тестовой учётной записью. Сборки из build-ipa.yml. Старый android-build.yml использует фиксированный артефакт и не подтверждает текущий код.

## Уточнение после получения образцов
Dnevnik 3.2 и Void Diary 1.4 содержат вложенные исходники. Использованы каталог 24 серверов, поиск школы, вход NetSchool по школьному паролю и проверка профиля ученика. Сессия профиля отделена от основной. Доступ к дневнику через ЕСИА на iOS остаётся прежним. Ключ подписи, личные данные, исходные пакеты, скрипты перехвата WebView и подмена клиента Госуслуг в поставку не включаются.
