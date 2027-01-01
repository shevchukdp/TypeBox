# TypeBox — робочий гайд: розробка та випуск релізу

Операційний companion до [PROJECT_RULES.md](PROJECT_RULES.md) (вічні закони,
що enforced гейтами), [RELEASE.md](RELEASE.md) (цикл релізу),
[PLAYBOOK-AI-DEV.md](PLAYBOOK-AI-DEV.md) (контракт agent-співпраці),
[TASKS.md](TASKS.md) / [ROADMAP-V1.md](ROADMAP-V1.md) (план).

Цей файл — **процесна інструкція**: що планувати, що перевіряти, що робити і
**що уточнювати у користувача** на кожному етапі. Закони (headless, word law,
ABI, гейти на завантажених байтах) тут НЕ дублюються — див. PROJECT_RULES.md.
Тут — порядок дій і точки, де ми вже наступали.

---

## Етап 1. Планування хвилі (до першого commit)

- [ ] Взято element з parking lot [ROADMAP-V1.md](ROADMAP-V1.md); розмір — S
      (мала хвиля = швидкий zero-cycle цикл).
- [ ] **Prior-art перевірка (НОВЕ правило).** Для будь-якої UX-функції спершу
      подивись, як це зроблено у TypeAndRun / інших аналогах, перш ніж вигадувати
      own design. Звіт-дослідження → у RESEARCH_PLAN. *Урок: «створити алиас із
      рядка», Tab-навігація, контекстне меню — усе вже є у TypeAndRun; ми
      перечитуємо велосипед.*
- [ ] Визначено **критерії успіху**: які suite/gate-асерти доведуть, що функція
      жива (і що headless-закон не порушено).
- [ ] Перевірено закони, яких торкається зміна: word law (нові command-слова?),
      headless (нічого не launch/send під `TYPEBOX_HEADLESS=1`?), ABI v1.
- [ ] **СТОП-точка уточнення:** якщо зміна торкається **даних користувача**
      (TypeBox.ini, config, history, Usage.dat) або **вмісту дистрибутива** —
      узгодити з користувачем ДО commit (див. Етап 4).

## Етап 2. Розробка (під час коду)

- [ ] **Хірургічні зміни** (CLAUDE.md golden rule): чиниш тільки те, що в
      scope. Code smell поряд — log у TODO / згадати у відповіді, НЕ рефакториш.
- [ ] **Local-перевірки до commit:**
      - C++: `x86_64-w64-mingw32-g++ -std=c++17 -fsyntax-only -I include
        -DUNICODE -D_UNICODE src/main.cpp` → `SYNTAX OK`.
      - PS-скрипти (suite/gate/shot): ASCII grep + python3 balance (braces/parens)
        + LF-only. На Linux pwsh немає — PS верифікується ТІЛЬКИ в CI.
- [ ] **i18n / non-ASCII файли — безпека правок (НОВЕ правило).** Якщо чіпаєш
      таблиці перекладів (`kCtxItems`, `kThItems`, `kExItems`, pack-таблиці):
      1. спочатку зроби **аудит колонкок**: `колонкок == declares[LANG_COUNT][N]`
         для **кожного** рядка (не тільки перекладених — і `C`-fill рядків теж);
      2. non-ASCII oldString matcher — точний; leading-whitespace continuation-
         рядків у цього файлу = **11 пробілів** (не 12) — edit-tool його НЕ
         нормалізує; для не-ASCII/rядків-продовжень краще match-яти унікальний
         inner-span без leading-space;
      3. після правок — **зagain-перевір колонки + compile + spot-check міток**
         (чи новий пункт сів на правильний індекс, а не зсушив сусідні).
      *Урок: розширення `[16]`→`[17]` без оновлення решти 11 мов дало зсув
      міток (пункт «створити алиас» показував «Plugins…»).*
- [ ] **UI-зміни — обов'язкова верифікація (НОВЕ правило).** Будь-яка зміна, що
      торкається вікон/кнопок/навігації/DPI, перевіряється ЯКНО і МИШКОЮ, не
      тільки компіляцією:
      - візуально: shot/screenshot або запит користувачу подивитись;
      - клавіатура: Tab-order / фокус / IsDialogMessage (кнопки OK/Apply/Cancel
        мають ловити фокус);
      - DPI/scaling: чи вікно не «зсунуте», чи controls не off-screen.
      *Урок: баги «кнопки неактивні / вікно смещено / Tab не працює» знайшов
      КОРИСТУВАЧ вручну — их не ловив жоден gate.*
