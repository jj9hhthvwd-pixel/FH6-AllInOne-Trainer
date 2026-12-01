#!/usr/bin/env bash
# Starts the FH6 All-in-One Trainer inside the SAME Proton prefix as Forza Horizon 6
# (Steam Deck / SteamOS / any Linux with Steam + Proton).
# Usage: ./run-trainer.sh [path/to/FH6AllInOneTrainer.exe] [steam_appid]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EXE="${1:-$HERE/../FH6AllInOneTrainer.exe}"
APPID="${2:-}"
[ -f "$EXE" ] || { echo "Trainer exe not found: $EXE"; exit 1; }
EXE="$(readlink -f "$EXE")"

for root in "$HOME/.local/share/Steam" "$HOME/.steam/steam" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
  [ -d "$root/steamapps" ] && { STEAM="$root"; break; }
done
[ -n "${STEAM:-}" ] || { echo "Steam folder not found."; exit 1; }

# Auto-detect the Steam AppID of Forza Horizon 6 (also searches extra library folders / SD card)
if [ -z "$APPID" ]; then
  LIBS=("$STEAM")
  if [ -f "$STEAM/steamapps/libraryfolders.vdf" ]; then
    while IFS= read -r p; do LIBS+=("$p"); done < <(grep -oP '"path"\s+"\K[^"]+' "$STEAM/steamapps/libraryfolders.vdf")
  fi
  for lib in "${LIBS[@]}"; do
    f="$(grep -il 'installdir.*Forza Horizon 6' "$lib"/steamapps/appmanifest_*.acf 2>/dev/null | head -1 || true)"
    [ -n "$f" ] && { APPID="$(basename "$f" | sed 's/[^0-9]//g')"; break; }
  done
fi
[ -n "$APPID" ] || { echo "Could not find Forza Horizon 6. Pass the AppID: ./run-trainer.sh <exe> <appid>"; exit 1; }
echo "Forza Horizon 6 AppID: $APPID"

if ! pgrep -f ForzaHorizon6 >/dev/null; then
  echo "WARNING: Forza Horizon 6 is not running. Start the game first, load into the world, then run this."
fi

# 0) BEST: join the running game's own container + wineserver (pressure-vessel).
#    protontricks/proton started from outside create a NEW container and cannot see the game.
LAUNCH_CLIENT="$(command -v steam-runtime-launch-client || true)"
[ -z "$LAUNCH_CLIENT" ] && LAUNCH_CLIENT="$(ls "$STEAM"/steamapps/common/SteamLinuxRuntime_*/pressure-vessel/bin/steam-runtime-launch-client 2>/dev/null | head -1 || true)"
[ -z "$LAUNCH_CLIENT" ] && LAUNCH_CLIENT="$(ls "$STEAM"/steamrt64/pv-runtime/steam-runtime-steamrt/bin/steam-runtime-launch-client 2>/dev/null | head -1 || true)"
GAME_PROTON="$(ps -eo args | grep -m1 '^python3 .*/proton waitforexitandrun' | sed -e 's/^python3 //' -e 's#/proton waitforexitandrun.*##' || true)"
if [ -n "$LAUNCH_CLIENT" ] && [ -x "$GAME_PROTON/proton" ] && pgrep -f 'forzahorizon6.exe' >/dev/null; then
  echo "Joining running game container: $GAME_PROTON"
  CP="$(ls -d "$STEAM"/steamapps/compatdata/"$APPID" 2>/dev/null | head -1)"
  [ -z "$CP" ] && for lib in "${LIBS[@]}"; do [ -d "$lib/steamapps/compatdata/$APPID" ] && CP="$lib/steamapps/compatdata/$APPID"; done
  exec "$LAUNCH_CLIENT" --bus-name="com.steampowered.App$APPID" -- \
    env STEAM_COMPAT_DATA_PATH="$CP" STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAM" SteamAppId="$APPID" \
    "$GAME_PROTON/proton" run "$EXE"
fi
echo "Could not join the running game container (is the game running? launch-client found: ${LAUNCH_CLIENT:-no}). Falling back; the trainer may not see the game."

# 1) protontricks (easiest, works on SteamOS Desktop Mode)
if command -v protontricks-launch >/dev/null; then
  exec protontricks-launch --appid "$APPID" "$EXE"
elif flatpak list 2>/dev/null | grep -q com.github.Matoking.protontricks; then
  exec flatpak run --command=protontricks-launch com.github.Matoking.protontricks --appid "$APPID" "$EXE"
fi

# 2) plain Proton fallback: join the game's existing prefix / wineserver
COMPAT=""
for lib in "$STEAM" "${LIBS[@]:-}"; do
  [ -d "$lib/steamapps/compatdata/$APPID" ] && { COMPAT="$lib/steamapps/compatdata/$APPID"; break; }
done
[ -n "$COMPAT" ] || { echo "No Proton prefix for AppID $APPID. Launch the game once first."; exit 1; }
PNAME="$(awk 'NR==1{print $2}' "$COMPAT/version" 2>/dev/null || true)"
PROTON=""
for d in "$STEAM/steamapps/common/$PNAME" "$STEAM/compatibilitytools.d/$PNAME" "$STEAM/steamapps/common/Proton - Experimental" "$STEAM"/steamapps/common/Proton*; do
  [ -x "$d/proton" ] && { PROTON="$d"; break; }
done
[ -n "$PROTON" ] || { echo "Proton not found. Install protontricks (Discover store) and rerun."; exit 1; }
export STEAM_COMPAT_DATA_PATH="$COMPAT" STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAM"
exec "$PROTON/proton" run "$EXE"
