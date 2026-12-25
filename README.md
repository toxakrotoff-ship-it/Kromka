# Кромка · Kromka

**A native macOS sidebar that appears at the left edge of your screen.** Launch apps, plan tasks in English or Russian and check Git, HTTPS and SSH without switching windows. [English setup](#english)

[![Kromka for macOS · Home and Tools with sample data](docs/preview.jpg)](https://toxakrotoff-ship-it.github.io/Kromka/)

[**Скачать для Mac**](https://github.com/toxakrotoff-ship-it/Kromka/releases/latest/download/Kromka-macOS-universal.zip) · [Смотреть экраны](https://toxakrotoff-ship-it.github.io/Kromka/?lang=ru) · [Первый запуск](#установка) · [Руководство](docs/guide.ru.md) · [Все релизы и SHA-256](https://github.com/toxakrotoff-ship-it/Kromka/releases)

Подведи курсор к середине левого края экрана. Появится панель с ярлыками, встречами, задачами и показателями Mac. Уведи курсор — панель скроется. Её также можно открыть из строки меню.

- **Главная** — приложения и папки, календарь, плеер, нагрузка, задачи с повторами и напоминаниями. Попробуй ввести «Собрать проект завтра в 15:00 за 30 минут #Demo».
- **Инструменты** — история буфера обмена, изменения в Git, доступность сайтов, SSH и заряд Bluetooth-устройств.
- **Оформление** — нажми на часы, чтобы поменять тему, размер, порядок и видимость виджетов.

**Язык.** Кромка выбирает первый поддерживаемый язык из списка macOS. Если там нет русского и английского, включается английский. Выбор можно изменить в меню Кромки → «Язык» или через часы → «Панель» → «Язык». Он сохраняется и применяется сразу. Быстрый ввод задач понимает оба языка независимо от настройки.

## Установка

Нужен Mac с **macOS 14 Sonoma или новее**. Один ZIP для Apple Silicon и Intel. Для готовой сборки Xcode и аккаунт разработчика не нужны.

### Через Homebrew

```sh
brew install --cask toxakrotoff-ship-it/tap/kromka
```

Команда подключит [tap проекта](https://github.com/toxakrotoff-ship-it/homebrew-tap) и установит проверенный по SHA-256 архив. Если Кромка уже стоит из ZIP, закрой её и перенеси старую копию из «Программ» в резервную папку. Для автообновлений переходить на Homebrew необязательно.

### Из ZIP

1. Скачай `Kromka-macOS-universal.zip` из [последнего релиза](https://github.com/toxakrotoff-ship-it/Kromka/releases/latest). В разделе Assets также есть `SHA256SUMS` для проверки архива.
2. Распакуй ZIP, перетащи **Кромка.app** в **Программы** и открой двойным щелчком.

### Первый запуск для обоих способов

1. Если macOS не может проверить разработчика, закрой предупреждение. Если доверяешь источнику и проверил архив, открой **Системные настройки → Конфиденциальность и безопасность** и подтверди открытие именно Кромки кнопкой **«Всё равно открыть»** (Open Anyway). [Инструкция Apple](https://support.apple.com/ru-ru/102445).
2. Ищи значок боковой панели в строке меню. Значка в Dock нет. Для автозапуска добавь Кромку в объекты входа macOS.

Релиз подписан локально (ad hoc). У него нет Developer ID и нотариального заверения Apple. Подпись не удостоверяет автора. На управляемом Mac запуск может быть запрещён. При сообщении о повреждении, вредоносном ПО или несовпадении контрольной суммы остановись. Отключать Gatekeeper не нужно.

Для проверки скачай оба файла из **одного релиза** в «Загрузки» и выполни в Терминале до распаковки (ожидается `OK`).

```sh
cd ~/Downloads
shasum -a 256 -c SHA256SUMS
```

## Обновления

**С версии 2.1.0** готовые сборки из ZIP и Homebrew проверяют последний стабильный релиз GitHub раз в сутки, пока приложение запущено. При наличии обновления [Sparkle](https://sparkle-project.org/) скачает его в фоне и установит при обычном выходе из Кромки. Если понадобятся дополнительные права, появится запрос. Проверяются подписи ленты и архива. При ошибке проверки обновление не устанавливается.

В меню Кромки рядом с номером версии есть три действия.

- **Проверить обновления…** — найти и установить новую версию вручную.
- **Проверять автоматически** — включить или отключить фоновые проверки.
- **Устанавливать при выходе** — отключи, если хочешь подтверждать установку каждого обновления.

Для перехода с 2.0.3 и более ранних версий один раз замени приложение вручную или обнови его через Homebrew. При смене подписи macOS может снова запросить разрешения или доступ к связке ключей.

Чтобы управлять обновлениями только через Homebrew, отключи автоматические проверки в Кромке и закрой её перед обновлением. Cask помечен `auto_updates true`, поэтому для принудительного включения таких пакетов в обновление используй команду с явным именем.

```sh
brew update
brew upgrade --cask --greedy toxakrotoff-ship-it/tap/kromka
```

Homebrew ведёт собственный учёт версий. После обновления через Sparkle сверяй версию в меню самой Кромки.

## Сборка из исходников

Установи [Xcode](https://developer.apple.com/xcode/) с SDK macOS 26 или новее и открой его один раз для установки компонентов. SDK нужен для компиляции эффекта стекла. На macOS 14 и 15 приложение использует запасной вариант оформления.

```sh
git clone https://github.com/toxakrotoff-ship-it/Kromka.git
cd Kromka
./build.command
open -R "build/Кромка.app"
```

Скрипт запускает тесты, генерирует иконку, собирает приложение для текущей архитектуры и проверяет подпись. Перетащи выделенное приложение в «Программы». Сборка оставляет установленную копию на месте. Предыдущий результат из `build/` перемещается в `build/previous.*`.

| Команда | Результат |
| --- | --- |
| `./build.command --test` | Только тесты логики, без запуска приложения |
| `./build.command --universal` | Один пакет с arm64 и x86_64 |
| `./build.command --release` | Универсальная сборка с проверкой обновлений. Скачивает Sparkle 2.11.1 и проверяет SHA-256 |
| `./build.command --qa` | Оконный тест в активной графической сессии, снимки в `build/qa/` |
| `KROMKA_SIGN_IDENTITY="Apple Development" ./build.command` | Подпись своим сертификатом из связки ключей, если он есть |

Обычная и универсальная сборки из исходников работают без Sparkle. Это сохраняет локальные изменения при выходе нового релиза. [Как подготовить подписанное обновление](docs/releases.md).

Для оконной проверки оставь левый край экрана свободным. Тест работает с демонстрационными задачами и встречами. В снимки могут попасть локальные показатели, названия устройств и сведения о воспроизведении. Проверяй их перед публикацией.

### Где что лежит

- [Sources/Core](Sources/Core) — модели, разбор задач, настройки и проверки ресурсов. Этот код вместе с [Tests/Unit](Tests/Unit) собирается для `--test`.
- [Sources/App](Sources/App) — окно, виджеты и интеграции с macOS. Для `--qa` к приложению подключаются [оконные проверки](Tests/UI).
- [Sources/Updates](Sources/Updates) — интеграция со Sparkle, только для `--release`.
- [Resources](Resources) и [scripts](scripts) — параметры приложения, генератор иконки и упаковка релиза.

[Сборка](build.command) подхватывает Swift-файлы из этих каталогов рекурсивно. Новый файл с логикой добавляй в соответствующий раздел `Sources/Core`, представление SwiftUI — в `Sources/App`.

Для новых подписей используй `tr("Текст")` и добавляй перевод в [Localizable.strings](Resources/en.lproj/Localizable.strings). Русский текст служит ключом и запасным вариантом. В перечислениях с сохранёнными настройками переводи только подпись при выводе, сохраняя прежний `rawValue`.

Стиль задан в [.swift-format](.swift-format). Из корня проекта можно отформатировать исходники и проверить результат.

```sh
xcrun swift-format format --in-place --recursive Sources Tests scripts
xcrun swift-format lint --strict --recursive Sources Tests scripts
./build.command --test
```

## Данные и разрешения

- Ярлыки и задачи хранятся локально. Календарь и уведомления подключаются по желанию. Для чтения встреч macOS запрашивает полный доступ к календарям.
- Запись буфера обмена изначально выключена. Нажми ▶ в «Инструментах», чтобы включить её. Закреплённые записи сохраняются в зашифрованном виде, ключ хранится в связке ключей. Фильтр секретов может ошибаться.
- Папки проектов, сайты и избранные SSH-профили при первой установке пусты. Добавленные сайты и порты избранных профилей проверяются раз в пять минут, пока включён мониторинг. Профили читаются из локальной конфигурации SSH.
- Виджет лимитов использует установленный Codex CLI с текущей авторизацией. Его можно скрыть в «Оформление → Панель». Для расширенного плеера доступен [media-control](https://github.com/ungive/media-control). Для вставки в другие программы и управления медиаклавишами может понадобиться универсальный доступ.

## English

Kromka is a native macOS sidebar with an English and Russian interface. Hover at the middle of the left screen edge to open shortcuts, tasks, calendar, media controls and system stats. Developer widgets include Git, HTTPS and SSH checks.

[See the English screenshots](https://toxakrotoff-ship-it.github.io/Kromka/?lang=en) · [Clock settings](docs/en/clock.png)

Choose **Language** in the menu bar or click the clock and open **Panel → Language**. Kromka follows your macOS language preferences by default. Switching languages keeps existing tasks and settings. Try `Call tomorrow at 15:00 30 minutes before #Demo` or `Review PR in 2 hours`. Quick entry accepts both languages and uses 24-hour time.

Install with `brew install --cask toxakrotoff-ship-it/tap/kromka` or use the ZIP below. Starting with 2.1.0, both builds check GitHub Releases daily and install verified updates on quit. Use the menu bar to check manually or turn off automatic checks. Older builds need one manual upgrade.

[Download the universal ZIP](https://github.com/toxakrotoff-ship-it/Kromka/releases/latest/download/Kromka-macOS-universal.zip) for macOS 14+ on Apple Silicon or Intel. Verify it against `SHA256SUMS` from the same release, unzip, move **Кромка.app** to Applications and open it. Look for the sidebar icon in the menu bar. The build is ad hoc signed and has no Apple notarization. If you trust the download and macOS cannot verify the developer, follow [Apple’s Open Anyway instructions](https://support.apple.com/en-us/102445). Keep Gatekeeper enabled.

To build locally, install Xcode with the macOS 26 SDK or newer, clone this repository and run `./build.command`. Tests run before compilation. The app is in `build/Кромка.app`. No signing account is needed.

## Обратная связь · Feedback

[Сообщи об ошибке или предложи виджет](https://github.com/toxakrotoff-ship-it/Kromka/issues). Для ошибки укажи версии macOS и Кромки и шаги для повторения. Перед публикацией скриншота скрой события, буфер обмена и имена серверов.

[Report a bug or suggest a widget](https://github.com/toxakrotoff-ship-it/Kromka/issues) in English or Russian. Include the app and macOS versions. Please redact private data from screenshots.

## License

[MIT](LICENSE) · [Sparkle license and third-party notices](https://github.com/sparkle-project/Sparkle/blob/2.11.1/LICENSE)
