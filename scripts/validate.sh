#!/usr/bin/env bash
# Проверка манифестов обоих каналов: схема version.json и, для опубликованных
# билдов, совпадение sha256/size с файлом бандла.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"
REPO="$(basics_repo_root)"

python3 - "$REPO" <<'PY'
import hashlib, json, os, sys

repo = sys.argv[1]
schema = {
    "version": str, "build": int, "minNativeShell": int, "bundle": str,
    "sha256": str, "size": int, "notes": str, "mandatory": bool,
}
errors = 0
for channel in ("test", "stable"):
    path = os.path.join(repo, channel, "version.json")
    try:
        with open(path, encoding="utf-8") as f:
            m = json.load(f)
    except Exception as e:
        print(f"{channel}: ОШИБКА чтения version.json: {e}")
        errors += 1
        continue
    for field, typ in schema.items():
        # bool — подкласс int, проверяем тип строго
        if field not in m or type(m[field]) is not typ:
            print(f"{channel}: ОШИБКА поля {field!r} (нужен {typ.__name__})")
            errors += 1
    if errors:
        continue
    if m["build"] == 0:
        print(f"{channel}: плейсхолдер, билд ещё не опубликован (v{m['version']})")
        continue
    bundle = os.path.join(repo, channel, m["bundle"])
    if not os.path.isfile(bundle):
        print(f"{channel}: ОШИБКА — нет файла бандла {m['bundle']}")
        errors += 1
        continue
    data = open(bundle, "rb").read()
    digest = hashlib.sha256(data).hexdigest()
    if digest != m["sha256"] or len(data) != m["size"]:
        print(f"{channel}: ОШИБКА — sha256/size не совпадают с бандлом")
        errors += 1
        continue
    print(f"{channel}: OK v{m['version']} build {m['build']} "
          f"({m['size']} байт, sha256 {m['sha256'][:12]}…)")
sys.exit(1 if errors else 0)
PY
