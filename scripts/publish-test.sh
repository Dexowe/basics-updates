#!/usr/bin/env bash
# Публикация в тестовый канал. Все опции — см. publish.sh --help.
set -euo pipefail
exec "$(cd "$(dirname "$0")" && pwd)/publish.sh" test "$@"