- [ ] Нова хвиля = **suite + gate + shot**, писані parallel subagents (fresh
      session на пакет; carry-over laws байт-ідентичні до green-гейту).

## Етап 3. Перед релізом (верифікація)

- [ ] **CI green ×2** (push-run + tag-run) — закон релізу.
- [ ] **Гейт на завантажених байтах релізу** (release-gate, не source-tree).
- [ ] **Аудит вмісту zip (НОВЕ правило).** Перелічи entries і розсортуй:
      - *user-файли*: TypeBox.exe, Plugins\*.dll + \*.tbplugin.json, TypeBox.ini
        (або його 정책 — див. Етап 4), README/LICENSE, USER-docs (CONFIG,
        FEATURES, ACCESSIBILITY, LANGUAGE);
      - *dev-файли (НЕ мають їхати юзеру)*: RESEARCH_PLAN.md, UX-REVIEW.md,
        HANDOFF-\*.md, TASKS.md, ROADMAP-\*.md, PLAN.md, IDEAS-\*.md,
        PLAYBOOK-\*.md, PROJECT\_RULES.md, RELEASE.md, VERSIONING.md,
        CROSS-MACHINE-\*.md, GITHUB-POLISH-\*.md, RESEARCH-PLUGINS-\*.md,
        docs/screenshots/.
      Якщо dev-доки осідають в zip — це bug упаковки (пакувальний крок тягне
      весь docs/). *Урок: юзер прямо сказав — RESEARCH_PLAN/UX-REVIEW це чисто
      документи розробки.*
- [ ] Release body RU (Highlights першими, техдеталі у `<details>`), tag ==
      VERSION, архів у `/home/shdp/content/TypeBox-releases/vX.Y.Z/` +
      чесний GATES-VERIFIED.txt — за [RELEASE.md](RELEASE.md).

## Етап 4. Що УТОЧНЮВАТИ у користувача (stop-точки)

Зупинись і спитай, перш ніж ship-нути, якщо:

1. **Дані користувача.** Рішення, що впливає на TypeBox.ini / config / history /
   Usage.dat. Приклад-політика ini: *не layoutи TypeBox.ini у дистрибутив, а
   генеруй при першому запуску, якщо файлу нема* — це знімає ризик
   перезапису існуючих налаштувань при оновленні. Але це product-рішення →
   узгодити.
2. **Вміст дистрибутива.** Які файли/доки їдуть у zip юзеру (див. Етап 3).
   Зміна складу = змінюється те, що юзер бачить після install.
3. **Неочевидний UX.** Структура меню, навігація, поведінка за замовчуванням —
   якщо є кілька розумних варіантів і ти обрав один молча.
4. **Форми/підпис/installer.** Signing (SignPath/Azure), winget/scoop manifests,
   install.ps1 — вартісні/зворотні рішення.
5. **Регресійний ризик.** Якщо фікс торкається зони, що вже працює (закон
   «не псуй робочее») — проговорити impact + rollback ДО впровадження.

## Етап 5. Після релізу

- [ ] Архів + GATES-VERIFIED.txt з реальними CI-номерами.
- [ ] Закрити TASKS (phase checkboxes) + RESEARCH_PLAN row.
- [ ] Оновити MORNING-BRIEF (шipped-рядок, next-wave план).
- [ ] Зафіксувати урок, якщо щось знову наступили → додати правило сюди або у
      PROJECT_RULES.md (якщо це вічний закон).

---

## Чому ці правила (таблиця інцидентів поточної сесії)

| Інцидент | Наслідок | Правило |
|---|---|---|
| Кнопки OK/Apply/Cancel неклікабельні, «вікно смещено», Tab не працює | знайшов юзер вручну, не гейт | Етап 2: UI-верифікація яком+мишкою |
| `[16]`→`[17]` i18n без оновлення 11 мов | зсув міток меню в 10 мовах | Етап 2: аудит колонок + compile + spot-check |
| TypeBox.ini у zip | ризик перезапису налаштувань при оновленні | Етап 4.1: ini-політика → уточнити |
| dev-доки (RESEARCH_PLAN, UX-REVIEW…) у zip | сміття юзеру | Етап 3: аудит вмісту zip |
| Функції є у TypeAndRun, ми перечитуємо | дубль роботи | Етап 1: prior-art перевірка |

---

*Створено 2027-01-01 після сесії v0.53.0+; доповнювати на кожному інциденті.*
