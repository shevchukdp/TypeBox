# Changelog

All notable changes to TypeBox are documented here.
Version source of truth: the `VERSION` file; a git tag `vX.Y.Z` must match it (enforced in CI).

## [0.57.0] - 2027-01-02

### Для користувача

**Правий клік у консолі тепер відкриває меню TypeBox, а не меню Windows.** Раніше правий клік у полі введення показував стандартне меню редагування («Отменить», «Вырезать», «Копировать»…). Тепер відкривається власне меню TypeBox, згруповане як у TypeAndRun: редагування → дії з рядком («Створити псевдонім із рядка», «Перехід до…», QuickSearch) → налаштування (Настройки, Псевдонимы, Плагины, Тема, Язык, Перечитати конфігурацію, папка конфігурації) → програма. «Створити псевдонім із рядка» відкриває сторінку «Псевдонимы» з готовою карткою — «ОК» зберігає її у `TypeBox.ini`.

**Кнопки «ОК» / «Применить» / «Отмена» у налаштуваннях тепер доступні.** Раніше вони не реагували на кліки й не досягались через Tab: їх перекривали сторінки налаштувань (порядок z-order дочірніх вікон). Тепер кнопки лежать внизу праворуч під контейнером сторінок, ширина підбирається під локалізований підпис, вони видимі, клікабельні й доступні з клавіатури.

**Автозапуск можна увімкнути в налаштуваннях.** На сторінці Appearance з'явився чекбокс «Autostart with Windows». Його стан читається з `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`, і «ОК»/«Применить» змінюють той самий ключ, що й команда `autostart on|off|status`. «Отмена» нічого не змінює. Під `TYPEBOX_HEADLESS=1` запис/видалення ключа не виконуються — в журналі лише сухий рядок `autostart: [headless] would write|delete HKCU Run`.

<details><summary>Технічні деталі</summary>

