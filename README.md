<img src="ios-app/Dnevnik/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="96" alt="EsyD">

# EsyD

Школьный дневник для iOS и Android. На экране «Сегодня» можно выбрать день недели, посмотреть ближайший урок и открыть задание или оценку.

[Скачать сборки](https://github.com/Santozze/DnevnikD/releases) · [Сообщить об ошибке](https://github.com/Santozze/DnevnikD/issues)

## Что есть в приложении

| Возможность | iOS | Android |
| --- | --- | --- |
| Расписание, задания, оценки, виджет | Да | Да |
| Оформление | Material 3, Liquid Glass и Матрица | Material 3 и имитация стекла |
| Подключение школы и ассистент | В приложении | Пока недоступны |

На iOS переключатель оформления открывается кнопкой с палитрой на главном экране. На Android нажмите шестерёнку. На iOS форму представления заданий можно менять кнопкой рядом с заголовком «Задания».

## Перед установкой

Сохраните резервную копию данных. Тестовые APK подписаны отладочным ключом, который может отличаться между сборками. Неподписанные IPA требуют подписи приложения и виджета NextLesson. Для работы виджета на iOS нужна общая группа приложений.

## Исходники

- iOS 16+ — SwiftUI и WidgetKit в [ios-app](ios-app/). Для сборки на macOS из каталога ios-app выполните `bash scripts/build-ipa.sh`.
- Android 8+ — Kotlin, Compose и Glance в [android-app](android-app/). С JDK 17, Android SDK 37 и Gradle 9.3.1 выполните `gradle -p android-app :app:testDebugUnitTest :app:assembleDebug`.

Имя приложения изменилось с Dnevnik на EsyD. Идентификаторы пакетов, ключи хранения и схема ссылок сохранены для совместимости.
