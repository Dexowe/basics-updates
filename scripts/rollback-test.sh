#!/usr/bin/env bash
# Откат тестового канала к предыдущему состоянию. Опции — rollback.sh --help.
set -euo pipefail
exec "$(cd "$(dirname "$0")" && pwd)/rollback.sh" test "$@"
