#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
INPUT="$(cat || true)"

TARGET_FILE="$(python3 - "$INPUT" << 'PYEOF'
import json, sys
raw = sys.argv[1].strip()
if not raw:
    sys.exit(0)
try:
    data = json.loads(raw)
except Exception:
    sys.exit(0)
ti = data.get("tool_input") or {}
print(ti.get("file_path") or ti.get("path") or "")
PYEOF
)"

if [ -z "$TARGET_FILE" ]; then
  exit 0
fi

case "$TARGET_FILE" in
  *workspace/output/openroad-eda-tutorial/*.md)
    if [ -f "$TARGET_FILE" ]; then
      if ! OUTPUT="$(cd "$ROOT_DIR" && python3 "$ROOT_DIR/workflow/scripts/check_style.py" --file "$TARGET_FILE" 2>&1)"; then
        echo "$OUTPUT" >&2
        echo "BLOCKED: 违反 plain-talk-explainer 写作规范，请立即按上述提示改写后再继续。" >&2
        exit 2
      fi
    fi
    ;;
esac
exit 0
