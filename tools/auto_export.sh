#!/usr/bin/env bash
# Wait for the working tree to parse cleanly, then export + verify the Windows release.
set -u
WS="D:/code/zhp/AI-Project/游戏开发/gamedev-workspace"
GODOT="$WS/engine/godot-4.2.2-stable/Godot_v4.2.2-stable_win64_console.exe"
PROJ="$WS/projects/HighwayDrive"
OUT="$WS/build"
LOG=/tmp/auto_export.log

: > "$LOG"
echo "=== auto export watcher started $(date) ===" >> "$LOG"

for attempt in $(seq 1 60); do
  # 1) source must be unchanged for 2 consecutive polls (whole scripts tree)
  SRC_HASH() { find "$PROJ/scripts" -name '*.gd' -exec md5sum {} + 2>/dev/null | sort | md5sum | cut -d' ' -f1; }
  H1=$(SRC_HASH)
  sleep 25
  H2=$(SRC_HASH)
  if [ "$H1" != "$H2" ]; then
    echo "[$attempt] source still churning, retry" >> "$LOG"
    continue
  fi

  # 2) export into a scratch location first; only publish if the log is clean
  SCRATCH=/tmp/exp_$attempt
  rm -rf "$SCRATCH"; mkdir -p "$SCRATCH"
  "$GODOT" --headless --path "$PROJ" --export-release "Windows Desktop" \
      "$SCRATCH/HighwayDrive.exe" > "$SCRATCH/exp.log" 2>&1
  RC=$?

  # 3) source must not have changed during the export either
  H3=$(SRC_HASH)
  if [ "$H3" != "$H2" ]; then
    echo "[$attempt] source changed during export, discard" >> "$LOG"
    continue
  fi

  ERRS=$(grep -a -c -E "SCRIPT ERROR|Parse Error|Failed to load script" "$SCRATCH/exp.log" 2>/dev/null | head -1)
  ERRS=${ERRS:-0}
  echo "[$attempt] export rc=$RC script_errors=$ERRS" >> "$LOG"

  if [ "$ERRS" != "0" ]; then
    echo "[$attempt] script errors in export, waiting for source fix" >> "$LOG"
    grep -a -E "SCRIPT ERROR|Parse Error" "$SCRATCH/exp.log" | head -3 >> "$LOG"
    continue
  fi

  # 4) publish to build/
  rm -f "$OUT/HighwayDrive.exe" "$OUT/HighwayDrive.pck"
  cp "$SCRATCH/HighwayDrive.exe" "$SCRATCH/HighwayDrive.pck" "$OUT/"
  echo "[$attempt] published to build/" >> "$LOG"

  # 5) runtime verification: 3 runs, need exit 0 and zero script errors each time
  ALLOK=1
  for r in 1 2 3; do
    ( cd "$OUT" && timeout 150 ./HighwayDrive.exe -- --auto-start 0 --auto-drive ) \
        > "$SCRATCH/run$r.txt" 2>&1
    RRC=$?
    RERR=$(grep -a -c -E "SCRIPT ERROR|Parse Error|Failed to load script" "$SCRATCH/run$r.txt" 2>/dev/null | head -1)
    RERR=${RERR:-0}
    echo "[$attempt] run$r exit=$RRC script_errors=$RERR" >> "$LOG"
    if [ "$RRC" != "0" ] || [ "$RERR" != "0" ]; then ALLOK=0; fi
  done

  if [ "$ALLOK" = "1" ]; then
    echo "[$attempt] ALL RUNS CLEAN" >> "$LOG"
    ls -la "$OUT/HighwayDrive.exe" "$OUT/HighwayDrive.pck" >> "$LOG"
    echo "SUCCESS" >> "$LOG"
    break
  else
    echo "[$attempt] runtime verification FAILED, discarding" >> "$LOG"
    rm -f "$OUT/HighwayDrive.exe" "$OUT/HighwayDrive.pck"
  fi
done
echo "=== watcher done $(date) ===" >> "$LOG"
