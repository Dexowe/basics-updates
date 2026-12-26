#!/usr/bin/env bash
# Публикация OTA-бандла Basics в один канал (test или stable).
#
# Берёт собранный интерфейс (по умолчанию ../../app/web/index.html
# относительно этого репозитория, т.е. couple-lists-app/app/web/index.html;
# также проверяет ../app/web/index.html), считает sha256 и размер, кладёт
# копию в <канал>/bundle.html, обновляет <канал>/version.json и коммитит
# локально. Второй канал не трогается. Push — только с --push; если remote
# недоступен, локальный коммит сохраняется (код выхода 3).
#
# Stable требует --approved (явное одобрение Basov после проверки test).
#
# Примеры:
#   scripts/publish-test.sh --version 0.2.0 --notes "Продукты и бытовое"
#   scripts/publish-stable.sh --approved --version 0.2.0 --notes "Продукты и бытовое" --push
#   scripts/publish-test.sh --dry-run
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"
REPO="$(basics_repo_root)"

usage() {
  cat <<'EOF'
Использование: publish.sh <test|stable> [опции]
  --approved           обязательно для stable (явное одобрение Basov)
  --version X.Y.Z      версия (по умолчанию: текущая из version.json,
                       для первого билда 0.1.0)
  --build N            номер билда (по умолчанию: текущий + 1)
  --min-native-shell N минимальная версия Android-оболочки (по умолчанию 1)
  --notes "текст"      что нового (только фактические изменения)
  --mandatory          обязательное обновление
  --source PATH        путь к index.html (по умолчанию ищется в ../app и ../../app)
  --dry-run            только показать план и манифест, ничего не менять
  --no-commit          обновить файлы канала, но не коммитить
  --push               после коммита запушить (deploy key из ../../.ssh)
EOF
}

CHANNEL="${1:-}"
case "$CHANNEL" in
  test|stable) shift ;;
  -h|--help|"") usage; exit 0 ;;
  *) echo "Ошибка: первый аргумент — канал test или stable." >&2; usage >&2; exit 2 ;;
esac

APPROVED=0; VERSION=""; BUILD=""; MIN_NATIVE=""; NOTES=""; NOTES_SET=0
MANDATORY=0; SOURCE=""; DRY_RUN=0; NO_COMMIT=0; PUSH=0
while [ $# -gt 0 ]; do
  case "$1" in
    --approved) APPROVED=1 ;;
    --version) VERSION="${2:?--version требует значение}"; shift ;;
    --build) BUILD="${2:?--build требует значение}"; shift ;;
    --min-native-shell) MIN_NATIVE="${2:?--min-native-shell требует значение}"; shift ;;
    --notes) NOTES="${2:?--notes требует значение}"; NOTES_SET=1; shift ;;
    --mandatory) MANDATORY=1 ;;
    --source) SOURCE="${2:?--source требует путь}"; shift ;;
    --dry-run) DRY_RUN=1 ;;
    --no-commit) NO_COMMIT=1 ;;
    --push) PUSH=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Неизвестная опция: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

basics_require_approval "$CHANNEL" "$APPROVED"

# --- Ищем исходный index.html ---
CANDIDATES=()
if [ -n "$SOURCE" ]; then
  CANDIDATES=("$SOURCE")
elif [ -n "${BASICS_APP_INDEX:-}" ]; then
  CANDIDATES=("$BASICS_APP_INDEX")
else
  CANDIDATES=(
    "$REPO/../../app/web/index.html"
    "$REPO/../app/web/index.html"
    "$PWD/../app/web/index.html"
  )
fi
SRC=""
for c in "${CANDIDATES[@]}"; do
  if [ -f "$c" ]; then SRC="$c"; break; fi
done

