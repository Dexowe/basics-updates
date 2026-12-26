# Basics — updates (public)

OTA-обновления интерфейса приложения **Basics**. Репозиторий **публичный**:
приложение без авторизации читает манифесты каналов и скачивает бандл
(один HTML-файл интерфейса). Исходный код живёт в приватном
`Dexowe/basics-source`, сюда попадает только собранный бандл.

## Правила

- **Сначала test, потом stable.** Новая версия всегда публикуется сначала
  в `test/`, проверяется на телефоне Дани, и только потом та же версия
  уходит в `stable/` (канал Бубелечек).
- **Stable — только после явного одобрения Basov.** `publish-stable.sh` и
  `rollback-stable.sh` без флага `--approved` отказываются работать.
- **Секреты и keystore не коммитить.** Никаких ключей подписи
  (`*.keystore`, `*.jks`), приватных SSH/deploy-ключей, `.env*`,
  `google-services.json`, паролей и токенов — репозиторий публичный.
  Список в `.gitignore`, но перед коммитом всё равно смотреть `git status`.
- В `notes` («Что нового») — только то, что по факту сделано и одобрено;
  у stable — только фактические изменения готового патча, без тестовых версий.
- Публикация меняет **только выбранный канал**; второй канал не трогается.

## Структура

```
index.html            служебная заглушка со ссылками на манифесты
test/
  version.json        манифест тестового канала
  bundle.html         бандл тестового канала (появляется при первой публикации)
  index.html          редирект на version.json
stable/
  version.json        манифест стабильного канала
  bundle.html         бандл стабильного канала
  index.html          редирект на version.json
scripts/
  publish.sh          публикация в канал (ядро)
  publish-test.sh     публикация в test
  publish-stable.sh   публикация в stable (нужен --approved)
  rollback.sh         откат канала к предыдущему состоянию
  rollback-test.sh    откат test
  rollback-stable.sh  откат stable (нужен --approved)
  validate.sh         проверка манифестов и sha256/size бандлов
  lib.sh              общие помощники скриптов
```

## Схема version.json

```json
{"version": "0.2.0", "build": 3, "minNativeShell": 1, "bundle": "bundle.html",
 "sha256": "<hex sha256 бандла>", "size": 123456, "notes": "Что нового",
 "mandatory": false}
```

| Поле | Тип | Смысл |
|---|---|---|
| `version` | string | Человеческая версия `X.Y.Z` |
| `build` | int | Монотонный номер билда; приложение сравнивает его, `0` = ничего не опубликовано |
| `minNativeShell` | int | Минимальная версия Android-оболочки, которой подходит бандл |
| `bundle` | string | Имя файла бандла рядом с манифестом |
| `sha256` | string | SHA-256 бандла (hex), приложение проверяет после скачивания |
| `size` | int | Размер бандла в байтах |
| `notes` | string | «Что нового» для пользователя |
| `mandatory` | bool | Обязательное обновление (нельзя пропустить) |

## Публикация

Скрипт берёт собранный интерфейс из `../../app/web/index.html`
(то есть `couple-lists-app/app/web/index.html`; также проверяется
`../app/web/index.html`, путь можно задать через `--source` или
переменную `BASICS_APP_INDEX`), считает `sha256`/`size`, обновляет только
выбранный канал и коммитит локально. Push — только с явным `--push`;
если remote недоступен, локальный коммит сохраняется (код выхода 3).

```sh
# 1. Тестовая версия (сначала всегда сюда)
scripts/publish-test.sh --version 0.2.0 --notes "Продукты и бытовое" --push

# 2. После проверки на телефоне и явного одобрения Basov — stable
scripts/publish-stable.sh --approved --version 0.2.0 --notes "Продукты и бытовое" --push

# Посмотреть план без изменений
scripts/publish-test.sh --dry-run
```

Опции: `--build N` (по умолчанию текущий + 1), `--min-native-shell N`,
`--mandatory`, `--source PATH`, `--no-commit`. Полный список —
`scripts/publish.sh --help`.

## Откат

Откат восстанавливает `version.json` и `bundle.html` канала из предыдущего
коммита, трогавшего канал, новым коммитом (история не переписывается):

```sh
scripts/rollback-test.sh --dry-run
scripts/rollback-stable.sh --approved --push
scripts/rollback.sh test --to <ref>   # к конкретному состоянию
```

## Проверка

```sh
scripts/validate.sh   # схема манифестов + sha256/size против бандлов
```

## Доступ и хостинг

Для этого репозитория заведён отдельный deploy key
(`couple-lists-app/.ssh/basics-updates-deploy`, публичная часть —
`basics-updates-deploy.pub`). Приватный ключ никуда не отправлять и не
коммитить. На GitHub: репозиторий создаётся как **public**, публичный ключ
добавляется в Settings → Deploy keys с правом записи (Allow write access),
для раздачи включается GitHub Pages из ветки `main`, папка `/ (root)` —
тогда манифесты доступны как
`https://dexowe.github.io/basics-updates/test/version.json` и
`.../stable/version.json`.

Remote: `git@github.com:Dexowe/basics-updates.git`
