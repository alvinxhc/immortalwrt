#!/usr/bin/env bash
# Full build with retry: after a failed `make -jN`, retry the failed packages one by
# one, then `make -jN` again (up to 3 rounds). Same strategy that passed in the
# local 16-vCPU VM build (Go packages such as ddns-go / sing-box / mihomo-meta
# sometimes fail under high parallelism but succeed serially).
set -uo pipefail
cd "$(dirname "$0")/../.."

J="${CI_JOBS:-}"
[ -n "$J" ] || J="$(nproc)"
LOG_DIR="${RUNNER_TEMP:-/tmp}"
LOG="$LOG_DIR/build.log"
mkdir -p "$LOG_DIR"

rc=1
for attempt in 1 2 3; do
  echo "===== make -j${J}  attempt ${attempt}  $(date '+%F %T') ====="
  make -j"$J" 2>&1 | tee "$LOG" | tail -n 5
  rc=${PIPESTATUS[0]}
  echo "make rc=$rc"
  [ "$rc" -eq 0 ] && break

  echo "--- failed packages ---"
  grep -oE 'ERROR: package/[^ ]+ failed' "$LOG" \
    | awk '{print $2}' | sed 's|^package/||' | sort -u > "$LOG_DIR/failed.txt" || true
  cat "$LOG_DIR/failed.txt"
  if [ ! -s "$LOG_DIR/failed.txt" ]; then
    # 顶层 make 不开启 V=s 时，子 make 的输出被 OpenWrt 的 verbose.mk 丢到 /dev/null
    # （子 make 失败只会看到一句 ERROR: ... failed to build），所以这里用 V=s 重跑
    # 失败的那个目标，把真实报错打出来并落盘。
    tgt=$(grep -oE 'ERROR: [^ ]+ failed to build' "$LOG" | awk '{print $2}' | head -1)
    if [ -n "$tgt" ]; then
      echo ">>> target-level failure: $tgt ; re-running with V=s for details (log: $LOG_DIR/verbose.log)"
      df -h . | tail -1
      make "$tgt/install" V=s 2>&1 | tee "$LOG_DIR/verbose.log" | tail -n 80
      echo "--- verbose log tail ---"
      tail -n 40 "$LOG_DIR/verbose.log"
    else
      echo "no failing package parsed from log; last 80 lines:"
      tail -n 80 "$LOG"
    fi
    break
  fi
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    echo ">>> retry serially: package/${p}/compile"
    make "package/${p}/compile" V=s 2>&1 | tail -n 5
  done < "$LOG_DIR/failed.txt"
done

if [ "$rc" -ne 0 ]; then
  echo "===== build FAILED ====="
  tail -n 120 "$LOG"
  exit "$rc"
fi

echo "===== build OK ====="
ls -lh bin/targets/x86/64/*.img.gz bin/targets/x86/64/*.vdi bin/targets/x86/64/*.manifest 2>/dev/null \
  || ls -lh bin/targets/x86/64/ || true