if [ -z "$SRC" ]; then
  echo "Не найден исходный index.html. Проверял:" >&2
  printf '  %s\n' "${CANDIDATES[@]}" >&2
  if [ "$DRY_RUN" = "1" ]; then
    echo "DRY-RUN: источник пока отсутствует (app/web/index.html ещё не готов) —"
    echo "публиковать нечего, план: скопировать его в $CHANNEL/bundle.html,"
    echo "посчитать sha256/size, обновить $CHANNEL/version.json и закоммитить локально."
    echo "Канал $CHANNEL не изменён."
    exit 0
  fi
  echo "Собери интерфейс или укажи путь через --source." >&2
  exit 1
fi

# --- Текущий манифест канала (для значений по умолчанию) ---
MANIFEST="$REPO/$CHANNEL/version.json"
read_manifest_field() {
  python3 - "$MANIFEST" "$1" <<'PY'
import json, sys
try:
    with open(sys.argv[1], encoding="utf-8") as f:
        print(json.load(f).get(sys.argv[2], ""))
except Exception:
    print("")
PY
}
CUR_VERSION="$(read_manifest_field version)"
CUR_BUILD="$(read_manifest_field build)"
CUR_MIN_NATIVE="$(read_manifest_field minNativeShell)"

[ -n "$VERSION" ] || VERSION="$CUR_VERSION"
if [ -z "$VERSION" ] || [ "$VERSION" = "0.0.0" ]; then VERSION="0.1.0"; fi
if [ -z "$BUILD" ]; then
  case "$CUR_BUILD" in ''|*[!0-9]*) BUILD=1 ;; *) BUILD=$((CUR_BUILD + 1)) ;; esac
fi
[ -n "$MIN_NATIVE" ] || MIN_NATIVE="${CUR_MIN_NATIVE:-1}"
case "$MIN_NATIVE" in ''|*[!0-9]*) MIN_NATIVE=1 ;; esac
[ "$NOTES_SET" = "1" ] || echo "Предупреждение: --notes не задан, notes будет пустым." >&2

case "$VERSION" in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *) echo "Ошибка: версия должна быть вида X.Y.Z (получено: $VERSION)" >&2; exit 2 ;;
esac
case "$BUILD" in
  ''|*[!0-9]*) echo "Ошибка: build должен быть числом (получено: $BUILD)" >&2; exit 2 ;;
esac

SHA256="$(sha256sum "$SRC" | awk '{print $1}')"
SIZE="$(wc -c < "$SRC" | tr -d ' ')"
MANDATORY_JSON="false"; [ "$MANDATORY" = "1" ] && MANDATORY_JSON="true"

NEW_MANIFEST="$(python3 - "$VERSION" "$BUILD" "$MIN_NATIVE" "$SHA256" "$SIZE" "$NOTES" "$MANDATORY_JSON" <<'PY'
import json, sys
manifest = {
    "version": sys.argv[1],
    "build": int(sys.argv[2]),
    "minNativeShell": int(sys.argv[3]),
    "bundle": "bundle.html",
    "sha256": sys.argv[4],
    "size": int(sys.argv[5]),
    "notes": sys.argv[6],
    "mandatory": sys.argv[7] == "true",
}
print(json.dumps(manifest, ensure_ascii=False))
PY
)"

echo "Канал:    $CHANNEL"
echo "Источник: $SRC"
echo "Бандл:    $CHANNEL/bundle.html ($SIZE байт, sha256 $SHA256)"
echo "Манифест: $NEW_MANIFEST"

if [ "$DRY_RUN" = "1" ]; then
  echo "DRY-RUN: ничего не изменено."
  exit 0
fi

cp "$SRC" "$REPO/$CHANNEL/bundle.html"
printf '%s\n' "$NEW_MANIFEST" > "$MANIFEST"

if [ "$NO_COMMIT" = "1" ]; then
  echo "Файлы канала $CHANNEL обновлены, коммит пропущен (--no-commit)."
  exit 0
fi

git -C "$REPO" add -- "$CHANNEL/bundle.html" "$CHANNEL/version.json"
if basics_git_commit "$REPO" "publish($CHANNEL): v$VERSION build $BUILD"; then
  basics_maybe_push "$REPO" "$PUSH"
fi
