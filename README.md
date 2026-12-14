# DnevnikD

<p align="center">
  <strong>Твой школьный дневник — в более чистом и удобном интерфейсе.</strong><br>
  <sub>Расписание · домашние задания · плавные формы · персонализация</sub>
</p>

<p align="center">
  <img alt="Platform" src="https://img.shields.io/badge/platform-iOS-111827?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="Version" src="https://img.shields.io/badge/version-1.0-ec4899?style=for-the-badge">
  <img alt="Build" src="https://img.shields.io/badge/build-passing-16a34a?style=for-the-badge">
  <img alt="License" src="https://img.shields.io/badge/license-not%20specified-gray?style=for-the-badge">
</p>

<p align="center">
  <a href="https://github.com/Santozze/DnevnikD/actions">Сборки</a> ·
  <a href="https://github.com/Santozze/DnevnikD/issues">Сообщить о проблеме</a> ·
  <a href="https://github.com/Santozze/DnevnikD/releases">Релизы</a>
</p>

---

## О проекте

**DnevnikD** — экспериментальный iOS-проект на основе Dnevnik Drops. Цель проекта — сделать работу со школьными делами визуально понятнее и приятнее: меньше лишних элементов, больше внимания расписанию и домашним заданиям.

## Что входит в версию 1.0

- Обновлённый интерфейс приложения.
- Домашние задания в виде абстрактных визуальных форм.
- Плавное движение элементов интерфейса.
- Визуальное разделение активных и выполненных заданий.
- Обновлённые экраны и исправления интерфейса.
- Автоматическая сборка IPA через GitHub Actions.

> Версия 1.0 — первая опубликованная сборка проекта. Некоторые возможности и детали интерфейса могут меняться в следующих обновлениях.

## Загрузка

Последняя проверенная CI-сборка: **Build #8**.

- [Открыть сборку и скачать IPA из Artifacts](https://github.com/Santozze/DnevnikD/actions/runs/49300998082)
- [Посмотреть все запуски GitHub Actions](https://github.com/Santozze/DnevnikD/actions)

В артефакте сборки находится файл `Dnevnik-unsigned.ipa`.

### Установка

IPA в CI собирается без подписи. Для установки на iPhone потребуется подписать приложение подходящим способом и установить его через совместимый инструмент sideloading. Обычная установка через App Store для этой сборки не предусмотрена.

## Сборка проекта

Сборка выполняется в GitHub Actions на macOS:

1. Репозиторий получает исходный архив проекта.
2. Проект распаковывается и проходит подготовку интерфейса.
3. Xcode проверяет проект.
4. Создаётся unsigned IPA.
5. Готовый IPA загружается как артефакт workflow.

Запустить сборку вручную можно на вкладке [Actions](https://github.com/Santozze/DnevnikD/actions), выбрав workflow **Build Dnevnik Drops IPA** и нажав **Run workflow**.

## Статус

| Проверка | Результат |
| --- | --- |
| GitHub Actions build #8 | Успешно |
| Создание IPA | Успешно |
| Загрузка артефакта | Успешно |
| Проверка наличия IPA в архиве | Успешно |

## Обратная связь

Нашёл ошибку или хочешь предложить улучшение? Создай [Issue](https://github.com/Santozze/DnevnikD/issues).

---

<p align="center">
  Сделано с вниманием к деталям · <a href="https://github.com/Santozze">Santozze</a>
</p>

---

## English

**DnevnikD** is an experimental iOS school diary project focused on a cleaner interface and a more visual way to work with homework.

### Version 1.0 highlights

- Redesigned app interface.
- Abstract visual forms for homework items.
- Smooth interface motion.
- Visual distinction between active and completed tasks.
- Automated unsigned IPA builds with GitHub Actions.

### Download

The verified CI build is [Build #8](https://github.com/Santozze/DnevnikD/actions/runs/49300998082). Download the `Dnevnik-unsigned.ipa` file from the workflow's **Artifacts** section.

The IPA is unsigned. You need to sign it and use a compatible sideloading method before installing it on an iPhone.

For issues and suggestions, please use [GitHub Issues](https://github.com/Santozze/DnevnikD/issues).
