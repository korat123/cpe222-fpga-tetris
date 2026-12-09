@echo off
rem run_bridge.bat - start the CHAOTETRIS bridge with the music, by double-click (#113).
rem Music is not in the repo: put two files in %USERPROFILE%\Music\CHAOTETRIS_MUSIC
rem   normal.mp3 = music during normal play,  chaos.mp3 = music during CHAOS
rem Other options are passed on, e.g.  run_bridge.bat --port COM5   or   run_bridge.bat --dry-run
setlocal
set "MUSIC_DIR=%USERPROFILE%\Music\CHAOTETRIS_MUSIC"
set "MUSIC_ARGS="
if exist "%MUSIC_DIR%\normal.mp3" (
  set MUSIC_ARGS=--music-normal "%MUSIC_DIR%\normal.mp3"
) else (
  echo [run_bridge] no "%MUSIC_DIR%\normal.mp3" - no music in normal play
)
if exist "%MUSIC_DIR%\chaos.mp3" (
  call set MUSIC_ARGS=%%MUSIC_ARGS%% --music-chaos "%MUSIC_DIR%\chaos.mp3"
) else (
  echo [run_bridge] no "%MUSIC_DIR%\chaos.mp3" - no music during CHAOS
)
py "%~dp0bridge.py" %MUSIC_ARGS% %*
if errorlevel 1 (
  echo [run_bridge] bridge stopped with an error, see above.
  pause
)
endlocal
