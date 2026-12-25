# Планы фич (`.claude/plans/`)

Фича начинается с плана: своя папка `<feature-slug>/` (kebab-case, по-английски), потом реализация по нему.
Правило — `.claude/rules/planning.md`; общий план разработки (итерации) — [`.claude/roadmap/`](../roadmap/roadmap.md).

## Файлы фичи
```
<feature-slug>/
├── README.md             статус, итерация roadmap, текущий этап, следующий шаг
├── 01-context.md         цель, требования, находки в коде, вопросы и ответы, журнал решений
├── 02-design.md          поведение и UX, критерии приёмки
├── 03-tech-design.md     архитектура, варианты, файлы, риски, как проверять
└── 04-implementation.md  шаги со статусами, заметки, ревью
```
Так их создаёт скилл `new-feature` (у него папка называется `.claude/plan/`, в этом проекте — `.claude/plans/`).
Небольшой фиче хватит одного `README.md`.

## Жизненный цикл
Статусы в `README.md` фичи: `discovery` → `design` → `tech-design` → `planned` → `in-progress` → `review` → `done`.

1. Создать папку, вписать итерацию roadmap; в файле итерации поставить ссылку на план.
2. Вести файлы по ходу работы: по ним любая новая сессия продолжает фичу с того же места.
3. Фича полностью готова → итог в 1–3 строки переносится в файл итерации, папка плана удаляется тем же коммитом.

## Сейчас
| Фича | Итерация | Статус |
|---|---|---|
| [`iteration-3-chaos`](iteration-3-chaos/README.md) | [И3. Хаос](../roadmap/i3-chaos.md) | review: ручной плейтест PC ↔ Android |
| [`event-pick`](event-pick/README.md) | [И3. Хаос](../roadmap/i3-chaos.md) | in-progress: выбор события после гола, уровни событий |
| [`campaign-sandbox`](campaign-sandbox/README.md) | [И3. Хаос](../roadmap/i3-chaos.md) | review: сыграть уровни и собрать свой с телефона |
| [`bot-difficulty`](bot-difficulty/README.md) | [И3. Хаос](../roadmap/i3-chaos.md) | review: сыграть руками на разных уровнях |
