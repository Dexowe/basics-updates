#!/usr/bin/env bash
# Откат стабильного канала. Требует --approved (явное одобрение Basov).
# Опции — rollback.sh --help.
set -euo pipefail
exec "$(cd "$(dirname "$0")" && pwd)/rollback.sh" stable "$@"