- `EditProc`: перехоплення `WM_CONTEXTMENU` (координати з `lParam`, для клавіатурного виклику `(-1,-1)` — `GetCursorPos`), лог `ctxmenu: edit right-click handled`; під headless попап пригнічується (`ctxmenu: headless popup suppressed`), але сама побудова меню та диспетчеризация пунктів працюють (`ctxid 9117` у тестах).
- Кнопки: `SetWindowPos` у нижній правий кут клієнтської області діалогу, `DialogButtonWidth` за локалізованим підписом (мін. 75 logical px). Доказ клікабельності — хіт-тест `btninfo` (harness) у suite/gate.
- Автозапуск: єдиний вузол `AutoStartEnabled()`/`AutoStartApply(bool)`, спільний для чекбокса й слова `autostart`; чернетка живе в `Settings::autoStart` (тільки в пам'яті, не в INI).
- Нові harness-проби: `btninfo`, `setcheck`/`getcheck`, `editctx`, `ctxid`.
- Волна: suite `test-v0570.ps1`, gate `gate-v0570.ps1` (W6–W9), shot `shot-fixpack.ps1`.
- Мінлянк-складання: 0 помилок, 166 попереджень = базовій лінії HEAD.

</details>




## [0.56.0] - 2027-01-02

### Для користувача

**Повний headless-закон для конфігу** — команди `search add|del` та `snippet add|del` більше ніколи не змінюють `TypeBox.ini` у headless-режимі: замість запису вони показують «[headless] would ...» і пишуть сухий рядок у журнал. Це остання дірка в гарантії, що тестові запуски не чіпають конфіг і не запускають програми.

**Зручніше контекстне меню консолі** — пункти згруповано за змістом, як у TypeAndRun: редагування → дії з рядком («Створити псевдонім із рядка», «Перехід до...», QuickSearch) → налаштування → програма. Усі команди лишилися на своїх місцях у dispatch, нічого не зникло.

**Підказка псевдоніма для частих шляхів тепер рідною мовою** — раніше повідомлення було hardcoded українською; тепер воно локалізоване (EN/RU/UK, для інших мов EN-запасний варіант).

**Підготовка до підпису програми** — у CI додано необов'язковий крок Authenticode-підпису `TypeBox.exe` через Azure Trusted Signing або SignPath OSS (вмикається секретами репозиторію; поки секретів немає, збірка лишається непідписаною і проходить усі перевірки). Підпис знімає хибне спрацьовування Defender `Bearfoos.A!ml`.

<details><summary>Технічні деталі</summary>

- `RunUtilityCommands`: чотири гейти `if (g_headless)` перед `WS_(L"WebSearch"/L"Snippets", ...)` і `WritePrivateProfileStringW(..., nullptr, ...)` — `headless: would add/update/delete websearch|snippet ...` + `ShowAnswer` + `EXC_PLUGIN`
- Контекстне меню (`ShowConsoleMenu`): перегрупування на 4 блоки з розділювачами; ID-константи та обробники `WM_COMMAND` не змінено
- i18n: `STR_PATH_SUGGEST` додано в кінець enum (`STR_LAST=249`, `kKeyNames=249`, `kExItems` [94]); `TrackPathUse` використовує `wsprintfW(buf, L(STR_PATH_SUGGEST), ...)` замість hardcoded UA; EN/RU/UK переклади, EN fallback
- `tests/gate/gate-v0490.ps1`: виправлено латентний клас false-positive з v0.50 — `-contains` → `-ccontains`, manifest-регекс терпить ` author=...`, `/plugdebug` тепер спочатку вводиться рядком, `tbtest shot ...` → typed-line `setmain` + Enter + `maintext`, додано позитивну headless-перевірку `4b_shot_headless_suppressed`
- `.github/workflows/build.yml`: кроки `Detect signing provider` (Azure Trusted Signing v2.0.0 або SignPath OSS v3 за наявності секретів), `signtool verify /pa /v` перед `Package`; дозволи `actions: read`, `id-token: write`; портативний zip лишається канонічним
- Suite `test-v0560.ps1` + gate `gate-v0560.ps1` (W1–W5: jumpto/--add=/quicksearch + 6 config-write гейтів із побайтовою ідентичністю INI) + `v0560` у `tools/ci-wave.ps1`

</details>

## [0.55.0] - 2027-01-02

### Для пользователя

**Перехід у діалог відкриття файлу (`jumpto`)** — наберите `jumpto C:\шлях\до\файлу`, коли відкритий стандартний діалог вибору файлу в іншій програмі: TypeBox підставить шлях у поле «Ім'я файлу». Кнопка в контекстному меню консолі «Перехід до...» підкаже формат. У headless-режимі нічого не надсилається іншим програмам — лише рядок «would fill» у журналі.

**Швидкий пошук (`/quicksearch`)** — новий пункт у контекстному меню консолі та перемикач у меню трея: `/quicksearch текст` шукає серед псевдонімів, команд плагінів та історії й показує перші збіги прямо в консолі. Читання без записів, працює і в headless-режимі.

**Додати ціль з Провідника (`--add=`)** — `TypeBox.exe --add="C:\шлях\до\програми.exe"` створює або оновлює псевдонім у `TypeBox.ini` (ім'я виводиться з назви файлу). Працює і для другого запуску, коли TypeBox уже відкритий. У headless-режимі конфіг не змінюється.

**Помітніший аудит псевдонімів** — `/checkconfig` тепер окремо повідомляє в журналі про знайдені «мертві» псевдоніми перед переліком виправлень.

<details><summary>Технічні деталі</summary>

- Word law: `jumpto` додано до `kHostWords` і до `$hostWords` у `tools/audit-words.ps1` (52 слова, 27 власників, 0 колізій); slash-форми `/jumpto`, `/quicksearch` не можуть конфліктувати зі словами плагінів
- `RunJumpTo` / `TryFillFileDialogPath` / `JumpTopCb` / `JumpChildCb` (`src/main.cpp`): `EnumWindows` → видимі `#32770` інших процесів (`GetWindowThreadProcessId` ≠ `GetCurrentProcessId`) → `EnumChildWindows` для `Edit` → `SendMessageTimeoutW(WM_SETTEXT, SMTO_ABORTIFHUNG, 400)`; жодного `SendInput`, жодного виклику під `TYPEBOX_HEADLESS=1` (`headless: would fill ...`), помилка UIPI повідомляється чесно
- `/quicksearch`: чистий read-only пошук по `g_aliases`, `g_plugins` (`GetCount`/`GetString`, з `PluginLoadAllowed`), `g_history`; відповідь у консоль через `InternalAnswer` + лог
- `--add=`: `TryAddTarget` у `Submit` (покриває введений рядок і WM_COPYDATA від другого екземпляра) + виявлення в аргументах `wWinMain` (`g_addTarget`); санітизація імені, захист від зарезервованих слів/колізій, headless dry-run без запису INI
- Трей: пункт 7 = перемикач QuickSearch (`[Type] QuickSearch`, збереження в INI, headless-noop), пункт 8 = Next theme (відновлено після зсуву ID); діапазон dispatch консольного меню розширено до `IDCT_JUMPTO`, виправлено недосяжний `IDCT_ALIAS_FROM_LINE`
- i18n (`src/i18n.h`): `STR_TRAY_QUICKSEARCH`, `STR_CTX_JUMPTO` додано в кінець enum; `kKeyNames` = 248, `kExItems` розширено [91]→[93] (EN/RU QuickSearch), `kCtxItems` [18] з 18-м перекладом «Jump to...» для всіх мов, `Lc()`/`L()` оновлено
- Suite `tests/suites/test-v0550.ps1` + gate `tests/gate/gate-v0550.ps1` (version pin 0.55.0, 26 DLL, audit-words, carried laws, D1/D2/D3, W1–W4 headless-закони jumpto/add/quicksearch) + `v0550` у `tools/ci-wave.ps1`

</details>

## [0.54.0] - 2027-01-01

### Для пользователя

**Псевдоним из строки мышью** — наберите в консоли путь (например, `C:\Program Files\...`), нажмите правую кнопку мыши и выберите «Создать псевдоним из строки». TypeBox сам выведет имя псевдонима из имени файла и откроет страницу «Псевдонимы» с уже заполненной карточкой — вручную копировать пути в настройки больше не нужно.

**Подсказка псевдонима для частых путей** — если вы запускаете один и тот же путь 5 и более раз, TypeBox один раз за сессию предложит готовый псевдоним (имя уже выведено) и подскажет, где его создать. Подсказка безопасна: под headless-режимом она никогда не появляется и ничего не запускает.

**Настройки: Tab и кнопки наконец на месте** — навигация клавишей Tab по элементам диалога настроек теперь доходит до кнопок «ОК / Применить / Отмена». Исправлен баг, из-за которого после смены монитора или DPI окно настроек могло сместиться за экран, а нижние кнопки оставались недоступны для нажатия: позиция окна теперь всегда притискивается к рабочей области.

**Аккуратный апгрейд без риска потерять настройки** — архив больше не содержит `TypeBox.ini`: программа сама создаёт стартовый конфиг при первом запуске, поэтому обновление никогда не перезапишет ваш текущий `TypeBox.ini`. Из архива убраны внутренние документы разработчика — остались только пользовательские (CONFIG, FEATURES, ACCESSIBILITY, LANGUAGE, PLUGIN_API, PLUGIN_GALLERY).

<details><summary>Технические детали</summary>

- Контекст-меню: новый пункт `IDCT_ALIAS_FROM_LINE` в `ShowConsoleMenu`; обработчик снимает строку с `g_edit` (GetWindowTextW), убирает кавычки, `ExeNameFromPath` выводит имя (санитизация до alnum/`_`/`-`), коллизии разрешаются суффиксом `_1`/`_2`…, затем `OpenSettings(hWnd, PG_ALIASES)` + пре-заполнение draft-строки (`g_draftAliases.push_back`) + `AliasesEditRow`. Таблица `kCtxItems` расширена [16]→[17]; все 20 языковых строк проверены на 17 колонок (исправлен сдвиг подписей в 10 языках)
- `TrackPathUse` (v0.54): map `g_pathUse` (ключ = lower path), счётчик + порог `ALIAS_THRESHOLD=5`; разовое предложение (`suggestedAlias.empty()`), имя из `ExeNameFromPath` + коллизионный суффикс; `ShowAnswer` + лог `alias suggestion:`. Жёсткий headless-noop (`if (g_headless) return`) — suite-и никогда не увидят предложение. Вызов в `Submit` после `RunLine` (`if (t != EXC_NONE)`)
- Диалог настроек: кламп `sx/sy` к рабочей области при создании (`SystemParametersInfoW(SPI_GETWORKAREA)`) — устаревшие `[Coordinates] SettingsX/Y` (смена монитора/DPI) больше не вытягивают ряд кнопок (client y=380) за экран; диалог больше рабочей области притискивается к левому/верхнему краю (не уходит в negative). Tab: `WS_EX_CONTROLPARENT` на диалоге + страницах и `WS_TABSTOP` в `MkOn` (подписи оставлены вне tab-цепочки); обработка через `IsDialogMessageW` в петле
- Дистрибутив (.github/workflows/build.yml, шаг Package): `TypeBox.ini` больше не копируется (стартовый INI генерирует `MaybeWriteStarterIni(false)` при первом GUI-запуске — headless-боксы его не пишут, поэтому laws suite не затронуты); `Copy-Item docs/*.md` заменён на явный user-docs allowlist (CONFIG/FEATURES/ACCESSIBILITY/LANGUAGE/PLUGIN_API/PLUGIN_GALLERY)
- Suite `tests/suites/test-v0540.ps1` (headless-noop law: 5× путь → 0 «alias suggestion» + would-run + carried-гарды) + gate `tests/gate/gate-v0540.ps1` (version pin 0.54.0, roster 26, audit-words, carried laws + D1 no-shipped-INI / D2 docs-allowlist / D3 root-docs на скачанных байтах) + composite `tests/shot-uxbatch.ps1`

</details>

## [0.53.0] - 2027-01-01

### Для пользователя

**Ctrl+Enter** — новый режим «keep-open»: строка выполняется как обычно (алиас, URL, файл, команда), но консоль **остаётся открытой** для следующей команды. Раньше любой запуск прятал окно — теперь можно выполнить несколько команд подряд без повторного вызова хоткеем. Обычный Enter работает как раньше (выполнил → спрятал); авто-скрытие по таймеру (если включено) не тронуто.

Найти новшество легко: строка шпаргалки `hotkeys` дополнена сегментом «Ctrl+Enter keep-open», а `/help` — строкой «Ctrl+Enter runs the line but keeps the console open». Ничего не запускается и не отправляется под headless-режимом (закон v0.50.1 не нарушается); новых командных слов нет (хорд, word law не тронут), ABI v1 стабилен.

<details><summary>Технические детали</summary>

- Одноразовый флаг `g_keepOpenNext` (паттерн `g_elevateNext`): ставится в Enter-обработчике при зажатом Ctrl (под headless авторитет — бит MK_CONTROL в lParam: tbtest-флаг `ctrl` постит его; `GetKeyState` прочёл бы живую клавиатуру человека — та же ловушка, что у Shift+Enter), потребляется в НАЧАЛЕ `Submit` — ни один ранний выход (пустая строка / plugin-ответ / internal-ответ / bare `su`) не может протечь в следующий обычный Enter
- Хвост `Submit`: keepOpen → `ResetET()` + лог `Ctrl+Enter: keep-open mode (console stays visible)` + return — `HideBox` пропускается; таймер авто-скрытия (если включён) продолжает действовать при простое; ввод всё равно убивает его (WM_CHAR-guard)
- `DdPick`: одноразовый флаг сбрасывается на КАЖДОМ раннем выходе (header-ряд, устаревшее выделение) — Ctrl+Enter, который не дошёл до Submit, не может протечь; `DdPick(true)` (выбранный ряд) → Submit потребляет флаг: Ctrl+Enter на выбранном ряду тоже оставляет консоль открытой
- discoverability: `/help` += строку про Ctrl+Enter; cheat-sheet v0.52 += сегмент «Ctrl+Enter keep-open» (Contains-ассерты v0520 остаются зелёными)
- Suite `tests/suites/test-v0530.ps1` + gate `tests/gate/gate-v0530.ps1` (carried laws байт-идентичны зелёному gate-v0520, K1–K3 keep-open-законы на скачанных байтах) + composite `tests/shot-keepopen.ps1` (консоль ЗАХВАЧЕНА открытой после Ctrl+Enter)

</details>

## [0.52.0] - 2027-01-01

### Для пользователя

Одна команда **`hotkeys`** печатает всю клавиатурную шпаргалку TypeBox одной строкой: какое сочетание вызывает консоль (и чем оно зарегистрировано — RegisterHotKey или low-level hook), Alt+1..9 для выбора строки, Enter/Shift+Enter, Tab, Esc, стрелки, Home/End, принятие ghost-текста, Ctrl+S (в избранное), Ctrl+R (поиск по истории) — всё в одном ответе, который можно скопировать или заскринить. Данные берутся из живого состояния, а не из статичного текста: если хоткей занят другим приложением и перешёл на hook-режим, шпаргалка это покажет.

Шпаргалка — чистое чтение: ничего не запускается и не отправляется, под headless-режимом безопасна по построению. Слово `hotkeys` добавлено в реестр host-слов (audit-words), плагин его занять не может.

<details><summary>Технические детали</summary>

- Utility-слово `hotkeys` в `RunUtilityCommands` (паттерн `pos`/`stayawake`): ответ одной строкой из живого состояния — `HotkeyText(g_hotkey)` + новый глобальный `g_hkModeText` (ставится в `ApplyHotkey`: `[RegisterHotKey]` / `[low-level hook]` / `[headless: not registered]` / `[disabled]`), затем контракты: Alt+1..9 (WM_SYSKEYDOWN), Enter/Shift+Enter (kill last alias), Tab (accept/complete), Esc (close list → hide), Up/Down (rows/history), Home/End, ghost accept (End/Right), Ctrl+S (favorites), Ctrl+R (bck-i-search), указатель на `/help`
- `g_hkModeText` объявлен рядом с `g_hotkey` (строка ~184) — виден и `ApplyHotkey`, и `RunUtilityCommands`; существующая boot-строка лога `hotkey: ...` не тронута
- `tools/audit-words.ps1`: `$hostWords` += `hotkeys` (9 bare host words) — коллизия с плагинами невозможна по построению
- Suite `tests/suites/test-v0520.ps1` + gate `tests/gate/gate-v0520.ps1` (carried laws байт-идентичны зелёному gate-v0510) + composite `tests/shot-hotkeys.ps1`

</details>

## [0.51.0] - 2027-01-01

### Для пользователя

Появилась «витрина скоростей» TypeBox — команда **`/perf`**. Она отвечает одной строкой-карточкой: сколько занял запуск, сколько памяти ест консоль в прогретом виде и после серии запросов (заодно это дым-тест на утечки), как быстро плагины отдают строки автодополнения (медиана и 95-й перцентиль) и сколько рисуется один кадр выпадающего списка. Рядом с каждым замером — `ok` или `FAIL` против фиксированных порогов (6 гейтов).

Для CI и автоматизации есть режим **`TypeBox.exe --perf`**: он полностью стартует, прогоняет измерительную нагрузку (1100 циклов обращений к плагинам + отрисовка кадров), печатает карточку в stdout и возвращает код 0, если все пороги пройдены, либо 1 — любой провал виден сразу, без разбора логов.

Всё замеряется внутри процесса: под headless-режимом ничего не запускается и не отправляется, новых командных слов нет ( `/perf` — внутренняя команда, как `/stats`), поведение GUI и ABI не изменились.

<details><summary>Технические детали</summary>

- Ядро измерений (`src/main.cpp`): QPC-таймеры (`QueryPerformanceCounter` — `GetTickCount64` с его ~15 мс слишком груб для порогов 5/16 мс); пул QPC-сэмлов ET-задержек (кап 64K) добавлен внутрь `PluginEtRows` — реального ABI round-trip, который drop-down платит на каждое нажатие клавиши
- 6 жёстких гейтов по спецификации report-card: `plugins_load ≤ 100 ms`, `working_set_warm < 40 MB` (бюджет §4b ROADMAP), `working_set_growth < 2 MB` (дым-тест утечек), `et_p50` измерим, `et_p95 ≤ 16 ms`, `dropdown_redraw ≤ 5 ms`; `cold_start`/`hot_start` — только наблюдаемость
- Циклы ET с уникальными строками намеренно обходят кэш результатов (8 записей на плагин) — каждый цикл реальный round-trip; кэш ограничен, поэтому рост памяти меряет настоящие утечки, а не churn кэша
- `dropdown_redraw`: медиана из 5 кадров синтетического 100-строчного drop-down, нарисованного в memory-DC (состояние drop-down берётся на время и восстанавливается; если реальный drop-down открыт — закрывается, как Esc)
- `--perf`: полный boot → workload 100+1000 циклов × все плагины + 5 кадров → карточка в stdout (pipe-safe `WriteFile` + `AttachConsole` fallback — `GetConsoleMode` отклонил бы редирект-пайп) → exit 0/1; `/perf`: live-карта с меньшим workload (20+80 циклов, 3 кадра), сплющенная карточка идёт в строку (headless-закон `/help`), вердикт в лог
- `psapi`/`GetProcessMemoryInfo` для working set; `idle_cpu` из спецификации выброшен (60-секундный сэмплинг враждебен CI, message loop событийный)
- Suite `tests/suites/test-v0510.ps1` + gate `tests/gate/gate-v0510.ps1` (P1–P6 perf-законы на скачанных байтах + baseline.perf информационно) + composite `tests/shot-perf.ps1`

</details>

## [0.50.1] - 2027-01-01

### Для пользователя

«Headless-закон» теперь действует полностью: под `TYPEBOX_HEADLESS=1` (режим автоматизации/CI) TypeBox **ничего не запускает**. В v0.50.0 был закрыт только shell-mode fallback; остальные пути запуска — алиасы, системные алиасы, веб-поиск, сниппеты, URL, почта, файлы и папки, PATH-каталоги, скрипты и stayawake — всё ещё могли что-то открыть. Теперь каждый из них вместо запуска пишет в лог `headless: would run (...)` / `headless: would send (...)`.

На практике: автоматизация, которая гоняет TypeBox в headless-режиме, может безопасно подавать любые строки — ничего не откроется, почтовый клиент не запустится, экран не будет «бодрствовать». Каждая подавленная строка оставляет понятный след в логе, а в Usage/историю не попадает (строка не считается исполненной).

Новых командных слов не добавилось, поведение GUI не изменилось, ABI стабилен.

<details><summary>Технические детали</summary>

- 10 новых гейтов в fallback-цепочке `RunLine` (`src/main.cpp`); каждый возвращает `EXC_NONE` — подавленные строки не попадают в RecordUsage/confetti/историю (прецедент shell-mode-фикса v0.50.0):
  - `alias` → `headless: would run (alias suppressed): <cmd>`
  - `sysalias` → `headless: would run (sysalias suppressed): <cmd>`
  - `websearch` → `headless: would run (websearch suppressed): <name> -> <url>` — гейт стоит ДО строки лога `websearch:`, чтобы zero-launch guard никогда не видел websearch-запись под headless
  - `snippet` → `headless: would send (snippet suppressed): <word>` — сниппеты шлют ввод (SendInput) в окно за консолью
  - `url` / `email` → `headless: would run (url|email suppressed): <...>`
  - `file/folder` → `headless: would run (file suppressed): <path>` — гейт до hygiene-confirm + shell open
  - `path` → `headless: would run (path suppressed): <candidate>`
  - `script` → `headless: would run (script suppressed): <word> (<path>)` — гейт до security-confirm + shell open
  - `stayawake` → `headless: would run (stayawake suppressed): <arg>` — power-команда (SetThreadExecutionState); EXC_NONE даёт строке дойти до shell-mode отказа, ничего не записывается
- Зеркалит существующий гейт timer-пути (`scheduled: [headless] would run`) и shell-mode-фикс 5f79aac
- Suite `tests/suites/test-v0501.ps1` (28 asserts, фазы p0–p6: clean boot; alias/sysalias; websearch/snippet; url/email; file/path/script с фикстурами до старта хоста; shell-mode carry + stayawake; guards zero-launch-log / zero-new-PID / no-new-files)
- Gate `tests/gate/gate-v0501.ps1` + composite `tests/shot-headless.ps1` (release-gate и CI-шот)
- Известный follow-up: `search add` / `snippet add` пишут INI-конфиг и под headless НЕ гейтятся (класс config-management, намеренно —logged в RESEARCH_PLAN)

</details>

## [0.50.0] - 2026-12-31

### Для пользователя

Появился новый плагин **color** — цвет пикселя под курсором одной командой. `color` (без аргументов) читает пиксель под курсором мыши и отвечает `color: #RRGGBB (R,G,B) at X,Y`. `color #RRGGBB` (или `color RRGGBB`) отвечает чипсом цвета `color #RRGGBB: RGB(R,G,B)`; неверный hex отвечает справкой `color: usage: color | color #RRGGBB`.

Плагин полностью офлайн: только чтение экрана (GetCursorPos + GetPixel), нет сети, нет реестра, нет окон. Под `TYPEBOX_HEADLESS=1` плагин не читает экран и пишет `color: would run (headless)`.

Новых командных слов кроме `color` не добавилось, ABI стабилен.

<details><summary>Технические детали</summary>

- Новый пример плагина `examples/plugin_color/color.c` + `color.tbplugin.json` (ABI v1, слово `color`)
- `color` — пиксель под курсором: GetCursorPos + GetDC(NULL) + GetPixel, ответ `color: #RRGGBB (R,G,B) at X,Y`
- `color #RRGGBB` / `color RRGGBB` — чипс цвета: `color #RRGGBB: RGB(R,G,B)`; неверный hex — `color: usage: color | color #RRGGBB`
- Под `TYPEBOX_HEADLESS=1`: экран не читается, пишется `color: would run (headless)`, возвращается TbNoRun()
- Оффлайн: без сети/реестра/окон; линкуются gdi32 + user32; сборка MinGW + MSVC
- 26-й плагин в розстре (25 существующих + color)
- Фикс headless-закона (хост): shell-mode fallback больше НЕ исполняет `cmd.exe /c <line>` под `TYPEBOX_HEADLESS=1` — вместо этого логирует `headless: would run (shell mode suppressed)` (дыру поймал guard wave-suite v0.50.0; `execShell` по умолчанию true, а гейт `g_headless` в fallback отсутствовал)

</details>

## [0.49.0] - 2026-12-31

### Для пользователя

Появился новый плагин **shot** — скриншоты экрана одной командой. `shot now` делает снимок всего экрана, сохраняет PNG в папку `[Shot] Folder=` (по умолчанию `Shots\` рядом с программой) и копирует картинку в буфер обмена. Ответ в консоли: `shot: saved <путь> (clipboard)`.

Плагин полностью офлайн: нет сети, нет реестра, только файл и буфер обмена. Под `TYPEBOX_HEADLESS=1` плагин не делает снимок и пишет в лог `would run`.

Новых командных слов кроме `shot` не добавилось, ABI стабилен.

<details><summary>Технические детали</summary>

- Новый пример плагина `examples/plugin_shot/shot.c` + `shot.tbplugin.json` (ABI v1, слово `shot`)
- `shot` — справка; `shot now` — полноэкранный скриншот (primary monitor), GDI+ BMP→PNG, CF_BITMAP в буфер обмена
- Имя файла: timestamp `YYYYMMDD_HHMMSS.png`, папка из `[Shot] Folder=` (по умолчанию `Shots\`)
- Буфер обмена: CF_BITMAP через OpenClipboard/SetClipboardData
- Под `TYPEBOX_HEADLESS=1`: логирует `shot: would run`, не создаёт файл, не трогает буфер
- 25-й плагин в розстре (24 существующих + shot), слово `shot` уникально (audit-words: OK)

</details>

## [0.48.0] - 2026-12-26

### Для пользователя

Главное в этом выпуске: **TypeBox теперь доступен для скринридеров**. Выпадающий список команд виден программам чтения с экрана (NVDA, Narrator и др.) как обычный список: каждая строка — отдельный элемент `ListItem` с именем, состоянием выделения и координатами на экране. `Enter` на строке вызывает её, а перемещение подсветки не запускает команду. Заголовки секций (избранное) остаются просто заголовками без лишних элементов управления.

Также убран «phantom» в дереве элементов: иерархия стала плоской и без дублей и фантомных узлов при обходе скринридером. Единые идентификаторы элементов не сталкиваются между деревом консоли и выпадающего списка разных окон.

В безголовом режиме (`TYPEBOX_HEADLESS=1`) провайдер не загружается, `WM_GETOBJECT` не отвечает, а попытка запуска строки пишет в лог `would run` и ничего не стартует.

Новых командных слов не появилось, ABI стабилен, регрессии геометрии заголовка дроп-дауна нет.

<details><summary>Технические детали</summary>

- Реализован UIA-провайдер TypeBox: выпадающий список экспонируется как `List`, строки — как `ListItem` (`IRawElementProviderSimple`). Доступны свойства `Name`, `IsSelected`, `BoundingRectangle`; поддерживаются паттерны `Invoke` (активация по `Enter`) и `SelectionItem` (перемещение фокуса/подсветки без запуска).
- Заголовки секций (избранное) не несут паттернов управления.
- Убран phantom-элемент: иерархия UIA плоская (корень → строки), обход не порождает дубли и фантомные узлы.
- Единые 3-элементные runtime-id `{TB, kind, idx}` для корней и строк всех окон; идентификаторы не коллизируют между деревом консоли и деревом выпадающего списка.
- В режиме `TYPEBOX_HEADLESS=1` провайдер отсутствует, `WM_GETOBJECT` не обслуживается, путь запуска строки логирует `would run` и не выполняет ничего.
- Новых командных слов нет; ABI стабилен; регрессия геометрии `dd-title` нулевая (два зелёных прогона CI, регрессия, `aliases-browse` и `shot`).

</details>

## [0.47.0] - 2026-12-27

### Font fallback cascade - CJK, Cyrillic and emoji rows no longer tofu when the console font lacks the glyphs

![font-cascade](docs/screenshots/font-cascade.png)

- **`[Font] Cascade=<faces>`** - a new optional INI key lists fallback font faces (`;`- or `,`-separated, e.g. `Cascade=Segoe UI Symbol;Microsoft YaHei UI;Nirmala UI`, max 8). When the main console font has no glyph for a character, TypeBox now picks the FIRST cascade face that covers the codepoint and draws that glyph with it - on the drop-down suggestion rows and on the Font studio preview line. CJK alias names, emoji and mixed-script rows render instead of tofu boxes.
- **Off by default, exact old behavior** - no key or an empty value means cascade OFF: the old code path runs with zero new work (no range probing, no per-glyph font switching, same row metrics as before).
- **Honest about missing faces** - a face that is not installed is named once per load in the log (`[Font] cascade: face 'X' not installed - GDI will substitute`) and is never picked for a glyph, so a typo can never blank a row; the host never crashes on a broken cascade (faces whose Unicode ranges cannot be loaded are dropped at pool build).
- **No registry writes, no network** - face coverage is probed app-local via `GetFontUnicodeRanges` at pool build (one-shot cost per face, milliseconds); the console edit itself stays a standard control and rides Windows GDI font linking, as documented in CONFIG.md.
- **Implementation** - `SplitCascade()` parse + dedupe (case-insensitive) + cap 8; `CascadeFaceInfo` pool (name + HFONT + sorted UCS-4 ranges + metrics) rebuilt wherever the drop-down font is rebuilt (`DdEnsureFont`) and freed wherever it dies (`WM_DESTROY`), same lifecycle as the primary font; `PaintDropDown` switches font per codepoint run only when the pool is non-empty; row height rides the tallest face so CJK never clips; Font studio preview becomes an owner-drawn sample line `Привет 世界 🙂 AaBb0123` painted across the draft face + the committed cascade pool; a private ABI shim resolves the Vista+ `GetFontUnicodeRanges` export by name (MinGW-w64 headers still carry the pre-Vista `WCRANGE` shape).
- **Tests** - wave suite `tests/suites/test-v0470.ps1` (26 asserts in 4 phases: installed-faces roster log + CJK alias row + row geometry; off-phase exact-old-behavior with no cascade log; missing-face named-once + no crash; an edited roster picked up by a fresh load) run twice per release law; `tests/gate/gate-v0470.ps1` gates the downloaded release bytes including the roster and missing-face probes; CI wave QA runs the suite on every push. No new command word - the 24-plugin roster and the word law stay unchanged.

## [0.46.0] - 2026-12-27

### Console page language - make `/help` answer in Russian while the settings stay in English

![lang-console](docs/screenshots/lang-console.png)

- **Per-page language override (RI3 #222)** - a new optional INI key `[Language] Console=<code>` runs the **console page** (command answers like `/help` and `/welcome`, drop-down rows, the console menu/cue/status bar) in a different language from the rest of the app: `[UI] Language=en` + `[Language] Console=ru` answers the console in Russian while the Settings dialog, tray and updater dialogs stay English. No key (or an empty value) = the console inherits `[UI] Language`. No new command word, no plugin touched - the 24-plugin roster stays unchanged.
- **Unknown code = inherit + one log line** - `Console=xx` (anything outside the 20 known codes) silently falls back to the global language but logs exactly one line per apply: `[Language] Console=xx unknown code, inherited global language`.
- **Implementation** - a new i18n slot `g_consoleLang` + the `Lc()` resolver (a mirror of `L()` whose tiers index the console-page language); `ConsoleLangFromCode` is exact-match against `kLangs` only (no auto-detect tail); `ApplyConsoleLang()` runs at boot and on Settings apply (a re-read picks the key up); 83 console-surface call sites switched `L(` -> `Lc(`, Settings/tray/updater surfaces keep `L(`.
- **Tests** - wave suite `tests/suites/test-v0460.ps1` (19 asserts in 4 phases: console RU while settings stay EN; full-inherit RU; unknown-code EN fallback with the log-once line; explicit ru-on-ru) run twice per release law; `tests/gate/gate-v0460.ps1` gates the downloaded release bytes including the unknown-code log probe; CI wave QA runs the suite on every push.

## [0.45.0] - 2026-12-26

### Alias editor - pick the action file with a Browse button instead of typing paths

![aliases-browse](docs/screenshots/aliases-browse.png)

- **Settings > Aliases: Browse button** - a `Browse...` button next to the action field opens the native file chooser (`GetOpenFileNameW`), quotes the picked path when it has spaces and inserts it into the alias action edit; the button adds no command word, so the v0.36 word law and `audit-words` stay untouched (24-plugin roster unchanged).
- **Headless law** - under `TYPEBOX_HEADLESS=1` (or `[UI] Headless=1`) the chooser is suppressed to the log line `browse: [headless] dialog suppressed: [Browse...] file chooser` and nothing is picked, so suites stay quiet; a probe (`TYPEBOX_BROWSE_PATH`) can inject a fixed pick for tests.
- **i18n** - new `STR_AL_BROWSE` string at the tail of the pack (EN+RU compiled, other languages fall back to EN); the side-table column count grew accordingly and the i18n render gate stays green.
- **Tests** - wave suite `tests/suites/test-v0450.ps1` (delegates to `test-aliases-browse.ps1`, 25 asserts, run twice per release law) covers the button label RU/EN, the headless suppression log, the probe pick into the Action edit, the INI writeback, the invalid-path rejection and the carried contracts; `tests/gate/gate-v0450.ps1` gates the downloaded release bytes; CI wave QA runs it on every push.

## [0.44.0] - 2026-12-26

### Port helper - find what owns a TCP/UDP port offline, and kill it behind a two-press confirm

![port](docs/screenshots/port.png)

- **Port helper plugin** (ROADMAP-V1 §6, plugin ladder wave 5; Flow portviewer) - `port` lists bound TCP listeners and UDP endpoints with port and owning PID; `port <N>` resolves the owning PID(s) for local port N offline through Windows iphlpapi tables (`GetExtendedTcpTable` / `GetExtendedUdpTable`), no packets sent. `port kill <N>` asks for the same line twice within 60 seconds, then kills the owning PID(s); when `TYPEBOX_HEADLESS=1` (or `[UI] Headless=1`) no process is touched and it answers `port: [headless] would kill pid=... on port N`. `port cancel` clears a pending confirm, `[Port] Confirm=0` skips the two-press gate, and invalid ports answer `port: port must be 1-65535`.
- **Discoverability and word law** - ET rows (`port 80`, `port kill 80`, `port cancel`) and sidecar manifest `port.tbplugin.json` declares the unique word `port` (`words=1`).
- **24-plugin roster** - the zip now ships 24 DLLs; `audit-words` reports 50 unique words across 25 plugin owners (skeleton included, not in zip) and passes; wave suite 30/30 twice, regression 10/10, composite screenshot and downloaded-bytes gate cover the full roster.

## [0.43.0] - 2026-12-26

### Disk usage helper - size a folder offline and see its biggest entries

![du](docs/screenshots/du.png)

- **Disk usage plugin** (ROADMAP-V1 §6, plugin ladder wave 4; RI3 #233) - `du <dir> [depth]` scans a folder tree offline and read-only, answers with the total files and bytes, and lists the top entries at display depth `1..6` (default `1`; directories aggregate recursively). Quoted paths with spaces work, bad paths and depths get clear answers, and the scan is capped at 50000 files / depth 8 with an honest `(capped)` marker. No network, no writes, no side effects.
- **Discoverability and word law** - ET rows (`du .`, `du . 1`, `du Plugins 1`) and sidecar manifest `du.tbplugin.json` declares the unique word `du` (`words=1`).
- **23-plugin roster** - the zip now ships 23 DLLs; `audit-words` reports 49 unique words across 24 plugin owners (skeleton included, not in zip) and passes; wave suite 21/21 twice, regression 10/10, composite screenshot and downloaded-bytes gate cover the full roster.

## [0.42.0] - 2026-12-26

### Temp cleaner - inventory sizes, and a guarded wipe that never touches anything in headless mode

![cleantemp](docs/screenshots/cleantemp.png)

- **Temp inventory plugin** (ROADMAP-V1 §6, plugin ladder wave 3; RI3 #234) - `cleantemp` or `cleantemp list` scans the temp folder recursively and answers with file count and total bytes (`cleantemp: temp inventory: N file(s), B byte(s)`, capped honestly at 20000 files / depth 8). Read-only, no network, no side effects.
- **Guarded wipe** - `cleantemp wipe` asks for the same line twice within 60 seconds (two-strike confirm, `[CleanTemp] Confirm=1` default, `WarnSec=60` range 5-300; `cleantemp cancel` clears a pending confirm). The second press wipes temp files; when `TYPEBOX_HEADLESS=1` (or `[UI] Headless=1`) it never deletes anything and answers `cleantemp: [headless] would clean N file(s), B byte(s)`.
- **Discoverability and word law** - ET rows (`cleantemp list`, `cleantemp wipe`, `cleantemp cancel`) and the sidecar manifest `cleantemp.tbplugin.json` declares the unique word `cleantemp` (`words=1`).
- **22-plugin roster** - the zip now ships 22 DLLs; `audit-words` reports 48 unique words across 23 plugin owners (skeleton included, not in zip) and passes; wave suite 20/20 twice, regression 10/10, composite screenshot and downloaded-bytes gate cover the full roster.

## [0.41.0] - 2026-12-26

### HTTP status helper - type `httpcode 404` or `httpcode bad gateway` for an offline explanation

![httpcode](docs/screenshots/httpcode.png)

- **HTTP status helper plugin** (ROADMAP-V1 §6, plugin ladder wave 2) - `httpcode <code>` explains any of the embedded 4xx/5xx HTTP statuses (`httpcode 404` -> `404 Not Found - the requested resource could not be found`), and `httpcode <words>` finds the code by name (`httpcode bad gateway` -> `502 Bad Gateway`, `httpcode not found` -> `404 Not Found`). All matching is case-insensitive against the embedded offline table.
- **Clear validation** - codes outside 400-599 answer `httpcode: code must be a 4xx or 5xx HTTP status`; unknown codes answer `is not in the offline 4xx/5xx table`; unknown words answer `no match for '...' in offline 4xx/5xx table`; bare `httpcode` prints usage. No network, no files, no side effects.
- **Discoverability and word law** - ET rows (`httpcode 404`, `httpcode 401`, `httpcode 500`, `httpcode 503`, `httpcode bad gateway`) and the sidecar manifest `httpcode.tbplugin.json` declares the unique word `httpcode` (`words=1`).
- **21-plugin roster** - the zip now ships 21 DLLs; `audit-words` reports 47 unique words across 22 plugin owners (skeleton included, not in zip) and passes; wave suite 18/18 twice, regression 10/10, composite screenshot and downloaded-bytes gate cover the full roster.

## [0.40.0] - 2026-12-26

### Cron helper - type `cron 0 3 * * 1` for "Mondays 03:00" and the next five runs

![cron](docs/screenshots/cron.png)

- **Cron helper plugin** (ROADMAP-V1 §6, plugin ladder wave 1; RI3 #248) - `cron <min> <hour> <dom> <month> <dow>` turns a cron expression into plain words (`cron 0 3 * * 1` -> `Mondays 03:00`) and lists the next five local-time runs; `cron next <1-10> ...` picks how many runs to show. Month/day names (`jan`, `mon`), ranges (`1-5`), lists (`0,15,30,45`), steps (`*/15`) and six-field expressions with seconds first are accepted; bad fields answer with the offending field (`cron: minute: invalid value`). Pure calendar math - no files, no network, no scheduler, no side effects.
- **Discoverability and word law** - ET rows live in the dropdown (`cron 0 3 * * 1`, `cron */5 * * * *`, `cron next 5 0 3 * * 1`, ...) and the sidecar manifest declares the unique word `cron` (`words=1`).
- **20-plugin roster** - the zip now ships 20 DLLs including `cron.dll` + `cron.tbplugin.json`; `audit-words`, the wave suite (20 asserts x2), regression (10/10) and the downloaded-bytes gate cover the full roster.
- **QA gate lives in the build graph** - `CMakeLists.txt` runs `audit-words` at configure time and a `wave_qa` target runs the wave suite twice, regression, and the composite screenshot inside the canonical MSVC build; `tests/shot-wave.ps1` composes a real PrintWindow capture plus the read-back answer and log evidence.

## [0.39.0] - 2026-12-22

### Lying file names get an anatomy warning, trusted folders earn a green light

![trust](docs/screenshots/trust.png)

- **Filename hygiene** (RI3 #282) - a file whose name LOOKS like a document but IS an
  executable (`report.pdf.exe`, `invoice.doc.scr`) now stops at an anatomy warning before
  the shell opens it: the dialog shows the real path, explains that the LAST extension is
  the one Windows obeys, and asks YES/NO. Right-to-left override names (U+202E and friends,
  the trick that renders `gpj.exe` as something else) are caught by the same gate. Directories,
  `[Security] Hygiene=0` and trusted folders skip the warning; scheduled timers with a
  lying name are skipped at fire time with `skipped #N: ... (hidden file type - run it
  yourself)`. Headless test mode never pops a dialog - the log answers
  `security: blocked hygiene <risk>: <path>`.
- **Trusted folders** (RI3 #283) - `[Security] Trusted=` takes a semicolon-separated list
  of roots (Settings > Execution has the same field). Files inside a trusted root burn the
  GREEN lamp in the traffic-light preview instead of amber, and the hygiene warning stays
  quiet for them. Boundary math is strict: `GetFullPathName` + boundary backslash - no
  `..\..\` escapes, no sibling look-alikes (`C:\bin` vs `C:\binx`). `/checkconfig` now
  audits the list: `trusted N (M missing, B broad)` plus a line per dead folder and per
  whole-drive root.
- **Danger list refresh** - `bcdedit`, `netsh`, `regini`, `reg import`,
  `msiexec /x|/uninstall`, `wevtutil cl|el` join the confirm-before-run list; benign
  look-alikes (`echo bcdedit`) stay untouched.
- **`/help` and probes** - the help text grows a `Trust (v0.39)` line; the test harness
  gains `hygiene`/`hygienerlo`/`trustedit`/`trustlamp`/`dangercheck` probes (COPYDATA 39/41,
  WM_APP 41/42) so the whole trust surface is assertable headless.
- **QA stand rebuilt** - `tests/` (harness + wave suite + gate + regression) is back in
  git after the 2026-11-29 workspace wipe; see `tests/README.md`.

## [0.38.0] - 2026-11-21

### First run, find settings - the empty folder greets you, and Settings learns to search

![onboarding starter, welcome tour, settings search, DWM tint](docs/screenshots/first-run.png)

- **Onboarding** (ROADMAP-V1 v0.38 ①, ROADMAP #49) - a no-INI first start now **writes a
  starter TypeBox.ini** (`[Onboarding] FirstRun=0` + two visible defaults + sample aliases
  `wiki`/`note`), the console opens with a welcome line, and the FIRST successful run earns a
  tiny confetti burst (the Wox launch signal, 90 plain-GDI specks on one 33 ms timer). `/welcome`
  replays the seven-step tour any time. Headless stays law-abiding: never writes the INI, never
  throws confetti - the probes answer `confetti: skipped (headless)`.
- **Settings search** (ROADMAP-V1 v0.38 ②, ROADMAP #50) - a cue-bannered box above the page
  list filters all 16 pages by their titles **and every control label on them** (the corpus is
  collected once at dialog build); Enter jumps to the first match, clearing restores the list.
- **Idle AutoHide, made honest** (ROADMAP-V1 v0.38 ③, RI3 #212) - `[Show] AutoHide` now waits
  while the console itself is the foreground window (`[Show] AutoHideFocus=1`, default): the
  timer fires when "idle" finally means idle. `AutoHideFocus=0` restores the v0.29 semantics.
- **Follow-focus summon** (ROADMAP-V1 v0.38 ④, RI3 #214) - on multi-monitor desktops the
  console is summoned on the monitor that HOLDS THE FOCUS (work area centered, same ratios);
  single-monitor boxes and headless keep the exact old math. `[Show] FollowFocus=0` opts out.
- **DWM tint** (ROADMAP-V1 v0.38 ⑤, RI3 #216) - the Settings caption and border wear the
  theme: dark-mode caption for dark schemes, caption=bg, border=accent; `dwmapi` is loaded the
  house way (dynamic, optional) so Win7/8 and attribute-less builds just log `dwm: unavailable`.
  `[Show] DwmTint=0` opts out; the tray **Next theme** repaints the tint live.
- Harness grew `obstate`/`obconfetti`/`setsearch` (WM_COPYDATA - a raw cross-process LPARAM
  pointer is never dereferenced)/`followlog`/`dwmtint` probes plus `--onboarding-test`;
  the wave suite adds 25 asserts (starter contents + no-rewrite, headless starter silence,
  tour line + dialog law, search filter math, AutoHide timing, follow/dwm gates, old contracts).

## [0.37.0] - 2026-11-21

### Drag, drop, boot - files flow both ways, and the tray grows a switchboard

![drop-in, the draggable row, headless no-run law, tray theme cycle](docs/screenshots/drag-drop.png)

- **Drop-in** (ROADMAP-V1 v0.37 ①) - drag files onto the console and they land at the caret as
  quoted paths (shell `WM_DROPFILES` -> `EM_REPLACESEL`, spaces handled); `[UI] DropIn=0` keeps
  the line untouched and just logs `drop-in: ignored (...)`
- **Drop-out** (ROADMAP-V1 v0.37 ②, CmdPal 0.97 parity signal) - press and move on a drop-down
  row that *is* an existing file (a history line, a path candidate) starts a real OLE drag: a
  hand-written minimal `IDataObject`/`IDropSource` pair offers `CF_HDROP` + `CF_UNICODETEXT`, so
  Explorer, chat apps and editors receive a genuine file copy - no temp files, no shell tricks.
  `[DropDown] DragOut=0` disarms it. Under headless the OLE loop **never runs**: the log answers
  `would drag: <path>` and a click never turns into a run (offline-first law holds for drags too)
- **Tray switchboard** (ROADMAP-V1 v0.37 ④, ROADMAP #31) - the tray menu grows two more items
  beside Do Not Disturb: a checkable **Fuzzy matching** toggle and **Next theme** - both write
  the INI (`[Type] Fuzzy`, `[Theme] Name`) so the choice survives the restart; the console
  repaints instantly (`ApplyThemeVisual`) and an open drop-down rescan follows the fuzzy switch
- Test harness grew `dropfiles`/`dragself`/`dragrow`/`dragmove`/`clickrow`/`ddrows`/`traycmd`
  probes; the wave suite adds 25 asserts (drop-in quoting + gate, CF_HDROP payload self-test,
  the no-pick-on-drag law, tray toggles + INI, 6x reload/load stress)

## [0.36.0] - 2026-11-21

### The plugin workshop - an SDK, a word law, hot reload, and a stopwatch on every dll

![SDK header, sidecar manifest, /reload and ET counters](docs/screenshots/plugin-dx.png)

- **One-file SDK** (ROADMAP-V1 v0.36 row) - `include/typebox_plugin.h` carries the ABI types,
  `TB_EXPORT` for MinGW/MSVC and the authoring helpers `TbNoRun()` / `TbAnswer(text)` /
  `TbInfo(...)` / `TbPluginDirAt(self)`; the new reference plugin
  `examples/plugin_skeleton/skeleton.c` (+ its `hello.tbplugin.json`) is a copy-rename-build
  starting point kept OUT of the release zip and compiled by CI every run as the ABI proof.
  `AGENTS.md` spells the same contract for AI agents - spec in, working dll out
- **Sidecar manifests** - a dll may ship `<dllname>.tbplugin.json` (`words`, `author`,
  `hostmin`, `version`, `description`); at load the host enforces the v0.31 `audit-words`
  rule itself: a declared word that collides with a host command or another plugin's live/
  declared word blocks the load (`plugin manifest: "x" collides with <owner> - <dll> not
  loaded`), `hostmin` above the running host refuses too (`needs TypeBox X.Y.Z`), an unreadable
  sidecar warns and loads anyway, no sidecar is pure ABI-v1 compatibility. Settings > Plugins
  shows the manifest block and `(FAULTED)` markers
- **Hot reload** - `/reload <plugin>` (tab-completable, in `/help`) and the **Reload** button
  on Settings > Plugins: guarded `Unload` -> `FreeLibrary` -> fresh `LoadLibrary` -> rebind ->
  manifest re-read -> guarded `Load`; counters zero, ET caches drop, `plugin: reloaded <key>
  (Nms)` logs the cost. `/reread` now also drops every ET cache
- **Per-plugin performance track** (ROADMAP-V1 Section 4b) - `/plugdebug` appends ET fields to
  the v0.35 contract without touching it (`<key> ok <hits>/<avg>ms et <calls>/<avg>ms c<hits>`;
  the console curates six, the log keeps the whole roster); drop-down template results are
  LRU-cached per plugin (8 line-keys, 8 s TTL, invalidated by `/reread` / `/reload` / rescan);
  any `Load()` past the 20 ms budget logs `plugin: <key> Load took Nms`
- **Fault guard completed** - `Load`/`Unload` joined `RunString`/ET under the setjmp guard: a
  dll that faults in any export is retired for the session instead of taking the host with it
- **Fixed: reload landmine (0xc0000005)** - cliphist/sysmon/timer registered their message
  windows under the *exe's* module, so the classes survived `FreeLibrary` and a reload bound
  new windows to a `WndProc` in freed memory (WER blamed whichever dll had taken the address -
  pwgen one run, codec the next). All three now register under their own `HMODULE` and
  `UnregisterClassW` on `Unload`; cliphist's ring background brush is reused instead of
  leaking per load cycle
- `tools/audit-words.ps1` unchanged (still 45 words, still OK); i18n +5 EN/RU strings
  (reload usage/no-plugin/ok/fail + Settings button); CI builds `tbplugin_skeleton` explicitly;
  `test-v0360` 30/30 (dev mode), full old-suite regression re-run against the final exe

## [0.35.0] - 2026-11-20

### Dashboards, plugin DX & a calmer boot — three planned waves in one

![/stats dashboards, starred favorites, CSV history and the autostart word](docs/screenshots/dashboard.png)

- **`/stats`** (RI3 #208) - one console line shows it all: the last 14 days as a
  block-glyph sparkline (`▁▂▄▆█`), your top five commands with counts, and a plugin
  table. The day counters live in `Usage.dat` as reserved `day#YYYYMMDD` rows (pruned
  after 35 days), the plugin tallies as `plug#<dll>` rows - `#` keys never leak into
  rankings or candidates, so the v0.17 frecency contract is untouched.
- **History as CSV** (RI3 #207) - `/export history <file.csv> [redact]` writes a BOM'd,
  Excel-friendly CSV (`seq,command` header, quoted cells); `redact` keeps the words but
  drops every argument, so the file is safe for a bug report. `/import history
  <file.csv>` merges rows back: case-insensitive duplicates skipped, `[History] Max`
  honored. The bare `/export <file>` INI copy keeps its old contract byte-for-byte.
- **Favorites** (RI3 #223/#225) - `Ctrl+S` stars the highlighted drop-down row (or the
  whole typed line) into `Favorites.dat` (cap 512); `favs ` filters the starred board,
  and once you have stars the empty console opens as a board with `* favorites` /
  `* history` section headers. Headers are no-ops without favorites: arrows, Alt+digits,
  clicks and the ghost skip them, and the old drop-down gates never see them change.
  `favs` / `favs <text>` / `favs clear` keep the board inspectable from the keyboard;
  `favs` and `autostart` joined the reserved-word law.
- **Plugin DX, early from the v0.36 row** (RI3 #270/#275) - `/plugdebug` prints who
  answered, how often, how slow; every plugin call is now fault-guarded (a crashing
  plugin is marked broken and skipped for the session - the host survives one bad DLL);
  and the host pre-creates the portable writable home `Data\<dll>\` for each plugin.
- **Boot, early from the v0.37 row** (ROADMAP #31) - `autostart on|off|status` writes
  the quoted exe path to the HKCU Run key; the offline-first law now covers the
  registry too (headless answers `would write` / `would delete` and never touches it,
  `status` is a read). The tray menu grew a checkable **Do Not Disturb** item.
- Host plumbing: two new ET/dd candidate words (`favs`, `autostart`), `/stats` and
  `/plugdebug` in the internal command set, `advapi32` joined the link list (CMake and
  the documented g++ line), and the console-line answers reuse the `/day`
  `g_internalAnswer` idiom so the console stays open after `/export history`.

## [0.34.0] - 2026-11-20

### Time machine

![scheduled commands arming and listing, the DND switches keeping the night quiet](docs/screenshots/time-machine.png)

- **Scheduled commands** (ROADMAP-V1 #15) - type `in 10m <cmd>` or `at 18:30 <cmd>` and TypeBox
  runs that very line for you when the moment comes: durations take `90s / 10m / 2h / 1d` (a bare
  number means minutes, 30 days max), a past `at` means tomorrow - the alarm-clock way. Timers
  live in `Timers.dat` next to the exe (same TAB+UTF-8 dialect as `Usage.dat`), survive restarts,
  and their numbers are never reused. A timer whose moment passed while TypeBox slept is
  **missed**, not run: the log says so and the row is scrubbed - nothing ever blind-fires at boot.
- The dry-run contract reaches the time machine: under headless a due command is never executed,
  the log answers `would run`. Dangerous commands are skipped at fire time - even in a dry run
  (`skipped #N … (dangerous - run it yourself)`): no unsupervised wipers at 03:00.
- **`/timers`** lists who is armed and when (six rows plus an ellipsis keeps it one line),
  **`/cancel <n>` / `/cancel all`** disarm. Internal commands and other timers cannot be
  scheduled (no `in 10m /exit`, no timer recursion), and `in`/`at` are now reserved words.
- **Do Not Disturb** (ROADMAP #32, RI3 #220) - `/dnd [min]` shushes the execution sounds and every
  tray balloon (startup, `/sys`, update notice) - indefinite, or for N minutes; `/dnd off` ends it.
  `[Sounds] Quiet=22:00-07:30` arms the same silence nightly (a window that wraps midnight is
  fine). The log still tells the truth: suppressed sounds answer `sounds: suppressed (quiet)`.
- Two honesty fixes found by the suite: `/help` in headless mode now ALSO prints to the console
  (the GUI keeps its dialog, the old gates' suppression log is untouched), and the Shift+Enter
  alias-kill no longer listens to the human's physical Shift key under headless - only a real
  Shift-flagged Enter claims it.
- `test-v0340`: 50 assertions - arming & persistence & missed scrub, every duration form,
  tomorrow roll, `/timers` cap, cancel semantics, dry-run `would run`, danger skip, id sequence,
  DND on/status/window/off plus the live Quiet-window probe (midnight wrap included), reserved
  words, and the `/help` console line.

## [0.33.0] - 2026-11-19

### Write less

![ghost text completing the unique match, remembered arguments, snippets and search engines in Settings](docs/screenshots/write-less.png)

- **Ghost text** (ROADMAP-50 #11) - when exactly ONE suggestion literally continues what you
  typed, its tail appears dimmed after the caret, paint-only: it is never part of the line until
  you accept it. **End** (or **Right** at the end of the line) accepts; any further keystroke
  just narrows the guess down. The uniqueness rule is the contract - two rows sharing the prefix
  and the ghost stays silent, so accepting is never a gamble. Layout (`~`) rows and spell (`≈`)
  rows never ghost: they are corrections, not continuations. `[Type] Ghost=1` default; the
  drop-down title exposes the tail length to suites (`|g=N`, headless-only).
- **Per-slot argument memory** (RI3 #203, the TypeAndRun `%n` feeling) - run `ff a b` once and
  the words stick: the next `ff x` expands `%2` from memory, `ff` alone expands both. The words
  live next to your usage stats (`Usage.dat` keys `name#1..9`, field 6 - `/day` and ranking
  never see them), every alias and snippet gets its own slots, `[Type] ArgMemory=1` default.
- **Snippets** (ROADMAP-50 #17 + #59) - `[Snippets] sig=Best regards, %s` in the INI and typing
  `sig John Doe` puts the expanded text into the window that was behind the console (clipboard +
  one synthetic Ctrl+V; in headless test mode nothing is pasted - the log says `would paste
  N chars`). Snippets run through the same `%s/%1..%9` engine as aliases (and remember their
  words too), name their own ET rows and spell rows, and are managed from the console:
  `snippet add <name> <text with %s> | list | del` - collision-checked against aliases, plugin
  words and the reserved words. New Settings page, same edit-table feel as Aliases.
- **Search Engines Lite** (ROADMAP-V1 section 4a) - a `[WebSearch] name = https://…%s` row is a
  zero-DLL search plugin you invoke three ways: `g query`, browser-style `g:query`, and -
  with `[WebSearch] Bang=1` - the DDG form `!g query`. New console words `search add|list|del`
  and `search test <name> <query>` (test assembles the URL into the line; Enter is the only
  thing that opens it), `%s` present-or-appended, name `[A-Za-z0-9_-]{1,32}`, refuse-to-shadow
  rules identical to snippets. `search import <opensearch.xml>` is deliberately NOT here yet -
  that one needs the network, and it will ship when it can ship honest. New Settings page too.
- Settings grew two pages (Snippets, Search engines) and two EasyType switches (Ghost text,
  Remember arguments); the offline-first rule is untouched - nothing in this wave sends a
  packet, and the host still opens URLs only on a line you pressed Enter on.
- `test-v0330`: 40 assertions - ghost shown/End/Right/ambiguity/exact-match/bck-mode/switch-off,
  argument capture+recall+`Usage.dat` shape+`ArgMemory=0`, snippet expansion + would-paste +
  CLI CRUD + alias-priority + collision + ET completion, search CRUD + `%s`-append + all three
  invoke forms + `Bang=0` refusal + `search test` + charset + collision, both settings pages
  through the harness probes, roster 19 and v0.33 version pin.

## [0.32.0] - 2026-11-19

### Native typing

![layout rows marked ~, spell suggestions, the checkconfig v2 report](docs/screenshots/native-typing.png)

- **Layout fallback** (ROADMAP-V1 v0.32, the marquee for our RU/UA audience) - a word typed
  with the wrong keyboard layout on still lands: with ЙЦУКЕН active, the physical `l a z` keys
  print `дфя` and TypeBox finds the alias `laz` - in the drop-down, via Tab and on Enter
  (both directions, physical-key map of the 33 shared columns, digits pass through). Rows
  matched only through the other layout carry a `~` accent so the suggestion never hides that
  it crossed layouts, and a real same-layout hit always wins the tie. Exact-match only on
  Enter (never a guess), `[Type] LayoutFallback=1` default, prefix mode (`Fuzzy=0`) included,
  and the log marks the translation: `alias started: ghb (layout: при)`.
- **Spell-suggest** (ROADMAP #13) - when nothing matches the caret word at all, the drop-down
  offers up to three `≈ candidate` rows within 2 edits (bounded Levenshtein against alias
  names, plugin words, `~sysaliases`, quicklinks and the internal commands). The `≈` is
  display-only: picking the row writes the real word and Enter runs it.
- **`/checkconfig` v2** (ROADMAP #46) - the counters get a real audit: aliases whose target
  cannot be found anywhere (file, +.exe, PATH x {exe,bat,cmd,com}, URL, trusted shell host)
  are flagged `DEAD: name -> target` with a one-line fix (`maybe 'closest'`) - reported into
  the console (copyable) and the dialog, every finding logged as `checkconfig: dead alias`.
  Duplicate alias names are counted too.
- **Keystroke debounce** (ROADMAP-V1 section 4b, first perf-budget item) - the suggestion list
  rescans only when the caret word, its span or the search mode actually change; an identical
  keystroke reuses the cached list (the plugin `GetCountET` round-trips were the hot path).
  Headless builds expose the scan counter in the drop-down title (`|s=N`) for suite asserts.
- Settings -> EasyType page grew *Keyboard layout fallback*; `test-v0320`: 25 assertions -
  layout ET (alias + plugin word), the tie rule, spell row + pick-runs-the-real-word, the
  debounce counter, layout exec with the log marker, the full checkconfig report, Tab through
  the layout, `Fuzzy=0` prefix+layout, `LayoutFallback=0` fully off, INI round-trip, roster 19.

## [0.31.0] - 2026-11-18

### Wake-on-LAN + the word law

![wol and the 19-plugin roster](docs/screenshots/plugins-wave-19.png)

- **wol.dll** (gallery #19, RI3 #238) - `wol <MAC|name> [host [port]]` fires the magic packet
  (6x FF + 16x MAC over UDP broadcast, ws2_32 only). MAC spelling is yours: `AA:BB:CC:DD:EE:FF`,
  `AA-BB-...`, `AA.BB.CC.DD.EE.FF` or `AABBCCDDEEFF`. Named presets live in `[Wol]`
  (`gatepc = AA:BB:CC:DD:EE:FF 192.168.1.255 7` - target host/port optional per row),
  `Host`/`Port`/`Repeat` set the defaults, `wol list` shows the fleet (pure INI, zero network).
  **Headless = dry-run always**, same contract as `off`: `wol: [headless] would send magic
  packet to AA:BB:CC:DD:EE:FF via 255.255.255.255:9 (3 packets)` - suites cannot wake anything.
  The INI is parsed by the plugin itself (BOM-aware, mtime-cached rows) - immune to the
  kernel32 profile cache after external edits.
- **taskman 1.2: `restart` -> `relaunch`** - the roster audit found taskman's `restart <proc>`
  colliding with off.dll's reboot `restart`; the word law keeps `restart` with `off.dll`
  (alphabetics already made it win), taskman renamed its verb (answers now say
  `relaunch: <proc> - relaunched N process(es)`).
- **The word law is now machine-enforced**: `tools/audit-words.ps1` parses every example
  plugin's `k[]`/`GetString` words plus the host's own words (`pos`, `stayawake`) and FAILS
  the build on any collision - it runs inside `build-plugins`, CI and the release gate, so
  the v0.30.0 shadowing class of bug is structurally impossible.
- `test-v0310`: 26 assertions - dry-run matrix (4 MAC spellings, presets, per-row target,
  line overrides, Repeat=5), ET rows, the routing split (`restart` reaches off.dll,
  `relaunch` reaches taskman.dll, both proven via log lines), checklist 19 rows, wol
  toggle dead/alive; the suite is additionally zero-network.

## [0.30.1] - 2026-11-18

### Patch: the weather word split (release-bytes gate caught it)

The v0.30.0 release-bytes gate ran `weather Tokyo` against the full 18-plugin zip and got
nettools' one-liner instead of the v0.28 weather plugin's rich answer: plugin discovery is
alphabetical and the first `RunString` that claims the line wins - `nettools.dll` sorts
before `weather.dll`, so exporting the same first word silently shadowed the older plugin.
Per-wave suites had never seen it because each copied only its own plugin subset.

- `nettools` now owns only the short `w <city>` line; the full `weather` word is left to the
  `weather` plugin (feels/wind/today/tomorrow). `GetCount` 6 -> 5, ET rows follow.
- New permanent gate assertion (`n_no_shadow` in `test-v0300`): with all 18 plugins loaded,
  `weather Kyiv` must reach weather.dll (km/h + today/tomorrow present) and `w Kyiv` must
  answer the nettools one-liner - command-word collisions across the whole roster are now
  a suite contract, not a lucky discovery.
- Lesson recorded in the dev playbook: any new plugin word must be checked against the
  ENTIRE shipped roster, not just its own tests.

## [0.30.0] - 2026-11-18

### The plugin wave: four new plugins, checklist grows to 18

![four new plugins](docs/screenshots/plugins-wave-18.png)

- **nettools.dll** (gallery #15) - `ip` (public IP via checkip, cached `[NetTools] CacheSec`),
  `weather <city>` / `w <city>` (one line from wttr.in, last city kept in `[NetTools] LastCity`),
  `dns <host>` (GetAddrInfoW - answers offline for localhost/hosts names), `netinfo`
  (adapters: name, IPv4, mask, gateway), `ping <host> [n]` (ICMP echo, min/avg/max ms).
  Offline-first by contract: Load() and timers do zero network - requests ride typed lines only.
- **off.dll** (gallery #16) - `off [now|<min>|cancel]`, `restart [min]` (InitiateSystemShutdownExW,
  cancel via `shutdown /a`), `off sleep`, `off hibernate` (honest
  `hibernate: disabled in system - enable with powercfg /h on` when the registry says so),
  `off hybrid`, `off logoff`. `[Off] Confirm=1` demands the same line twice within `WarnSec`
  seconds. **Headless = dry-run always**: with `TYPEBOX_HEADLESS=1` every action answers
  `off: [headless] would run ...` - no shutdown/suspend/exit API is ever called, so the
  suites are safe by construction.
- **todo.dll** (gallery #17) - `todo <text> [when]` with a trailing when-parser
  (`today · tomorrow · mon..sun · +Nd · +Nh · HH:MM · YYYY-MM-DD`, combinable),
  `todo` list with `!!` overdue marks, `todo today`, `todo done <n>` (archives to DoneFile),
  `todo del <n>`. Persistence is one plain UTF-8 file (`[Todo] File=todo.txt` next to the exe).
- **json.dll** (gallery #18) - `json fmt|min|keys <text>`, `json get a.b[2].c <text>`
  (strings unquoted, values compact), `jwt <token>` / `jwt decode` (base64url header+payload,
  `iat`/`exp` humanized in UTC with an `expired` verdict). Pure computation - zero network,
  zero dialogs, by construction.
- Settings → Plugins checklist now shows all **18 rows** (list 400 logical px, hint moved to
  y=412, dialog 540 px) so every plugin is visible at a glance; `tbtest pltoggle` still
  scrolls rows into view before clicking.
- Gates: `test-v0300` - **59 assertions** on the real host (live `ip`/`weather`/`ping`,
  offline `dns`/`netinfo`, INI contract for dead endpoints, ET completion from the plugin's
  own rows, every power action proven a dry-run, todo persistence across restarts, jwt
  verdicts). Full regression v0.18.0→v0.29.0 re-run green.
- Two ABI traps were caught by the suite and fixed where they live: `GetAddrInfoW` needs
  `struct addrinfoW` in mingw-w64, and the IcmpSendEcho reply on modern Windows uses the
  **old iphlpapi layout** (Address first) - reading "Status" per the doc layout turns every
  successful ping into a fake failure (proven byte-for-byte with `icmpprobe.c`: offset 0 of
  an 8.8.8.8 reply is `08080808`).

## [0.29.1] - 2026-11-18

### Patch: the checklist grew into its shoes

- The DPI wave made plugin-checklist rows the height v0.25 always **intended** (20 logical
  px - comctl had been silently measuring the font instead), which pushed the last two of
  14 rows below the list's old 250 px viewport. The list now has 320 logical px (scales with
  the dialog, so all rows stay visible at every dpi), the hint label moved below it.
- The test harness scrolls the target row into view before clicking it (`LB_SETTOPINDEX`) -
  the way a human would - so toggle gates hit the tail rows too. `test-v0250` 23/23,
  `test-v0290` 28/28, release bytes re-gated by `gate-v0290`.

## [0.29.0] - 2026-11-18

![dpi](docs/screenshots/console-dpi.png)
*The same console, the same INI, two scales: 100% and 150%. Every pixel in the config is
96-logical now - TypeBox does the `MulDiv` for each monitor, text stays crisp everywhere.*

### The sharp-screen wave (Per-Monitor V2)

- **Per-Monitor V2 awareness** - set dynamically at startup (`SetProcessDpiAwarenessContext`,
  falling back to Per-Monitor, then to plain `SetProcessDPIAware`): no manifest, and an old
  Windows simply keeps the old behavior. Drag the console between a 100% and a 150% monitor -
  it re-scales in real time (geometry, console font, the 20 px status strip and its lamps /
  chips / clock, the drop-down) via `WM_DPICHANGED`, no restart.
- **The INI is 96-logical everywhere** (the contract, now written into docs/CONFIG.md):
  `[Show] Width/Height`, `[Positions]` presets, `[Font] Size`, the strip height, the
  640×460 settings dialog, drop-down row heights - all scale by `MulDiv(v, windowDpi, 96)`
  per window, so your config survives every monitor swap and every scale change.
- **Settings dialog, plugin checklist, theme-studio preview card, `MkOn` control grid,
  the font chooser and the font preview** all follow the tracked dpi (controls re-lay out
  at the right metrics; checklist rows are dpi-driven because comctl measures them before
  the scaled font lands).
- **Plugins ride the same wave**: the clip ring, the note editor and the timer mini-window
  rebuild their fonts on `WM_DPICHANGED` and adopt the system's proposed rect.
- **Testable at 100% scaling** - the machine under test is 96 DPI, so the wave ships with
  two honest gates: a windowless `TypeBox.exe --dpi-math` table (exact MulDiv values for
  96..240, CI-friendly) and synthetic `WM_DPICHANGED` injection through the harness
  (`tbtest dpichg <dpi>` / `fontinfo`), which re-enters the REAL handler with a
  dpi-correct proposed rect. Chain 96→144→240→96 must round-trip pixel-exact.
- Suite **test-v0290.ps1: 28/28** (boot log `dpi: per-monitor v2`, table vs PS-computed
  MulDiv, rect round-trip ±2 px, font metrics ratio ≥1.4×, drop-down/settings/checklist
  scaling, `pos center` at 150%); full regression **v0180..v0280 all green**.

## [0.28.0] - 2026-11-18

![weather](docs/screenshots/console-weather.png)
*`weather Kyiv` — one line: now (° + condition + feels + wind) plus today and
tomorrow highs/lows. Keyless Open-Meteo; the network wakes up only for a line you typed.*

### The weather wave (user request)

- **weather.dll** — plugin #14, the user's «плагин погоды, небольшая строчка со статусом
  погоды и прогнозом на 1-2 дня»: `weather <city>` answers one line — current °, condition,
  feels-like, wind — **plus today and tomorrow** highs/lows; `weather` alone = last cached
  place → `[Weather] City` → IP geolocation; `weather /clear` forgets the cache. All sources
  keyless: Open-Meteo geocoding + forecast, ipwho.is as last-resort geolocator; WMO condition
  labels localized RU/EN by `[UI] Language`.
- **Offline-first to the letter**: nothing touches the network at `Load()`, on a timer or in the
  background — a request goes out only when a `weather` line is typed, exactly like `yt` and
  `/update`. Every WinHTTP call is capped (`WinHttpSetTimeouts`, `TimeoutMs` clamped to
  1500..15000), so an unreachable network answers honestly in one line and never hangs.
- **New INI keys** (all optional): `[Weather] City= / Units=m|im / TimeoutMs=6000`
  — `im` switches to °F and mph.
- **Fixed on the way**: `jsonStr` in the winhttp plugins **double-encoded raw UTF-8 bytes**
  from JSON bodies (only `\uXXXX` escapes were meant to be re-encoded) — Cyrillic city names
  from the geocoder and Cyrillic `yt` titles rendered as mojibake; both plugins verified again.
  Also caught: `wsprintfW` mishandles `%+d` on this CRT (it AV'd inside the answer render) —
  plugin coding rule now baked in: explicit sign strings instead, `snprintf` for floats.
- **`test-v0280`: 25/25 gates** — live one-line format, cache identity, `/clear` → IP-geo,
  `no such place` honesty, ET Tab `weather /clear`, `[Weather] City=`, °F+mph after restart,
  TimeoutMs clamp, checklist toggle off→dead→re-enable (Weather row located by its own label),
  neighbours (`ts`/`yt`/`note`), settings self-test; offline-first proven by zero
  `weather handled` log lines before the first typed command.

## [0.27.1] - 2026-11-17

### Geometry fix — the console never "spreads out" again

Reported by the user: «окно иногда расползается на больший размер, чем функционально надо».
Two real causes, both fixed:

- **A `pos` slot no longer overwrites `[Show]`.** Previously `ApplyPosRect` wrote the slot's
  width/height straight into `[Show]`/`Width`/`Height`, so after e.g. `pos right` a one-line
  console stayed half-screen wide until restart — hide/show "restored" the bloated size.
  Now the slot keeps its own rect (re-applied on every show), `[Show]` stays the restore
  source, a manual drag releases the active slot, and a new **`pos reset`** returns to the
  `[Show]` home on demand. INI is still never rewritten.
- **Test-mode windows are now invisible.** Part of what the user was seeing were the
  automated suites' own windows: `pos` geometry and the type-pad landed on the work area.
  In headless mode `pos` applies the computed rect 32000px off both axes (identical math,
  human-safe), and the harness type-pad parks off-screen under `TYPEBOX_HEADLESS`/`TB_QUIET`.
- Suites: `test-v0230` pos gates now measure against the parked point (`rc − park`, DPI-space
  safe) and a new `t09b` gate proves `pos reset` returns the `[Show]` geometry.

## [0.27.0] - 2026-11-17

![ctrlr](docs/screenshots/console-ctrlr.png)
*`Ctrl+R` then a few keystrokes - the drop-down turns into a bash-style reverse
search over your own command history: newest first, `|bck` marks the mode,
Ctrl+R cycles deeper, Enter runs the selected line.*

### Power-user console wave

- **Ctrl+R reverse history search** (RI3 #12): bash-style. The drop-down becomes a live
  filter over `History.dat` (newest first), the status strip shows the `|bck` marker;
  Ctrl+R cycles to older matches, Enter runs, Esc restores the line you were typing,
  Tab exits keeping the filtered text. The translated `WM_CHAR` of the chord is swallowed,
  so no stray `r` ever lands in the edit.
- **/day** (RI3 #40): today's executions tally right in the console line. A per-day
  counter was added to `Usage.dat` (`word\tcount\tunix\tday\ttoday`) — backwards
  compatible with the TypeAndRun format.
- **/tabs url1 url2 …** (RI3 #10): batch browser opener — one Enter opens up to 10 URLs
  (bare hosts get `https://`), every open logged; the answer stays in the console line.
- **Headless test mode** (user request: testing must never disturb the human at the
  keyboard): `TYPEBOX_HEADLESS=1` (or `--headless-tests`, or `[UI] Headless=1`) parks the
  console, Settings and the clip ring off-screen, skips `SetForegroundWindow`/`SetFocus`,
  sounds, tray balloons, the OS hotkey registration and the low-level keyboard hook
  (probes post `WM_HOTKEY` instead), suppresses modal dialogs (with a log line), and
  opens URLs minimized-inactive. The test probe tool gained `TB_QUIET=1`: its right-click,
  Ctrl+Enter and pad clicks are posted as window messages, and the “minimise the
  foreground thief” hammer is gone. Nothing is faked — features stay fully testable,
  only the disturbance is parked.

## [0.26.0] - 2026-11-17

![yt](docs/screenshots/console-yt.png)
*`yt rust programming` - the top videos answered right in the console line,
durations and channels included. The thirteenth plugin, `yt.dll`, is the web
wave - and it still honours the offline-first rule to the letter (user request).*

### The web wave - user request

- ✅ **`yt <query>`** - video search without leaving the console. The answer line
  carries the top rows: `1) Title (12:34) Channel  |  2) ...`. Unicode queries
  (typed in Cyrillic, tested) go through percent-encoded UTF-8 untouched.
- ✅ **`yt <n>`** - opens the n-th result of the last search in the default
  browser; out-of-range n is answered with the valid range. `yt /clear` drops the
  cache. Tab completes `yt /cl` to `yt /clear` (the host ET now feeds plugin
  templates the whole line even after a space - caret-word `/…` no longer
  silences plugin completions).
- ✅ **Three tiers, offline-first honored** - `[Youtube] ApiKey` uses the official
  Data API v3 (googleapis.com) first; without a key the plugin tries public
  Piped and Invidious instances (a fresh list verified live, Piped probe before
  Invidious on each host, `[Youtube] TimeoutMs` per backend, `[Youtube] Instances=`
  to override); if everything is silent, the YouTube results page opens in the
  browser and the answer says so. **Nothing on the network happens at Load(), on a
  timer, or in the background** - the first packet leaves only when you press
  Enter on a `yt` line, exactly like `/update`.
- ✅ **Precedence & the checklist synergy** - plugins run before web quicklinks,
  so `yt` now shadows the built-in `yt` quicklink; ticking `yt` off in
  Settings → Plugins gives the quicklink back (both paths asserted in the suite
  via the log).
- ✅ `test-v0260.ps1`: 21 gates - version/13-plugins boot, offline-at-load (no
  plugin traffic before the first typed line), usage, live search rows
  (3..5 with `(mm:ss)` and `  |  ` separators), cache open/`/clear`/out-of-range,
  Cyrillic query round-trip, quicklink precedence in the log, dead-instance
  browser fallback, checklist rows=13 + yt off -> INI -> 12 enabled -> quicklink
  returns -> re-enable -> alive, ET Tab completion, neighbours (`ts`, `note`)
  unharmed.

## [0.25.0] - 2026-11-17

![note](docs/screenshots/console-note.png)
*`note list` - today's captures, plain `.md` files in a folder of your choosing.
The twelfth plugin, `note.dll`, is quick capture done the way the note apps do it -
studied from Obsidian QuickAdd and Joplin before a line was written (user request).*

### The capture + control wave - user requests

- ✅ **`note`** - a topmost capture editor: it opens with whatever the clipboard holds
  (capture first, organize later), **Ctrl+Enter** saves, **Esc** cancels. The file is a
  clean markdown note - `# title` from the first line, a `_Captured …_` stamp, body -
  named `2026-11-17-1423-privet-mir.md` so nameless captures still sort by time. The
  saved path lands on the clipboard.
- ✅ **`note + <text>`** - the QuickAdd bullet: appends `- [14:23] text` to today's
  journal `YYYY-MM-DD.md`, creating it with a `# YYYY-MM-DD` heading when missing.
- ✅ **`note list` / `note open`** - today's notes in one line; Explorer to the folder.
  Everything lives in `[Notes] Folder` - default `<exe>\Notes`, portable: point it at
  your vault and TypeBox writes plain files, no database, **no network, ever**.
- ✅ **Settings → Plugins is now a checklist** (user request) - every discovered dll is
  listed with a tick box; click a row to switch the plugin off (it stops being loaded,
  stops answering, greys out), click again to bring it back. Persisted to
  `[PluginState]` on OK/Apply - the INI stays the single source of truth, the dialog
  just makes it visible.
- ✅ **Hardening carried into the new plugin** - `note.dll` opens the clipboard against
  its own message-only window (the v0.24 lesson), reads config from the *host* exe side
  (portable default `exe\Notes`, not `Plugins\Notes`), and keeps ':' out of filenames
  the way NTFS demands (the ADS trap the first draft fell into).
- ✅ `test-v0250.ps1`: 22 gates - one-shot file content asserted from disk, journal
  heading + timestamped bullet, clipboard hand-off, `note list`, editor open/prefill/
  Ctrl+Enter-save/close, `[Notes] Folder` override across restarts, the checklist
  end-to-end (rows=11, click -> `[PluginState] note_Load=0` -> 10 enabled after
  restart -> the plugin truly silent -> re-click -> alive again), plus ABI neighbours
  (`ts`, `clip`) still answering with the twelfth plugin loaded.

## [0.24.0] - 2026-11-17

![ring](docs/screenshots/console-clipring.png)
*`clip ring` - the clipboard history as a topmost picker: arrows, Enter copies,
Ctrl+Enter types it into whatever sits behind the console, Esc closes. RI3 #260.*

### The clipboard-picker wave - RI3 #246, #260, #261

- ✅ **`clip ring`** (RI3 #260) - a compact always-on-top list pre-loaded with the ring:
  arrows move, Enter copies, Ctrl+Enter types, Esc or focus-loss dismisses; a second
  `[Clipboard] Ring=` global hotkey (`Ctrl+Alt+V` by default, blank = off) opens it from
  anywhere. The row preview shows `1) …` numbering and `(empty)` when the ring is clear.
- ✅ **`clip type <n>`** (RI3 #261) - the Ctrl+V that cannot be blocked: the entry is
  injected per character through `SendInput` (keybd_event fallback) into the window that
  had the focus, so apps that swallow synthetic pastes still receive it. `[Clipboard]
  TypeDelayMs=5` paces it for slow edits.
- ✅ **`sha256`** (RI3 #246, `util.dll` #12) - `sha256 file.bin` prints the digest (BCrypt,
  no subprocess) and copies it; `sha256 /verify SUMS [base]` understands both `sha256sum`
  GNU (`hash  name`, `*` binary flag) and BSD (`SHA256 (name) = hash`) formats, resolves
  relative names against the list directory or an explicit `[base]`, and answers
  `3 checked, all ok` / `3 checked, 1 FAILED: bad.txt` like `sha256sum -c`.
- ✅ **EasyType** - `GetCountET` now receives the **whole line**, so subcommand templates
  (`clip ring`, `clip type`, `sha256 /verify …`) complete properly, and Tab replaces from
  the line start when the candidate repeats what is left of the caret (`clip ri`+Tab →
  `clip ring`).
- ✅ **Hardening** found by the new suite: the host re-syncs its shown/hidden state when a
  plugin hides the console itself (one hotkey press is enough again); every bundled plugin
  opens the clipboard against its own message-only window - a wedged clipboard chain now
  fails fast instead of blocking the host thread; the ring ignores focus flicker within
  350 ms of opening (the host re-activates its window to print the answer).
- ✅ `test-v0240.ps1`: 24 gates - ring window class/items/selection keys, Enter-copy lands
  on the clipboard, Esc closes, empty ring; the forced typing asserted end-to-end by a
  real pad window that reads back exactly what was injected; `sha256` against known
  digests, clipboard round-trip, GNU/BSD/base/tampered/malformed lists; regressions of
  the full plugin matrix with the tenth plugin loaded.

## [0.23.0] - 2026-11-17

![pos](docs/screenshots/console-pos.png)
*`pos right` - the console docked into the right half of the work area, one
keystroke away from everywhere. The FancyZones vocabulary, console-first (RI3 #226).*

### The utilities wave - RI3 #226, #230, #250, #251

- ✅ **`pos`** (RI3 #226) - `left right top bottom tl tr bl br center q1..q4` place the
  console into work-area slots of the *current* monitor; `pos <name>` reads a
  `[Positions] name=x,y,w,h[,mon]` preset from the portable INI. The new spot survives
  hide/show and drags for the session, yet a restart still returns the console to its
  `[Show]` home - the INI is never rewritten behind the user's back.
- ✅ **`stayawake`** (RI3 #230) - the caffeine everyone installs separately, in the host:
  `SetThreadExecutionState(ES_CONTINUOUS|ES_SYSTEM_REQUIRED|ES_DISPLAY_REQUIRED)`,
  `stayawake 30` self-clears via a callback timer, `stayawake off` clears now, an exit is
  always a clean off. No extra process, no tray service, nothing on the network.
- ✅ **`ts`** (RI3 #250, `util.dll` #11) - the epoch converter that lives where you already
  type: bare `ts` answers `epoch | epoch-ms | ISO local | ISO Z`; `ts 1763385000`,
  millisecond epochs, `ts 2026-11-16T08:00+03:00`, bare-local ISO and `ts clip`
  (clipboard auto-detect) all answer in one selected line.
- ✅ **`slug`** (RI3 #251) - `slug Привет мир` → `privet-mir`, on the clipboard. Compiled
  RU/UA/BG translit (`ё→e`, `щ→sch`, `ъ/ь` split words), Latin diacritic stripping,
  trailing `snake`/`pascal`/`camel`/`upper` modes, unknown symbols collapse to a word
  boundary instead of mojibake - the filename branch the units plugin never covered.
- ✅ **EasyType** - `po` + Tab completes `pos`, `stayawake` and the `ts` templates are
  candidates too, all behind the usual `[Exec] Internal` / `[PluginState]` switches.
- ✅ `test-v0230.ps1`: 32 gates - exact slot geometry asserted against the live work area
  (`tbtest topwin`), the spot surviving hide/show, `[Positions]` presets, every
  `stayawake` answer + log line, `ts` epochs cross-checked against .NET (s and ms, Zulu,
  `+03:00`, now-delta ≤ 5 s, clipboard round-trip), `slug` in all modes including a
  Cyrillic run pushed through the new `tbtest setmainhex` (UTF-16LE - argv cannot carry it
  safely) - plus the settings self-test with the eleventh plugin loaded.

## [0.22.0] - 2026-11-16

![sysmon popup](docs/screenshots/sysmon-popup.png)
*`sys` answers the whole health readout in one line — copied to the clipboard,
and with `[Sysmon] Popup=1` even in a MessageBox. The tenth plugin, `sysmon.dll`,
is here — gallery #8.*

### System monitor — plugin gallery #8 (ROADMAP #7)

- ✅ **`cpu`** — real utilisation, not a lie: the percent is the **delta of two
  `GetSystemTimes` snapshots** taken by the plugin's own message-only window
  (`[Sysmon] SampleMs`, default 2 s). The very first call before the first tick
  answers `cpu: sampling (ask again in 2 s)` — there is no stale `0%`.

![sysmon console](docs/screenshots/console-sysmon.png)
*The `disk` readout in the console — fixed drives with free/total GB, one line,
already on the way to the clipboard when you type `sys`.*
- ✅ **`ram`** — `ram: 9.8 GB/31.3 GB (63%)` via `GlobalMemoryStatusEx`;
  **`batt`** — state + percent via `GetSystemPowerStatus`, `batt: no battery
  detected` on desktops; **`disk`** — one line per fixed drive
  (`disk: C: 157.1 GB/1860.4 GB | G: …`), `[Sysmon] DiskMinGB` hides small drives.
- ✅ **`sys`** — all four plus uptime as one line, **auto-copied to the clipboard**
  (5× retry when the clipboard is busy — the console answer never depends on it);
  `[Sysmon] Popup=1` adds the classic MessageBox the gallery spec asked for,
  and the console keeps the answer either way (console-first doctrine).
- ✅ **EasyType** — `sy` + Tab completes `sys`; all five commands are plugin
  candidates with the usual per-plugin `[PluginState]` switch.
- ✅ `test-v0220.ps1`: 17 gates — every readout's exact shape, the **sampling →
  ready transition** on a fresh host with `SampleMs=8000`, `DiskMinGB` hiding,
  clipboard parity with the console line, the Popup=1 MessageBox (shown, closed
  with OK, answer still in the console) and the ET Tab path; a `cbprobe` health
  gate aborts the run on a system-locked clipboard instead of blaming the host.

## [0.21.0] - 2026-11-16

![stopwatch](docs/screenshots/timer-mini.png)
*`timer 25m pomodoro` and the console answers, the tray balloon fires when it is
due; `sw` starts a topmost mini label that ticks while you work. The ninth plugin,
`timer.dll`, is here — gallery #7.*

### Timers & stopwatch — plugin gallery #7 (ROADMAP #6)

- ✅ **`timer <dur> [label]`** — countdowns from the console: `timer 5m tea`,
  `timer 90` (plain seconds), `timer 1h30m` (mixed `s`/`m`/`h` runs). When one is due
  a **tray balloon** ("tea - time!") + beep fires and the console flashes; up to
  `[Timer] Max` (8) run at once, each keeping its own slot and label.
- ✅ **`timer` / `timer list`** — a one-line inventory with time left per entry
  (`timer: 24:58 (pomodoro), 4:59 (tea) left`); **`timer stop [label]`** cancels the
  matching timer or, with no label, the soonest one. Unparseable duration answers
  `timer: use 90, 5m, 1h30m, 90s`.
- ✅ **`sw` / `sw reset`** — stopwatch: start / report (`stopwatch: 0:00:04`) / stop,
  reset zeroes it. While running it shows a **topmost mini label**
  (`stopwatch 0:00:03`) you can keep beside any window (`[Timer] MiniWindow=0` to
  hide, `Sound=0` for silent balloons). All timing lives on the plugin's own
  message-only window; `Unload` kills timers, window and tray icon — no ghost after `/reread`.
- ✅ **EasyType** — `tim` completes `timer 5m/10m/25m/stop/list`, `sw` completes
  `sw`/`sw reset`; the plugin registers with the host's per-plugin `[PluginState]`
  switches like the other eight.
- ✅ `test-v0210.ps1`: 21 gates — lifecycle, cap at `Max=2`, soonest-stop, a **real
  2-second due-fire** (the tick loop must clear the slot), stopwatch report format,
  mini-window create/destroy asserted through the host process window list, and the
  EasyType Tab path.

## [0.20.0] - 2026-11-16

![update](docs/screenshots/console-update-ask.png)
*Type `/update` and TypeBox asks the release API — the one and only place the
host ever touches the network, and only because you typed it. Newer version?
Download → **SHA-256 verified against the published digest** → staged →
"Restart and install?". Your `TypeBox.ini` is never touched by the installer.*

### `/update` — release check & install helper (RI3 #298, user request)

- ✅ **`/update`** — queries the GitHub Releases API once, compares `tag_name` with the
  running version (numeric, `v`-prefix tolerant), and offers the update as plain dialogs:
  download the release zip to `%TEMP%\TypeBox-update\`, verify its **SHA-256 against the
  digest published with the release** (a mismatch cancels outright — no "install anyway"
  on a broken digest; a release without a published digest asks you explicitly), unpack
  to a staging folder and prepare `install.bat`.
- ✅ **Automated install** — `[Update] AutoRun=1` (default): after verification the
  console asks "Restart TypeBox and install now?"; **Yes** and the host exits, the helper
  waits for the process to vanish, mirrors the staged tree over the app folder and
  relaunches TypeBox — the running exe never replaces itself, and **`.ini` files are
  excluded from the copy** (settings are the user's). `AutoRun=0` just stages the files
  and points at the folder.
- ✅ **Offline-first holds** — no background traffic: nothing phones home unless `/update`
  is typed; the opt-in `[Update] CheckOnStart=1` adds one silent startup check that only
  surfaces a tray balloon. `[Update] ApiUrl` mirrors the check (plain `http://` accepted
  only for loopback); the latest known tag + check time are cached and shown when the
  network is unavailable. Every step is logged (`/update: … available / digest verified /
  staged / installing via install.bat`).
- ✅ `test-v0200.ps1`: 11 gates against a fake localhost Releases API — ask dialog + version
  compare, sha256-verified staging, **digest-mismatch cancellation** (nothing staged),
  up-to-date path, offline path with cache display, missing-digest explicit-warning gate,
  `/help` advertises `/update`, and a real **AutoRun E2E**: host exits, exe is replaced,
  new instance runs, user INI provably untouched.

## [0.19.1] - 2026-11-16

*Regression fix for the user report "пропал вызов настроек": the v0.19.0 drag
handle turned the whole status strip into `HTCAPTION`, and `WM_NCHITTEST` cannot
tell which mouse button is down - so a right-click on the strip never became
`WM_CONTEXTMENU` and the console menu (Settings/Aliases/Plugins/…) did not open
there. With the default `Height=40` that dead zone was half of the console.*

- 🖱️ **Right-click on the status strip opens the console menu again** - the strip
  is claimed as a drag handle only while the **left** button is down
  (`GetAsyncKeyState(VK_RBUTTON)` guard); a right press falls through to the
  ordinary client-area path, and a defensive `WM_NCRBUTTONUP/HTCAPTION` handler
  opens the menu at the cursor even if the hit-test races.
- 🧪 Two new gates in `test-v0190.ps1`: real-mouse `SendInput` right-clicks over
  the edit line **and** the status strip must each raise the popup menu
  (`d7_rclick_edit_menu`, `d8_rclick_strip_menu`) - message-posting probes could
  not see this class of bug, so the suite now clicks for real.
- ✋ Drag behavior is unchanged: left-press on the strip moves the window,
  the spot survives hide/show, restart returns to the INI position.

## [0.19.0] - 2026-11-16

![pwgen](docs/screenshots/console-pwgen.png)
*Type `pw 20 s` and a cryptographically random password lands in the console
and on the clipboard - `pwgen.dll`, the eighth plugin, is here: `pw [len] [count] [flags]`
with `n` digits-only, `s` symbols, `p` pronounceable, `[Pwgen] Len/Symbols/Popup`
defaults, rejection-sampled `CryptGenRandom` (no modulo bias, never a silent weak fallback).*

### Third plugin wave + grab-and-drag

- 🔑 **pwgen plugin** (`Plugins\pwgen.dll`, gallery #9) - `pw 16`, `pw 20 s`,
  `pw 16 3` for three candidates (first copied): crypto-random passwords straight
  into the console with a `[copied]` tail; `[Pwgen] Len=16`, `[Pwgen] Symbols`,
  `[Pwgen] Popup=1` for the old-school MessageBox.
- 📊 **taskman 1.1 - `top`** - live CPU ranking from two `GetProcessTimes`
  samples 300 ms apart: `top`, `top 5`, `top chrome`; no psapi, no admin,
  console rows (`top: chrome.exe 12.4% (1234), …`).
- 🔁 **taskman 1.1 - `restart`** - `restart notepad` / `restart 1234`:
  image path via `QueryFullProcessImageNameW`, terminate, wait, relaunch through
  the shell - the app comes back on its own.
- 📌 **cliphist 1.1 - pin** - `clip pin 2` / `clip unpin 2`: a `*`-marked entry
  rides at the top of the list and survives trimming **and** `Persist` reloads.
- 🎯 **cliphist 1.1 - paste at caret** - `clip paste 1` hides the console,
  waits for the keystroke to land somewhere sane and types Ctrl+V where your
  caret is; `[Clipboard] PasteOnSelect=1` makes plain `clip <n>` do it too.
- ✋ **Drag the console by its status strip** - press on the 20 px strip and the
  window follows the mouse through the standard Windows move loop (multi-monitor
  fine); the spot is remembered for the session, and **every restart returns the
  console to its INI home position** - `[Show] DragMove` (on by default).
- 🧪 `test-v0190.ps1`: 38 gates - pwgen grammar incl. length/flag validation,
  `top` fuel detection against a real CPU burner, restart kill+relaunch pid
  churn, pin survival under `Max=4` trim pressure, paste-at-caret clipboard
  proof, and hit-test/position gates for the drag handle.

## [0.18.0] - 2026-11-16

![su chip](docs/screenshots/console-su-chip.png)
*Type `su taskmgr` and the console already knows: the status strip lights the
**admin** chip before Enter, and Enter really raises UAC — Task Manager opens
elevated. `su`, `/su` and `sudo` all work, and the prefix works in front of
everything TypeBox runs: aliases, `Scripts\` scripts, files, own-PATH programs
and shell lines.*

![su hint](docs/screenshots/console-su-hint.png)
*Bare `su` launches nothing — the console answers with the usage hint
(localized in 17 languages).*

![exec page](docs/screenshots/settings-exec-v018.png)
*The Execution page grew the third switch: **Use UAC elevation for su
commands** (`[Security] Elevate`) — the headless-automation kill-switch.*

### Added
- ⚡ **Run as administrator** (RI #81): `su <line>`, `/su <line>`, `sudo <line>`
  strip the prefix, classify the rest through the **normal chain** (internal →
  alias → plugin → script → file → PATH → shell) and perform the final
  `ShellExecuteEx`/`ShellExecute` with the **runas** verb — so aliases,
  `Scripts\` scripts, plain files, own-PATH programs and shell catch-all lines
  can all be elevated. URLs/e-mails/quicklinks stay at user level (runas on a
  mailto handler is meaningless). While you type, the traffic-light chip reads
  **admin**. Bare `su` shows a console usage hint. Cancelling UAC fails only
  that launch (`GetLastError=1223`); the host never blocks or dies.
- 🔐 `[Security] Elevate` (default 1, checkbox on the Execution page): `0` runs
  su-prefixed lines normally — the documented automation/CI switch, in the same
  spirit as the plugin `Popup=0` keys. Every elevation is logged
  (`elevate: <line>`).

### Under the hood
- `SuSplit()` + one-shot `g_elevateNext` in `Submit` (history keeps the typed
  line re-runnable; `Usage.dat` records the real command word, never `su`);
  verb swap at the six process-spawning sites of `RunLine`; `ClassifyAnchor`
  classifies the stripped line and overrides the chip label.
- i18n: 3 new keys (`so_admin`, `su_hint`, `se_elevate`) in 17 languages;
  `--check-i18n` now also dumps them, so CI verifies the su strings in every
  language pack.

### Verified
- `test-v0180` **20/20**: all three prefixes actually run the target (marker
  file) with `Elevate=0` and log the elevation decision; bare-`su` hint stays
  on screen; `Usage.dat` gains `hex`/`sutest` but never `su`; plugins receive
  the stripped line (`sudo hex 16` → `10`); `su del …` still fires the danger
  tripwire on the stripped command; the plain line without the prefix never
  logs an elevation. On the real UAC path all three prefixes were confirmed to
  raise `consent.exe` before launch.
- Full regression suite green: v0170 · v0160 · v0150 · v0140 · v0130 · v0120 ·
  v0110 · v0100 · v091 · v090.
- `--check-i18n` + `--test-settings` gates pass; downloaded release re-run
  before publishing.

## [0.17.0] - 2026-11-16

![frecency](docs/screenshots/dropdown-frecency.png)
*Type `cal` and the drop-down no longer asks which one you meant last time — it
**knows**: `calc` (run 5× today) sits above `calk` (1×). The ranking comes from
`Usage.dat` next to the exe (`word · count · last-used`), delete the file to
start over, `[Type] FrecencyRanking=0` to switch it off.*

![danger check](docs/screenshots/security-danger.png)
**Danger confirm** (v0.16 guard UI, new tripwire): `del`, `erase`, `rd`,
`format`, `diskpart`, `shutdown`, `reg delete`, `net user`, `vssadmin delete`,
`cipher /w`, `rm -r`, `dd if=`, `Remove-Item -Recurse -Force` … now stop and ask
before anything runs — token-based, so a path like `C:\del\report.pdf` stays
quiet. It fires on the **shell catch-all, script arguments and alias expansions**
an `alias → del …` chain is still a wiper. One key: `[Security] ConfirmDanger`.

![exec page](docs/screenshots/settings-exec-v017.png)
*Both tripwires plus the Scripts toggle live on the Execution page; the EasyType
page grew the FrecencyRanking switch.*

### Added
- 🏆 **Frecency ranking** (RI #75): every executed command line records its first
  word into `Usage.dat` (`word\tcount\tunix`); drop-down ties are won by
  frequently-used commands (count 3× per use, capped, +2 if used in the last
  24 h, total boost ≤17 so real match quality always dominates). Works in fuzzy
  and prefix modes; `[Type] FrecencyRanking` (default 1), checkbox on the
  EasyType page, startup logs `usage: N commands ranked`.
- 🗂️ **`TypeBox.local.ini`** (RI #76): an optional file next to `TypeBox.ini`
  whose keys win over the main config — keep the portable/team `TypeBox.ini` on
  a roaming folder and your personal position/theme/language locally. The
  settings dialog still writes the shared file; startup logs `local config: on`.
- 🛡️ **Danger-confirm** (RI #77): destructive-command tripwire with YESNO dialog
  reusing the v0.16 safe-Run UX (`[Security] ConfirmDanger`, default 1). Every
  decision is logged (`security: blocked/confirmed dangerous command`).
- 🔌 **winlist — window switcher** (gallery #6) ships in the zip, so it now
  carries **7 plugins**: `win notepad` raises (or flashes) the window,
  `win <n>` picks from the last filter, `win` lists. `[Winlist] AltTrick/Titles`,
  console-first, zero dialogs.

### Under the hood
- `UsageRec/LoadUsage/SaveUsage/RecordUsage/FrecencyBoost` after the history
  section; `DdUpdate` adds the boost in `add()` and `stable_sort` now also runs
  in prefix mode. `DdSyncTitle` exposes the top row for tests.
- `g_localIni` consulted first in `ReadIniStr/ReadIniInt`; plugins still read
  `TypeBox.ini` directly (documented).
- `LooksDangerous()` token scanner + shared `ConfirmDangerLine()` hooked at the
  alias expansion, script-args and shell stages.
- i18n: 2 new keys (`se_danger`, `ty_frecency`) in 17 languages.

### Verified
- `test-v0170` **26/26**: usage file format, tie-swap proves ranking
  (`calk` on top → run `calc` 3× → `calc` on top), danger dialog blocks (No) /
  runs (Yes) / stays quiet on `dir`, alias expansion covered, local-ini beats
  main ini (`Language=ru` override + `local config: on`), winlist activate/no-hit/
  completion rows, guard + scripts + cliphist + units regressions.
- Full regression suite green on the 0.17 host: v0160 26/26 · v0150 21/21 ·
  v0140 18/18 · v0130 11/11 · v0120 9/9 · v0110 12/12 · v0100 13/13 ·
  v091 11/11 · v090 15/15.
- `--check-i18n` + `--test-settings` gates pass; downloaded release re-run
  before publishing.

## [0.16.0] - 2026-11-16

![scripts](docs/screenshots/console-script-chip.png)
*Type `backup C:\Users\me\Docs` and the console already knows it is
`Scripts\backup.bat` — the status strip lights the yellow **script** chip before
Enter. Any `.bat/.cmd/.ps1/.py/.vbs` dropped into the portable `Scripts\` folder
becomes a command by its file name; arguments pass straight through.*

![safe run box](docs/screenshots/security-guard.png)
**The only safe Run box.** Encoded one-liners — `powershell -enc …`, base64 blobs,
`certutil`/`bitsadmin`/`mshta`, curl-pipe-shell — now stop and ask before the shell
executes them (the ClickFix paste-into-Run attack class). **No** = nothing runs,
and the decision is logged. Switch it off with `[Security] ConfirmSuspicious=0`.

![exec page](docs/screenshots/settings-exec-v016.png)
*Both new switches live on the Execution page: Scripts folder + suspicious-command
confirmation.*

### Added
- 📜 **Scripts folder auto-registration** (RI2 #159): every script in the portable
  `Scripts\` directory next to the exe is a command by its file name.
  `hello.bat` → type `hello world`; launcher picks the right host
  (`cmd /c` · `powershell -NoProfile -ExecutionPolicy Bypass -File` · `py` ·
  WScript association), arguments pass through. Traffic light shows a yellow
  **script** chip; startup logs `scripts: N registered`; `/reread` and Apply re-scan live.
- 🛡️ **Safe Run box — payload guard** (RI2 #168): before the shell catch-all (and
  before script arguments) runs a line that looks like an encoded payload or fileless
  one-liner, a confirmation dialog shows exactly what would run.
  ~30 signatures (`-enc`, `FromBase64String`, `DownloadString`, `certutil -`,
  `bitsadmin`, `mshta http`, `regsvr32 /i:`, `| sh`, `iex`, `mimikatz`, …) plus an
  ≥80-char base64-blob heuristic. One INI key: `[Security] ConfirmSuspicious` (default 1).
- 🔌 **Two more plugins from the gallery ship in the zip** —
  **cliphist** (`clip` list · `clip 3` re-copy · `clip clear`; RAM watcher on
  `CF_UNICODETEXT`, `[Clipboard] Max/PollMs/RowChars/Popup/Persist/Balloons`) and
  **taskman** (`task chrome` list · `kill notepad` with one confirmation popup,
  `[Taskman] Confirm=0` for automation). Both console-first: they answer inside the
  TypeBox console and never block the host. The zip now ships **6 plugins**.

### Fixed / hardened
- Host never dies to a suspicious line twice: guard covers both the shell stage and
  script arguments (`script started` only after an explicit Yes).

### Under the hood
- `ScriptCmd {name, path, ext}` model + `LoadScripts()`/`FindScript()`; dispatch stage 4c
  sits between file/URL resolution and the shell catch-all.
- `LooksSuspicious()` — lowercase signature scan + rolling base64-run detector.
- i18n: 3 new keys (`ex_scripts`, `se_suspicious`, `so_script`) in 17 languages.

### Verified
- `test-v0160` **26/26**: script registration + arg pass-through, guard dialog appears /
  No blocks / Yes runs, safe lines never prompt, guard-off honors INI; cliphist
  newest/second/list/clear/empty-answers + ET rows; taskman list/no-hit/ET + confirm
  dialog → cancel keeps host alive; units still consumes.
- ABI-probed both new DLLs against the host harness (`TInfo` 56 B / `TExec` 24 B,
  all 8 exports, real `TerminateProcess` of spawned test processes).
- Full regression suite green: v0150 21/21, v0140 18/18, v0130 11/11, v0120 9/9,
  v0110 12/12, v0100 13/13, v091 11/11, v090 15/15.
- `--check-i18n` + `--test-settings` gates pass; downloaded release re-run before publishing.

## [0.15.0] - 2026-11-16

![theme studio](docs/screenshots/settings-theme-studio.png)
*The Theme page is now a **theme studio**: color scheme combo (built-ins + your own), four
click-to-pick color patches (native color dialog), border thickness, transparency, console
size, font family/size/bold — and a live preview that paints your draft as you edit.*

![custom theme](docs/screenshots/console-theme-custom.png)
*The console wearing a custom theme: deep-purple background, lavender text, 3 px orange
frame, and the theme name in the status-strip chip.*

### Added
- 🎨 **Create your own themes** (the user asked: «создание своих тем, настройка цвета,
  шрифтов, прозрачности, ширины, толщины»): the Theme page grew a studio —
  - **colors** — Background / Text / Accent / Border patches open the native
    `ChooseColorW` dialog; each shows its hex; the preview card repaints live.
  - **border thickness** — 0..24 px frame drawn around the console (custom themes only;
    built-ins stay frameless). Border color defaults to the accent when unset.
  - **transparency, console width/height, font family/size/bold** — editable right on the
    Theme page; picking a theme pushes its look into the ordinary `[Show]`/`[Font]` keys.
  - **Save as… / Delete** — a theme is a portable `themes\<name>.theme.ini` next to the exe:
    `[Theme] Bg Fg Accent Border BorderWidth Alpha FontName FontSize FontBold Width Height`
    (colors as `RRGGBB`). Copy the `themes\` folder → your looks travel with TypeBox.
  - The combo lists built-ins + customs; built-ins cannot be deleted or shadowed
    (saving as `cozy-dark` becomes `cozy-dark-copy`); deleting a custom is instant
    (the file is re-creatable with one click).
- 🧵 `/reread` now reloads `themes\` too — edit a `.theme.ini` in any editor, hit `/reread`,
  the console re-skins without a restart.

### Under the hood
- `Theme` grew from 4 fields to 12 (name/bg/fg/accent + border/borderW/alpha/font/geometry,
  sentinels `-1`/`CLR_NONE`/`""` = unset); `ApplyThemeVisual` also computes the effective
  frame; the edit control is inset by the border width in `WM_SIZE`; frame is painted in
  `WM_PAINT`/`WM_PRINTCLIENT`/`WM_ERASEBKGND` (screenshots capture it).
- Explicit `[Color] ConsoleBG/ConsoleFG` still win over theme colors (unchanged rule).
- New localized strings (`th_bg`..`th_portnote`) in 17 languages with English fallback.

### Verified
- `test-v0150` **23/23**: Save-as writes the right hex colors, built-in shadowing refused,
  combo lists customs, picking a custom pushes Alpha/Width/Height/Font into `[Show]`/`[Font]`,
  `[Theme] Name` persists across restart, `/reread` survives, Delete removes the file,
  built-in delete is a no-op.
- Full regression suite green: v0140 20/20, v0130 12/12, v0120, v0110, v0100, v091,
  v090 15/15 (language combo re-indexed for the two new studio combos).
- `--check-i18n` + `--test-settings` gates pass on the built exe.

## [0.14.0] - 2026-11-15

![console context menu](docs/screenshots/context-menu.png)
*Right-click the console — just like the original TypeAndRun. Edit operations up top
(gray = not applicable), then Settings/Aliases/Plugins/Theme/Language, config reload, About,
Hide, Exit. Fully localized in all 20 languages (Russian menu below).*

![plugin result](docs/screenshots/console-plugin.png)
*`conv 10 km mi` — the first gallery plugin answers right inside the console: the result
stays on screen, selected, ready to Ctrl+C (the console no longer vanishes on plugin answers).*

![plugin suggestions](docs/screenshots/dropdown-plugins.png)
*Typed `conv` and the units plugin feeds the drop-down its own example rows — Tab accepts.*

### Added
- 🔌 **Three real plugins** from [docs/PLUGIN_GALLERY.md](PLUGIN_GALLERY.md) — the first wave
  of the Top-5, zero dependencies, they ship in the zip's `Plugins\` folder:
  - **units** — `conv 10 km mi`, `conv 98.6 f c`, `conv 100 gb mb` (length/mass/speed/data/time
    + temperature), and base converter `hex 255` → `FF`, `bin 0xFF`, `dec 0xFF`, `oct 777`.
  - **codec** — `b64enc/b64dec`, `urlenc/urldec`, `hexenc/hexdec`; invalid input answers with
    a clear error row instead of garbage.
  - **vol** — `vol +` / `vol -` / `vol mute` / `vol 3` via simulated media keys.
  All three propose example rows in the drop-down (plugin `GetCountET`), answer in the console
  AND put the raw value on the clipboard.
- 🖱️ **Console context menu** (the user asked; the original TypeAndRun had one): right-click
  the console → Undo/Cut/Copy/Paste/Select All (state-aware) · Settings/Aliases/Plugins/
  Theme/Language · Reload config · Open config folder · About · Help · Hide · Exit.
  Localized in 20 languages via a new `kCtxItems` table in `src/i18n.h`.
- 📌 **Plugin results now stay on screen**: Enter on a plugin line keeps the console open
  with the answer selected (it used to be cleared+hidden by `Submit`, so plugin output was
  only ever visible as a MessageBox/clipboard). Esc/hotkey still hide.
- 📝 Host logs each consumed line: `plugin: units handled: conv 10 km mi` — debuggable
  plugin routing at last.

### Config
- `[Units] Popup=0|1`, `CopyResult=0|1` · `[Codec] Popup`, `CopyResult` · `[Vol] Step`, `Beeps`
  (see [CONFIG.md](CONFIG.md)).

### Verified
- `test-v0140` **20/20**: 4 plugins discovered+enabled, conv/hex/b64enc/hexdec/vol verified via
  BOTH the edit box and the clipboard, plugin-handled log lines, units ET rows, and the new
  context menu (opens, Settings item opens the dialog, Paste item pastes, Hide item hides).
- Regressions stay green: v0130 12/12, v0120 11/11, v0110 13/13, v0100 14/14, v091 12/12,
  v090 16/16.

## [0.13.1] - 2026-11-15

![russian UI](docs/screenshots/settings-language-ru.png)
*Russian (and every non-ASCII language) now renders correctly in the **released** exe —
this screenshot is taken from the downloaded CI build, not a local one.*

### Fixed
- 🐛 **Non-ASCII strings were mojibake in CI builds** (`Ð°Ð²Ñ‚Ð¾Ñ€` instead of `Автор`).
  MSVC compiled `src/i18n.h` (all 20 language packs) in the system ANSI codepage because
  CMake never passed `/utf-8`. Local MinGW builds were fine, which is why every ASCII-only
  gate stayed green while the shipped exe garbled 19 of 20 languages.
- CMake now passes `/utf-8` to MSVC for the host and the example plugin.

### Verified
- New CI step **i18n render gate**: launches the MSVC build with `Language=ru`, opens the
  settings dialog and enumerates window text — the build fails unless `Применить` and
  `Внешний вид` actually render. This class of bug can no longer ship.
- `test-v0130` re-run 12/12 on this build.

## [0.13.0] - 2026-11-15

![hotkey page](docs/screenshots/settings-hotkey.png)
*A single letter is a hotkey now: press **A**, it lands in the box as `A` (VK 65) — no modifier
minimum, no forbidden keys, no rejected combinations.*

![font picker](docs/screenshots/settings-font.png)
*Font page: the name is now a dropdown of installed families and the preview card repaints
the moment you pick — no more typing font names by hand.*

![about](docs/screenshots/about.png)
*About finally says who made what: roots (TypeAndRun / Evgeniy Galantsev), inspirations,
and the maintainer — Dima Shevchuk.*

### Added
- 🗝️ **Unrestricted hotkeys** — any key works: single keys (`Q`), media keys (`VolUp`,
  `PlayPause`), `Esc` itself, F13–F24, numpad, OEM symbols. When `RegisterHotKey` refuses
  (single key, another app owns the combo, unsupported extended key) TypeBox falls back to a
  **low-level keyboard hook** with exact-modifier matching; the key is consumed while the
  console is hidden and passed through while it is open, so a single-letter hotkey never
  eats your typing. `MOD_NOREPEAT` kills auto-repeat on the RegisterHotKey path.
- 🔤 **Font picker** — the Font page lists every installed family (vertical CJK variants
  filtered); the custom INI value still round-trips if it is missing from the list.
- 👀 **Live previews** — theme combo and font combo repaint instantly
  (`CBN_SELCHANGE`), no Apply-click needed to try a scheme out.
- ℹ️ **About box** now carries author/maintainer (Dima Shevchuk), repository URL and license
  alongside the existing roots & inspiration text.
- 🏷️ Human-readable key names everywhere the hotkey is shown: `Esc`, `Enter`, `Tab`, `PrtSc`,
  `Mute`, `VolUp`, `NextTrack`, `Num7`, `F19`, `WebFav`, `;`, `+`, `Space`… (was `VK165`).

### Fixed
- `PgUp`/`PgDn` labels were swapped in the capture box.
- Esc no longer "cancels" capture — it is an assignable key like any other (dialog Cancel
  discards drafts; capture never applies anything on its own).

### Verified
- `test-v0130` (12 checks): RegisterHotKey mode log, Esc assignable in the capture box,
  plain-**Q** single key shows the box via the hook and stays typable while open, edge guard
  re-fires after key-up, hijacked Ctrl+Shift+F2 falls back to the hook and the chord still
  toggles, plain Q ignored in chord mode (exact mods), `--test-settings` OK.
- Regressions stay green: `test-v0120` 11/11, `test-v0110` 13/13, `test-v0100` 14/14,
  `test-v091` 12/12, `test-v090` 16/16 (combo indices shifted +1 by the font picker).

## [0.12.0] - 2026-11-15

![quick-select and fuzzy](docs/screenshots/dropdown.png)
*Rows now carry **1…9** on the left — press **Alt+1**…Alt+9** to run a row instantly; the typed
fuzzy hits still glow in the accent color.*

![cue banner](docs/screenshots/console-cue.png)
*An empty console teaches itself: the cue banner spells out the four keys, and the three lamps
stay visible even when unlit.*

### Added
- ⌨️ **Alt+1…9 quick-select** — numbered rows in the drop-down, Alt+digit runs that row
  (Flow/Wox/Listary muscle memory); Home/End jump to first/last row.
- 🔎 **Web-search quicklinks** — `[WebSearch] wb=https://…%s`: keyword + query opens the default
  browser (`so hello world` → logged URL, EXC_URL history, amber anchor preview). Built-in
  `g`/`yt`/`gh`, user rows override/add; `[WebSearch] Enable=0` disables.
- 📜 **Drop-down scrolling** — more candidates than `[DropDown] Lines`: **↑/↓** and the mouse
  wheel scroll the list now (rows past the cap used to be unreachable).
- 🖱️ **Hover-execute guard** — mouse hover highlights a row but **Enter** still runs the line you
  typed; only keyboard-selected rows (or a click) run.
- 💡 **Cue banner** in the empty console ("Type a command — Tab completes · Enter runs · Esc
  hides", localized) — hand-drawn so it survives screenshots and the .rc-less build.

### Improved
- 🎨 **Contrast guard** — status-strip counts, chips and the clock auto-raise their color mix
  until ≥ 4.5:1 against the theme background (light themes were illegible at 1.85:1).
- 📏 Console edit height follows the font (`tmHeight+6`) — 18 pt no longer clips; AutoHide timer
  resets while typing; unlit traffic-light lamps are actually visible (32% fill + ring);
  tray tooltip now shows the hotkey (`TypeBox 0.12.0 — Ctrl+Shift+F2`).
- 🧹 calc plugin `GetInfo` de-mojibaked (ASCII description in the Plugins page).

### Verified
- `test-v0120` (11 checks): quicklinks count/candidate/URL log + `[Exec] WWW=0` block, hover
  guard keeps the typed line, Alt+1 runs the top row, 12-row list scrolls to `|9|2`,
  `--test-settings` OK. `test-v0110` 13/13, `test-v0100` 14/14, `test-v091` 12/12, `test-v090`
  17/17 stay green.

## [0.11.0] - 2026-11-15

![fuzzy suggestions](docs/screenshots/dropdown.png)
*`[Type] Fuzzy`: typed **“cl”** — no row starts with it, yet `calc` and `calibrate sensors`
surface because **c**…**l** appear in order; the hit characters glow in the accent color and the
best score sits on top.*

- 🎯 **Fuzzy matching** — on by default in Tab-completion and the drop-down. Subsequence
  scoring: straight prefix `+10`, word-start hit `+8`, consecutive run `+5`, gap `−1`, shorter
  rows preferred, ties keep source order.
- 🎨 Matched characters are accented per row (non-contiguous hits included); the old contiguous
  prefix highlight stays in prefix mode.
- ⚙️ `[Type] Fuzzy=1` in the portable INI (**0** = strict TypeAndRun prefix mode), *Fuzzy
  matching* checkbox on **Settings → EasyType**, startup log `fuzzy: on`.
- ✔ `test-v0110` 13/13: `cl` lists `calc`+`calibrate sensors`, ↓+Tab accepts the top row,
  `Fuzzy=0` completes nothing for `cl` while `ca` still works; `test-v0100` 14/14, `test-v091`
  12/12, `test-v090` 17/17 stay green.

## [0.10.0] - 2026-11-15

### Added
- **Drop-down suggestions** — TypeAndRun's `frmTypeDropDown` reborn: a themed suggestion list
  snaps under the console (flips above at the screen edge) while you type. Rows are the ET
  candidates for the word at the caret — aliases, `~sysaliases`, known `/commands`, plugin
  commands and history — or, on an empty line, the history itself (`ShowHistoryOnEmpty`).
  - Keyboard: **↑/↓** select, **Tab** accepts the row into the line, **Enter** runs the selected
    row, the first **Esc** closes just the list (the second hides the console).
  - Mouse: hover highlights, click accepts and runs.
  - The typed prefix is painted in the theme accent on every row; the whole list is drawn in the
    `[Theme]` colors — the old per-popup `DropDownColor/DropDownText/BorderSize` trio is
    replaced by the scheme.
  - `[DropDown] Enable=1 · Lines=8 · ShowHistoryOnEmpty=1` in the portable INI; the **EasyType**
    settings page gained *Show suggestions drop-down*, *Visible rows*, *History when the line is
    empty*. Startup log: `dropdown: on (8 rows)`.
- Status strip/anchors unaffected: the traffic light keeps classifying while the list is open.

### Fixed
- **Esc is handled once, in the edit** — the message loop no longer hijacks it first, so with a
  list open Esc closes the list instead of hiding the whole console.

### Verified
- `test-v0100` (14 checks): startup `dropdown:` log, list for `ca` shows the alias/plugin match
  (deduped), ↓ selects, Tab accepts (`maintext=calc`), Enter runs and fills `History.dat`,
  reopen shows history, Esc closes list then hides console, `Enable=0` disables everything,
  EasyType page carries the new controls, `--test-settings` OK. `test-v090` (17) and
  `test-v091` (12) stay green.

## [0.9.1] - 2026-11-15

### Added
- **Cozy themes** — seven warm presets paint the console, the status strip and the
  tray badge as one: `cozy-dark · paper-light · midnight-blue · nord-frost ·
  solarized-dark · solarized-light · forest-night`. Pick it on the new **Theme**
  settings page (live preview card) or via `[Theme] Name=`; explicit
  `[Color] ConsoleBG/ConsoleFG` always win. Apply re-skins everything live
  (log: `theme: nord-frost`).
- **Cozy tray badge** — drawn with GDI (no resources): charcoal circle, rim in the
  theme accent, `>_` glyph; state dot: **idle** dim rim, **console shown** accent
  dot, **error since start** red dot (cleared on Apply). System-icon fallback if GDI
  ever fails.
- **Status strip** (bottom 20 px of the drop-down, self-drawn, follows the theme):
  mini `>_`, alias count, plugin dots `●2/3`, EasyType and theme chips, sound ♪,
  language code and a clock. Console default height 40 → 56.
- **Visual anchors — a traffic light next to what Enter will do** (re-classified on
  every keystroke): 🟢 green = your own (`alias`, `~sysalias`, known `/command`);
  🟡 amber = found outside (`PATH` program, file/folder, URL, mail, plugin command);
  🔴 red = catch-all/unknown (shell fallback, unknown `/cmd`, or the class is
  switched off in `[Exec]`). Each lamp lights with a localized label
  (Aliases / from PATH / shell commands / disabled by [Exec] …).

### Fixed
- Settings dialog buttons (OK/Apply/Cancel/Add/Update/Delete/Choose.../Clear
  history/Rescan/Unload all/About/Options/Add var…) now dispatch by **control id**,
  not by button text — before, they were dead in every non-English UI.

### Verified
- `test-v091` (12 checks): startup `theme:` log, Theme-page combo + Apply round-trip
  (`Name = forest-night`), Apply click in the **Russian** UI (id dispatch), explicit
  `[Color]` override survives, tray fallback path, `--test-settings` on the 14-page
  dialog. `test-v090` regression still 17/17. Traffic lights visually verified for
  alias (green), URL/PATH/plugin (amber), shell/unknown (red).

## [0.9.0] - 2026-11-15

### Added
- **Full UI localization — 20 languages, everywhere**: tray menu and balloon, help/about,
  the settings dialog (all 13 pages, buttons, labels) speak your language.
  - Compiled-in packs: **8 complete European** (en · ru · uk · de · fr · es · pt · it) and
    **12 core** (zh · ja · ko · ar · tr · pl · vi · hi · id · sw · af · am — anything missing
    falls back to English transparently).
  - `[UI] Language = auto | code` in the portable INI; `auto` detects the Windows UI language
    (`GetUserDefaultUILanguage`, user-locale fallback). New **Language** page in the settings
    dialog: pick from the list, Apply switches the UI immediately.
  - **Arabic is right-to-left**: the drop-down mirrors (`SetProcessDefaultLayout` +
    `WS_EX_LAYOUTRTL`), the console font auto-falls back to a script-capable face
    (Microsoft YaHei UI / Yu Gothic UI / Malgun Gothic / Segoe UI / Nirmala UI) when the
    default Courier New would not render CJK/Devanagari/Ge'ez.
  - **Portable community packs**: `lang\<code>.ini` (key=value, UTF-8/UTF-16, `;` comments)
    overrides any string on top of the compiled pack — no rebuild needed.
    Key names: [src/i18n.h](src/i18n.h) `kKeyNames`.

### Fixed
- Apply re-runs language + RTL layout live without a restart.

### Verified
- `test-v090` (17 checks): `Language=ru` → Russian page names via the settings listbox dump;
  `de` → Konsole/Sprache, no RTL; `ar` → `WS_EX_LAYOUTRTL` set, Arabic page names;
  Language-page combo + Apply round-trip (`Language=ru` in INI, log `language: ru`);
  `lang\ru.ini` override wins over the pack; `--test-settings` survives Arabic RTL.

## [0.8.0] - 2026-11-15

### Added
- **Own PATH & variables** — TypeBox's version of the Windows *Environment Variables*
  dialog (System Properties): `[Path]` folders and `[Variables]` in the portable INI.
  - `DirN = C:\tools` (or `Extra = a;b;c`, `%VARS%` / `%TYPEBOXDIR%` allowed):
    typed commands are looked up in your folders first — `mytool` launches
    `mytool.exe` from a `[Path]` folder directly, with the process handle kept for
    Shift+Enter; folders are also prepended to PATH so aliases, shell lines and every
    child program find your tools.
  - `[Variables] NAME = value` define `%NAME%` substitutions usable in aliases,
    sysaliases and typed text (they take precedence over real env vars).
  - Settings dialog gained an **Environment** page: multiline folder box + variable
    editor (list, name/value, Add/Update/Delete). `[Path]`/`[Variables]` sections are
    rewritten on OK/Apply; Cancel discards.
  - `/path` internal command shows the current folders and variables; startup log
    reports `own PATH: N folders, variables: M`.
- **Screenshots** — `docs/screenshots/` (console + every settings page) shown in the
  README and attached to releases.

### Fixed
- A missing program in an alias/sysalias popped the modal system "file not found"
  dialog, blocking the main thread — ShellExecuteEx now runs with
  `SEE_MASK_FLAG_NO_UI`; failures are only logged (`alias failed: ... GetLastError=`).

### Verified
- `test-v080`: bare-name launch from `[Path]` (`path started: tbtool`), alias resolved
  through the injected PATH (`alias started: bare`), `%TBTOOLDIR%` folder expansion,
  GUI folder/variable edits round-trip to INI, Cancel discards them, restart picks up
  the new folder (`own PATH: 1 folders, variables: 2`).

## [0.7.0] - 2026-11-15

### Added
- **Sounds page** in the settings dialog (TypeAndRun `fraSounds` parity): enable toggle
  plus all nine per-execution-type WAV fields (`ExecuteInternalSound`,
  `ExecuteAliasSound`, `ExecuteSysAliasSound`, `ExecuteURLSound`, `ExecuteEmailSound`,
  `ExecuteFileSound`, `ExecuteFolderSound`, `ExecutePluginSound`, `ExecuteShellSound`);
  paths are absolute or relative to the portable folder and are written back to `[Sounds]`.
- **Plugins page** (TypeAndRun `fraPlugins` parity, TypeBox-style per-plugin state):
  list of discovered plugins with info panel (name/version/description/author/copyright/
  homepage read live from the plugin's `GetInfo`), **Load on start** and **Save to history**
  checkboxes, and **Rescan / Unload all / About / Options** buttons (the last two call the
  plugin's own exports when present).
- **`[PluginState]` INI section** — my extension over TypeAndRun's Plugins.ini:
  `<dllname>_Load=0|1` skips Load()/command routing for a plugin,
  `<dllname>_SaveHistory=0|1` keeps its commands out of the history.
  Live-apply: disabling a plugin in the dialog unloads it immediately; the startup log
  now reports `N plugins, M enabled`.

### Fixed
- Page-local controls (alias editor buttons, Clear history, Choose font, new plugin
  buttons) never reached the dialog proc — page windows now forward `WM_COMMAND`
  to the settings window, so in-page buttons and list selections work.
- `PluginKey` embedded-NUL truncation made `[PluginState]` keys collapse to the dll
  name without the `_Load`/`_SaveHistory` suffix.

### Verified
- Harness (`btns`/`clickbtn`/`getcheck`) against a live dialog: plugin checkbox defaults,
  Load-off + OK → `calc_Load=0`/`calc_SaveHistory=1` in the INI, restart →
  `1 plugins, 0 enabled`, sounds toggle → `EnableSounds=0`, sound path keys written,
  Rescan → `plugins rescanned, 1 found`, Cancel discards a re-toggled checkbox.

## [0.6.0] - 2026-11-15

### Added
- **Settings dialog** (`/settings`, tray "Settings...") — the TypeAndRun GUI parity
  milestone: settings are now edited in a window, not only in the INI.
  Nine pages: **Appearance** (start/hide/tray/balloons/AutoHide/Priority) ·
  **Console** (size/position/centering/alpha/BG/FG colors) ·
  **Font** (name/size/bold + native *Choose font...* dialog + ApplyEnglish, live preview) ·
  **Hotkey** (click the box, press the combo — THotKey-style capture widget,
  VK display) · **Execution** toggles · **EasyType** (mode + completion sources) ·
  **History** (max, per-type save toggles, Clear history) ·
  **Log** (enabled/file/max KB/rewrite method/keep) ·
  **Aliases** (list + name/action/work-dir/window-state editor with Add/Update/Delete).
- **TypeAndRun save semantics**: the dialog edits a scratch copy —
  **Cancel discards**, OK/Apply write `TypeBox.ini` key-by-key
  (comments and unknown keys survive; `[Aliases]` is rewritten canonically) — then
  **`ApplySettings` applies live**: hotkey re-registration, font, geometry, alpha,
  process priority, tray, AutoHide timer, background brush. `[Coordinates]`
  remembers the dialog position (parity with TypeAndRun).
- `/config` opens the dialog on the Aliases page (TypeAndRun parity);
  `/openconfig` keeps the old "open TypeBox.ini" behavior; tray menu gained
  **Settings...**.
- CI **smoke gate** now also runs `TypeBox.exe --test-settings` — a build whose
  settings dialog cannot be created/pumped/closed never reaches a release.

### Verified
- Round-trip harness (posts real WM_KEYDOWN/WM_SETTEXT/BM_CLICK at the dialog):
  INI→GUI load (width, font, hotkey text, history max, log size),
  GUI→INI save (`Max=1234` after typing + OK), hotkey capture (F9 →
  `[HotKey] Key=120`), external INI edit + `/reread` reloads the dialog,
  **Cancel discards** (typed 999, file kept 77), `[SysAliases]`/comments survive
  the rewrite, `settings applied` in the portable log.

## [0.5.0] - 2026-11-15

### Added
- **System aliases (`[SysAliases]`)** — TypeAndRun-style `~name = action` commands
  with safe built-in defaults `~lock · ~logoff · ~sleep · ~screensave · ~reboot`;
  user section replaces the table; `%s`/`%1..%n` supported; Tab-completed
  (`[Type] UseSysAliasET`); logged on failure (`sysalias failed: ...`).
- **Ignores.ini (BadApp parity)** — portable file of process-name / window-class
  patterns (wildcards `*` `?`); while the foreground window matches, the hotkey
  keeps the console hidden.
- **Shift+Enter kills the last alias process** — `ShellExecuteExW`
  (`SEE_MASK_NOCLOSEPROCESS`) keeps the handle, `TerminateProcess` on demand;
  works for aliases and sys aliases; result visible in the log.
- **`[Show] Priority`** — process class of TypeBox itself:
  `idle · normal · high · realtime` (`SetPriorityClass`).
- **`[Font] ApplyEnglish`** — force US-English keyboard layout when the console
  opens (TypeAndRun parity, no more typing commands in the wrong layout).
- **`/sys` command** — RAM/CPU/uptime/battery snapshot to the portable log and a
  tray balloon (non-blocking, PowerToys-Run-style info line).
- `/checkconfig` now also reports sys aliases and Ignores counts.

### Verified
- End-to-end harness (C helper posts WM_HOTKEY / WM_KEYDOWN): hotkey toggle,
  Ignores suppression over the foreground app, sys alias launch, alias launch
  with handle tracking, Shift+Enter kill — all confirmed through the portable log
  (`alias started: cmd (handle ok)` → `Shift+Enter: killed alias process cmd`).

## [0.4.0] - 2026-11-15

### Added
- **Plugin host with TypeAndRun-compatible ABI** (`docs/PLUGIN_API.md`):
  `Load(HWND) / Unload / GetInfo / GetCount / GetString / GetCountET / GetStringET /
  RunString → TExec`, optional `GetPluginMenu / About / Options / FastConfig / HookKey`.
  ANSI (CP_ACP) strings for 1:1 compatibility with 2001–2004 plugins.
  Plugins are discovered from the portable `Plugins\` folder and `[Plugins]` ini entries;
  `/load` rescans at runtime, `/unload` deactivates them.
- **Execution chain consults plugins** (after aliases, before URL): the first plugin
  returning `TExec.run != 0` consumes the input; `con_text` is placed into the console
  with selection — exactly like TypeAndRun.
- **Plugin completion sources** for `Tab` (static `GetString` list + dynamic `GetCountET`).
- `[Exec] Plugins` toggle (default on).
- **`examples/plugin_calc/calc.c`** — calculator plugin (`calc 2+3*4`) in the original ABI,
  buildable with both MSVC and MinGW; doubles as a template for porting legacy
  `tar_math`-style plugins.
- **Portable error log with configurable size & rewrite method** — `[Log] Enabled /
  File / MaxSizeKB / Rewrite=rotate|truncate|timestamp|keep / Keep`; failed hotkeys,
  plugin load errors, failing aliases and import/export errors land there;
  open with `/log`.
- **`TypeBox.exe --version`** console flag + CI **smoke gate**: a build that cannot
  start, reports a wrong version, or fails to load the example plugin never reaches a release.
- **MSVC release is fully static** (`/MT`) — release zip needs no VC++ redistributable;
  MinGW build documented with `-static` (no libgcc/libstdc++ DLL dependencies).

### Fixed
- **Example `calc.dll` now exports the ABI under MSVC too** (`__declspec(dllexport)` via
  `CALC_BUILDING_DLL`) — the first published zip carried a host-invisible calc.dll
  (MSVC exports no symbols without dllexport; MinGW exported them implicitly).
  The host also tolerates legacy 32-bit `_Name` cdecl exports.

### Verified
- End-to-end ABI smoke test: host discovers a DLL in `Plugins\`, calls `Load`, routes a
  line through `RunString`, applies `TExec` — against MinGW g++ 13.2 (`-Wall -Wextra`, clean).
- Every published asset is downloaded and executed on a real machine
  (`--version` exit code, GUI liveness, startup log content).

## [0.3.0] - 2026-11-15

### Added
- **EasyType completion** (`[Type]`) — `Tab` completes the word at the caret from
  internal commands, aliases and history; repeated `Tab` cycles matches.
  Sources toggleable: `UseInternalET` / `UseAliasET` / `UseHistoryET`.
- **`/export <path>` and `/import <path>`** — one-command settings portability
  (import backs the current config up as `TypeBox.ini.bak` and live-reloads it).
- **`/undo`** command in addition to `Ctrl+Z`.
- **AutoHide** — `[Show] AutoHide=1`, `AutoHideValue=<seconds>` hides an idle console.
- **Console colors** — `[Color] ConsoleBG / ConsoleFG` (COLORREF integers).
- **Per-type history toggles** — `[History] Internal/Alias/WWW/EMail/Path/Plugins/Unknown`
  (TypeAndRun parity).

### Fixed
- Single `[History]` section in the sample config.

### Verified
- CI smoke gate additionally requires the example plugin to load through the ABI
  (`startup log: N plugins`, no "plugin load failed"/"ignored non-plugin dll").
- History candidate list rebuilds correctly when typing between `Tab` presses.

## [0.2.0] - 2026-11-15

First functional build. CI compiles with MSVC on every push; tagged releases ship a
portable zip with `TypeBox.exe` + `TypeBox.ini`.

### Added
- **CI/CD** — `.github/workflows/build.yml`: MSVC (Ninja) build on `windows-latest`,
  `VERSION`-vs-tag consistency check, artifact zip `TypeBox-<ver>-windows-x64.zip`,
  GitHub release on tag with binaries and roots/inspiration notes.
- `VERSION` file — single source of truth for the version; injected into the binary
  via CMake (`/about`, tray tooltip show it).
- **All 14 TypeAndRun internal commands** —
  `/about /checkconfig /config /exit /help /hide /homedir /inidir /inifiles /load
  /reread /settings /show /unload` (`/load`–`/unload` become functional with Phase 2 plugins).
- **Tray icon** with context menu (Show/Hide · Config · Exit) and startup balloon tip
  (`[Show] TrayIcon`, `BalloonTips`).
- **Transparency** — `[Show] Transparent=0..255` (layered window).
- **Font from INI** — `[Font] Name / Size / Bold`.
- **`[Exec]` toggles** — Internal / Aliases / WWW / EMail / Files / Shell now all honored.
- **Sounds** — `[Sounds] EnableSounds` + 9 per-execution-type sounds (internal, alias,
  sysalias, url, email, file, folder, plugin, shell), paths relative to the portable
  `Sounds\` folder (TypeAndRun parity).
- **Undo** — `[Undo] UseUndo`, `Ctrl+Z` restores the last executed command.
- **Persistent history** — saved to portable `History.dat` next to the exe (UTF-8),
  `[History] Max`, loaded at startup; `↑/↓` navigation; Ctrl+Backspace deletes a word.
- **Legacy pipe-form aliases** — `alias = action|param|dir|state|priori|comment`
  (working directory and window state applied), read from `[Aliases]` of `TypeBox.ini`
  or a legacy `Config.ini` next to the exe.
- **Single instance + IPC** — a second launch forwards its command line to the running
  instance via `WM_COPYDATA` and exits (TypeAndRun parity).
- **DPI-aware** manifest call (`SetProcessDPIAware`).
- `/reread` reloads hotkey, aliases and settings without restart.

### Fixed / improved
- Alias execution uses `ShellExecuteExW`-style dir/state parameters.
- History caret lands at end of line; history survives restarts.

### Verified
- Compiles clean (MinGW g++ 13.2 `-Wall -Wextra`, zero warnings) and runs:
  hotkey registration, tray icon, popup, execution chain. MSVC verification in CI.

## [0.1.0] - 2026-11-15

Project start. Docs, plan, config schema and an early Phase-1 scaffold.

### Added
- README with concept, positioning table vs. TypeAndRun / PowerToys Run / Flow Launcher,
  and the **roots & inspiration** section (TypeAndRun as the root ancestor;
  PowerToys Run, Flow Launcher, Wox, Raycast, Alfred, ConEmu, Guake/Yakuake/Drop as inspirations).
- `docs/PLAN.md` — roadmap (MVP → plugins → info modules → bash/terminal mode).
- `docs/CONFIG.md` — `TypeBox.ini` schema, portable layout, import/export semantics,
  migration map from legacy `TypeAndRun.ini`.
- `docs/PLUGIN_API.md` — plugin ABI carried over from TypeAndRun
  (`Load/Unload/GetInfo/GetCount/GetString/RunString` → `TExec`).
- `docs/FEATURES.md` — **full parity checklist** with TypeAndRun
  (every settings group, system aliases, EasyType, 14 internal commands, plugin ABI,
  single-instance IPC) **and the "beyond TypeAndRun" list** (portable INI, import/export,
  Unicode, fuzzy search, info modules, ConPTY terminal mode, profiles).
- `src/main.cpp` — Win32 C++ scaffold: global hotkey, console popup, command executor
  (aliases with `%s`/`%1..%n`, env vars, URLs, mailto, files/folders, shell mode).
- `CMakeLists.txt` and MSVC build command.
- `TypeBox.ini` — portable sample configuration (next to the exe).
- `LICENSE` — GPL-3.0 (same as TypeAndRun).
- `CHANGELOG.md`, `.gitignore`.

### Known limitations (tracked in docs/PLAN.md)
- Plugin loader, info display, terminal mode: not yet implemented.
- Import/export is "copy the INI" for now; a UI action is planned.