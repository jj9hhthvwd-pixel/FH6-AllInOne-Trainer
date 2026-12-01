#!/usr/bin/env bash
# Steam launch option wrapper: starts the trainer INSIDE the game's own Proton session.
#
# In Steam: Forza Horizon 6 -> Properties -> Launch Options:
#   /home/deck/Downloads/FH6AllInOneTrainer-v8.7.0-win-steamos/steamos/launch-with-game.sh %command%
# (adjust the path; optional: FH6_TRAINER_EXE=/path/to/FH6AllInOneTrainer.exe FH6_TRAINER_DELAY=40 before the script)
#
# Log: ~/fh6-trainer-launch.log
LOG="$HOME/fh6-trainer-launch.log"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EXE="${FH6_TRAINER_EXE:-$HERE/../FH6AllInOneTrainer.exe}"
DELAY="${FH6_TRAINER_DELAY:-40}"

# %command% contains ".../proton waitforexitandrun .../forzahorizon6.exe": find the proton script
PROTON=""
for a in "$@"; do case "$a" in */proton) PROTON="$a"; break;; esac; done

{
  echo "=== $(date) ==="
  echo "args: $*"
  echo "proton: $PROTON  exe: $EXE  delay: ${DELAY}s"
  echo "STEAM_COMPAT_DATA_PATH=$STEAM_COMPAT_DATA_PATH"
} >> "$LOG" 2>&1

if [ -x "$PROTON" ] && [ -f "$EXE" ]; then
  (
    sleep "$DELAY"
    echo "[$(date +%T)] starting trainer" >> "$LOG"
    "$PROTON" run "$(readlink -f "$EXE")" >> "$LOG" 2>&1
    echo "[$(date +%T)] trainer exited ($?)" >> "$LOG"
  ) &
else
  echo "Trainer NOT started (proton script or exe not found)" >> "$LOG"
fi

exec "$@"
