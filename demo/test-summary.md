# Итог проверок

Все проверки воспроизводимы из чистой копии (см. README). Дата прогона: **2026-12-10**. Машина: macOS 26.5.1, Xcode 26.6 (17F113), симулятор iPhone 17.

## 1. Автотесты ключевого правила (прогноз оценок)

```
$ xcodebuild test -project Zachet.xcodeproj -scheme Zachet \
    -destination 'platform=iOS Simulator,name=iPhone 17'

✔ Suite "Веса формулы" passed   (7 тестов)
✔ Suite "Прогноз"     passed   (8 тестов)
✔ Suite "Автомат"     passed   (4 теста)
✔ Suite "Округление"  passed   (2 теста)
✔ Suite "Сдачи"       passed   (2 теста)
✔ Test run with 23 tests in 5 suites passed after 0.217 seconds.
```

Покрыто: парсинг весов (`0.2 / 0,2 / 7/15 / 20%`), нормировка при сумме ≠ 1, среднее в группе, пересчёт в 10-балльную, коэффициент просрочки, статус «жду оценку», `current/guaranteed/maximum`, «нужно на N» с учётом округления, блок/полублок (капотаж прогноза), `.onlyBlocking`, автомат (достигнут/близок/экзамен сдан/невозможен), арифметическое округление (5.5→6, 6.4→6; «4 от 4.0»), дедлайн «накануне» = 23:59 предыдущего дня.

Замечание из процесса: первый прогон был 22/23 — тест со строгим равенством float (`current == 7`) поймал `7.000000000000001`; сравнение исправлено на ε. Дефекта в алгоритме нет — урок про assert'ы зафиксирован в [ai-usage](../docs/ai-usage.md).

## 2. Self-tests приложения (Debug, консоль)

Запуск: `xcrun simctl launch booted com.renatsadykov.zachet -backupSelfTest YES -deadlineLinkTest YES -scheduleLinkTest YES`

```
BACKUP SELF-TEST: OK — 2 предмета · 4 аттестации · 1 оценка · 2 задачи, 13126 bytes
LINK TEST: "" → FAIL empty
LINK TEST: "   " → FAIL empty
LINK TEST: "привет" → FAIL badLink
LINK TEST: "webcal://nonexistent-host-zachet.invalid/published/2/x" → FAIL network(…)
LINK TEST: "https://example.com/" → FAIL notCalendar
LINK TEST: "p139-caldav.icloud.com/published/2/definitely-not-a-real-calendar" → FAIL http(400)
LINK TEST: parse sample → OK 1 events / 1 in file
LINK TEST: parse empty calendar → OK 0 events / 0 in file
LINK TEST: parse html → FAIL notCalendar
DEADLINE LINK TEST: задача «Продлить пропуск» → Дискретная математика, Пт, 11 дек., 09:00 · Лекция
DEADLINE LINK TEST: RAT-PoC → Сб, 12 дек., 11:00 · Показ работ
DEADLINE LINK TEST: накануне Пт 11 дек. 23:59 · на паре Сб 12 дек. 11:00 · после переноса на день Вс 13 дек. 11:00 · вернули Пт 11 дек. 23:59
```

Все FAIL в лист-тесте — ожидаемое поведение (валидация мусорного ввода), полный перечень в [приёмке](../docs/acceptance.md).

## 3. Ручная приёмка

Сценарии и журнал — [docs/acceptance.md](../docs/acceptance.md). Итог 2026-12-10: основной путь и сценарии ошибок проверены на симуляторе с демо-данными; живой календарь HSE и уведомления на iPhone автора проверены ранее (2026-09-15).

## 4. Демо-скриншоты

`screenshots/` — собраны 2026-12-10 на симуляторе с **синтетическими** данными:

- формулы/оценки — `SeedData` + флаг `-demoGrades YES`;
- расписание — локальный `.ics` ([fixtures/demo-schedule.ics](fixtures/demo-schedule.ics), вымышленные преподаватели Иванов/Петрова/Сидоров), поданный приложением по тестовой ссылке;
- кадры с реальным расписанием и реальными задачами из репозитория удалены.

Как повторить: [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md#пересъёмка-демо-скриншотов).

## 5. Результаты сканеров

- `grep` репо на `webcal://`/токены — только фиктуры тестов (`.invalid`-домены) и текст подсказки в UI.
- Аудит скриншотов агентом (2026-12-10): найдены 2 кадра с реальными ФИО преподавателей и живым расписанием — удалены и пересняты; остальные безопасны.
- `.gitignore`: `xcuserdata/`, `DerivedData/`, `build/`, `*.xcresult/`.
