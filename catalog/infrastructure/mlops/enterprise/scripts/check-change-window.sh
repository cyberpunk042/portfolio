#!/usr/bin/env bash
# Fail if NOW falls inside a production change freeze. The same script and
# calendar format as the DevOps · Enterprise stack's, so an organisation
# running both keeps one freeze calendar.
#
#   scripts/check-change-window.sh [FREEZES_FILE] [NOW]
#
# FREEZES_FILE  default change-freezes.tsv (start<TAB>end<TAB>reason, UTC)
# NOW           default current time; any `date -d` format (used by tests)
#
# Exit 0: outside every freeze. Exit 1: inside a freeze (reason printed).
# Exit 2: malformed file — a freeze calendar that can't be read must not
# silently allow changes.
set -euo pipefail

file="${1:-change-freezes.tsv}"
now_epoch="$(date -u -d "${2:-now}" +%s)"

[[ -r "$file" ]] || { echo "::error::freeze calendar ${file} not readable"; exit 2; }

line_no=0
while IFS=$'\t' read -r start end reason || [[ -n "${start:-}" ]]; do
  line_no=$((line_no + 1))
  [[ -z "${start// /}" || "$start" == \#* ]] && continue
  if ! start_epoch="$(date -u -d "$start" +%s 2>/dev/null)" \
    || ! end_epoch="$(date -u -d "${end:-}" +%s 2>/dev/null)" \
    || ((end_epoch <= start_epoch)); then
    echo "::error::${file}:${line_no}: invalid freeze window"
    exit 2
  fi
  if ((now_epoch >= start_epoch && now_epoch < end_epoch)); then
    echo "::error title=change-freeze::Inside change freeze '${reason:-unnamed}' (${start} → ${end})"
    exit 1
  fi
done <"$file"

echo "Outside all change freezes."
