# Общие помощники для скриптов basics-updates. Подключается через source, не запускается напрямую.

# Корень репозитория basics-updates (папка над scripts/).
basics_repo_root() {
  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[1]:-$0}")" && pwd)"
  cd "$script_dir/.." && pwd
}

# Stable публикуем/откатываем только после явного одобрения Basov (--approved).
basics_require_approval() {
  local channel="$1" approved="$2"
  if [ "$channel" = "stable" ] && [ "$approved" != "1" ]; then
    echo "ОТКАЗ: канал stable меняется только после явного одобрения Basov." >&2
    echo "Сначала опубликуй в test, проверь, получи одобрение и повтори с --approved." >&2
    exit 2
  fi
}

basics_check_channel() {
  case "$1" in
    test|stable) ;;
    *) echo "Ошибка: канал должен быть test или stable (получено: $1)" >&2; exit 2 ;;
  esac
}

# Коммит только уже staged изменений. Если git identity не настроена,
# используем локальную заглушку, не трогая глобальный конфиг.
basics_git_commit() {
  local repo="$1" message="$2"
  if git -C "$repo" diff --cached --quiet; then
    echo "Нет изменений для коммита — ничего не делаю."
    return 1
  fi
  if [ -n "$(git -C "$repo" config user.email || true)" ]; then
    git -C "$repo" commit -q -m "$message"
  else
    git -C "$repo" -c user.name="Basics" -c user.email="basics@localhost" \
      commit -q -m "$message"
  fi
  echo "Локальный коммит: $(git -C "$repo" log -1 --format='%h %s')"
  return 0
}

# Push — только по явному --push. Если remote недоступен, локальный коммит
# сохраняется, скрипт завершается с кодом 3, чтобы это не прошло незамеченным.
basics_maybe_push() {
  local repo="$1" push="$2"
  if [ "$push" != "1" ]; then
    echo "Push не делаю (нужен явный --push). Коммит остался локально."
    return 0
  fi
  local key="$repo/../../.ssh/basics-updates-deploy"
  local branch
  branch="$(git -C "$repo" branch --show-current)"
  [ -n "$branch" ] || branch="main"
  echo "Push в origin/$branch ..."
  if [ -f "$key" ]; then
    if GIT_SSH_COMMAND="ssh -i $key -o IdentitiesOnly=yes" \
        git -C "$repo" push origin "$branch"; then
      echo "Push выполнен."
      return 0
    fi
  else
    if git -C "$repo" push origin "$branch"; then
      echo "Push выполнен."
      return 0
    fi
  fi
  echo "ВНИМАНИЕ: push не удался (remote недоступен или репозиторий на GitHub ещё не создан)." >&2
  echo "Локальный коммит сохранён, ничего не потеряно. Повтори push позже вручную." >&2
  exit 3
}
