# Steam Deck / SteamOS (Wine / Proton)

The trainer is a normal Windows `.exe`. It only works if it runs **inside the same Proton prefix as Forza Horizon 6**, otherwise it can't see the game process.

## Recommended: start together with the game (Steam launch option)
`protontricks-launch` / `proton run` from outside start a *separate* container + wineserver, so the trainer cannot see the game. Start it from inside the game's own session instead:

1. Extract the zip, e.g. to `~/Downloads/FH6AllInOneTrainer-v8.7.0-win-steamos/`.
2. `chmod +x ~/Downloads/FH6AllInOneTrainer-v8.7.0-win-steamos/steamos/launch-with-game.sh`
3. Steam -> Forza Horizon 6 -> Properties -> Launch Options:
   `~/Downloads/FH6AllInOneTrainer-v8.7.0-win-steamos/steamos/launch-with-game.sh %command%`
   (use the absolute path, e.g. `/home/deck/Downloads/...`)
4. Start the game. The trainer window appears after ~40 s (`FH6_TRAINER_DELAY` to change). Works in Gaming Mode too.
5. Log of the launcher: `~/fh6-trainer-launch.log`, trainer log: `trainer.log` next to the exe.

## Alternative (Desktop Mode, may not see the game)
1. Install **ProtonTricks** from the Discover store (optional but recommended).
2. Extract the release zip somewhere, e.g. `~/Downloads/FH6Trainer/`.
3. Start Forza Horizon 6 from Steam, load fully into the world (offline mode).
4. Switch to Desktop Mode, open a terminal in the extracted folder and run:
   ```bash
   chmod +x steamos/run-trainer.sh
   ./steamos/run-trainer.sh
   ```
   The script auto-detects the game's Proton prefix and starts the trainer in it.

## Gaming Mode
Add `FH6AllInOneTrainer.exe` as a non-Steam game is *not* enough (separate prefix). Instead run the script from Desktop Mode while the game runs, or add `run-trainer.sh` as non-Steam game and start it after the game.

## Notes
- Offline mode only. Don't alt-tab away from the game for long (PlayFab protection).
- If the UI is black/blank, run the script with `PROTON_USE_WINED3D=1 ./steamos/run-trainer.sh`.
- If the trainer says "game not found", the prefix is wrong: pass the AppID manually: `./steamos/run-trainer.sh ../FH6AllInOneTrainer.exe <appid>`.
- Not tested on every Proton version; Proton 9+/GE recommended. Please report issues.
