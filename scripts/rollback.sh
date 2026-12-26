#!/usr/bin/env bash
# Откат канала (test или stable) к предыдущему опубликованному состоянию.
#
# Восстанавливает <канал>/version.json и <канал>/bundle.html из предыдущего
# коммита, трогавшего этот канал (или из --to <ref>), и коммитит локально.
# История не переписывается: откат — обычный новый коммит.
# Stable требует --approved (явное одобрение Basov).
#
# Примеры:
#   scripts/rollback-test.sh --dry-run
#   scripts/rollback-stable.sh --approved --push
#   scripts/rollback.sh test --to HEAD~2
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"
REPO="$(basics_repo_root)"

usage() {
  cat <<'EOF'
Использование: rollback.sh <test|stable> [опции]
  --approved     обязательно для stable (явное одобрение Basov)
  --to REF       откатиться к состоянию канала в коммите REF
                 (по умолчанию: предыдущий коммит, трогавший канал)
  --dry-run      только показать план, ничего не менять
  --no-commit    восстановить файлы канала, но не коммитить
  --push         после коммита запушить (deploy key из ../../.ssh)
EOF
}

CHANNEL="${1:-}"
case "$CHANNEL" in
  test|stable) shift ;;
  -h|--help|"") usage; exit 0 ;;
  *) echo "Ошибка: первый аргумент — канал test или stable." >&2; usage >&2; exit 2 ;;
esac

APPROVED=0; TO=""; DRY_RUN=0; NO_COMMIT=0; PUSH=0
while [ $# -gt 0 ]; do
  case "$1" in
    --approved) APPROVED=1 ;;
    --to) TO="${2:?--to требует ref}"; shift ;;
    --dry-run) DRY_RUN=1 ;;
    --no-commit) NO_COMMIT=1 ;;
    --push) PUSH=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Неизвестная опция: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

basics_require_approval "$CHANNEL" "$APPROVED"

if [ -n "$TO" ]; then
  TARGET="$(git -C "$REPO" rev-parse --verify "$TO^{commit}" 2>/dev/null)" || {
    echo "Ошибка: не найден коммит $TO" >&2; exit 1; }
else
  # Второй коммит в истории канала = предыдущее опубликованное состояние.
  TARGET="$(git -C "$REPO" log --format=%H -- "$CHANNEL/version.json" | sed -n '2p')"
  if [ -z "$TARGET" ]; then
    echo "Откатывать некуда: у канала $CHANNEL пока только одно состояние в истории."
    if [ "$DRY_RUN" = "1" ]; then
      echo "DRY-RUN: ничего не изменено."
      exit 0
    fi
    exit 1
  fi
fi

echo "Канал:   $CHANNEL"
echo "Сейчас:  $(cat "$REPO/$CHANNEL/version.json" 2>/dev/null || echo '(нет манифеста)')"
echo "Откат к: $(git -C "$REPO" log -1 --format='%h %s' "$TARGET")"
echo "Манифест после отката:"
git -C "$REPO" show "$TARGET:$CHANNEL/version.json" 2>/dev/null || echo "  (в том коммите манифеста не было)"

if [ "$DRY_RUN" = "1" ]; then
  echo "DRY-RUN: ничего не изменено."
  exit 0
fi

git -C "$REPO" checkout "$TARGET" -- "$CHANNEL/version.json"
if git -C "$REPO" cat-file -e "$TARGET:$CHANNEL/bundle.html" 2>/dev/null; then
  git -C "$REPO" checkout "$TARGET" -- "$CHANNEL/bundle.html"
else
  # В целевом состоянии бандла не было (плейсхолдер) — убираем текущий.
  rm -f "$REPO/$CHANNEL/bundle.html"
fi
git -C "$REPO" add -A -- "$CHANNEL"

if [ "$NO_COMMIT" = "1" ]; then
  echo "Файлы канала $CHANNEL восстановлены, коммит пропущен (--no-commit)."
  exit 0
fi

if basics_git_commit "$REPO" "rollback($CHANNEL): restore $(git -C "$REPO" rev-parse --short "$TARGET")"; then
  basics_maybe_push "$REPO" "$PUSH"
fi
