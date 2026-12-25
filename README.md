# Кромка · Kromka

[**Скачать для Mac**](https://github.com/toxakrotoff-ship-it/Kromka/releases/latest/download/Kromka-macOS-universal.zip) · [Все релизы и SHA-256](https://github.com/toxakrotoff-ship-it/Kromka/releases) · [Руководство](docs/guide.ru.md) · [English](#english)

<img align="right" src="docs/tasks.png" width="269" alt="Кромка с демонстрационными задачами и встречами">

Подведи курсор к середине левого края экрана. Появится панель с ярлыками, встречами, задачами и показателями Mac. Уведи курсор — панель скроется. Её также можно открыть из строки меню.

- **Главная** — приложения и папки, календарь, плеер, нагрузка, задачи с повторами и напоминаниями. Попробуй ввести «Собрать проект завтра в 15:00 за 30 минут #Demo».
- **Инструменты** — история буфера обмена, изменения в Git, доступность сайтов, SSH и заряд Bluetooth-устройств.
- **Оформление** — нажми на часы, чтобы поменять тему, размер, порядок и видимость виджетов.

## Установка

Нужен Mac с **macOS 14 Sonoma или новее**. Один ZIP для Apple Silicon и Intel. Интерфейс на русском. Для готовой сборки Xcode и аккаунт разработчика не нужны.

1. Скачай `Kromka-macOS-universal.zip` из [последнего релиза](https://github.com/toxakrotoff-ship-it/Kromka/releases/latest). В разделе Assets также есть `SHA256SUMS` для проверки архива.
2. Распакуй ZIP, перетащи **Кромка.app** в **Программы** и открой двойным щелчком.
3. Если macOS не может проверить разработчика, закрой предупреждение. Если доверяешь источнику и проверил архив, открой **Системные настройки → Конфиденциальность и безопасность** и подтверди открытие именно Кромки кнопкой **«Всё равно открыть»** (Open Anyway). [Инструкция Apple](https://support.apple.com/ru-ru/102445).
4. Ищи значок боковой панели в строке меню. Значка в Dock нет. Для автозапуска добавь Кромку в объекты входа macOS.

<br clear="right">

Релиз подписан локально (ad hoc). У него нет Developer ID и нотариального заверения Apple. Подпись не удостоверяет автора. На управляемом Mac запуск может быть запрещён. При сообщении о повреждении, вредоносном ПО или несовпадении контрольной суммы остановись. Отключать Gatekeeper не нужно.

Для проверки скачай оба файла из **одного релиза** в «Загрузки» и выполни в Терминале до распаковки (ожидается `OK`).

```sh
cd ~/Downloads
shasum -a 256 -c SHA256SUMS
```

Чтобы обновиться, выйди из Кромки через строку меню и замени приложение в «Программах». После смены подписи macOS может снова запросить разрешения или доступ к связке ключей.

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
| `./build.command --universal` | Один пакет с arm64 и x86_64 |
| `./build.command --qa` | Оконный тест в активной графической сессии, снимки в `build/qa/` |
| `KROMKA_SIGN_IDENTITY="Apple Development" ./build.command` | Подпись своим сертификатом из связки ключей, если он есть |

Для оконной проверки оставь левый край экрана свободным. Тест работает с демонстрационными задачами и встречами. В снимки могут попасть локальные показатели, названия устройств и сведения о воспроизведении. Проверяй их перед публикацией.

## Данные и разрешения

- Ярлыки и задачи хранятся локально. Календарь и уведомления подключаются по желанию. Для чтения встреч macOS запрашивает полный доступ к календарям.
- Запись буфера обмена изначально выключена. Нажми ▶ в «Инструментах», чтобы включить её. Закреплённые записи сохраняются в зашифрованном виде, ключ хранится в связке ключей. Фильтр секретов может ошибаться.
- Папки проектов, сайты и избранные SSH-профили при первой установке пусты. Добавленные сайты и порты избранных профилей проверяются раз в пять минут, пока включён мониторинг. Профили читаются из локальной конфигурации SSH.
- Виджет лимитов использует установленный Codex CLI с текущей авторизацией. Его можно скрыть в «Оформление → Панель». Для расширенного плеера доступен [media-control](https://github.com/ungive/media-control). Для вставки в другие программы и управления медиаклавишами может понадобиться универсальный доступ.

## English

Kromka is a native **Russian-language** macOS sidebar. Hover at the middle of the left screen edge to open shortcuts, tasks, calendar, media controls and system stats. Developer widgets include Git, HTTPS and SSH checks.

[Download the universal ZIP](https://github.com/toxakrotoff-ship-it/Kromka/releases/latest/download/Kromka-macOS-universal.zip) for macOS 14+ on Apple Silicon or Intel. Verify it against `SHA256SUMS` from the same release, unzip, move **Кромка.app** to Applications and open it. Look for the sidebar icon in the menu bar. The build is ad hoc signed and has no Apple notarization. If you trust the download and macOS cannot verify the developer, follow [Apple’s Open Anyway instructions](https://support.apple.com/en-us/102445). Keep Gatekeeper enabled.

To build locally, install Xcode with the macOS 26 SDK or newer, clone this repository and run `./build.command`. Tests run before compilation. The app is in `build/Кромка.app`. No signing account is needed.

## License

[MIT](LICENSE)
