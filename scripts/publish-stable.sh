#!/usr/bin/env bash
# Публикация в стабильный канал. Требует --approved: stable меняется только
# после явного одобрения Basov и проверки той же версии в test.
# Все опции — см. publish.sh --help.
set -euo pipefail
exec "$(cd "$(dirname "$0")" && pwd)/publish.sh" stable "$@"
