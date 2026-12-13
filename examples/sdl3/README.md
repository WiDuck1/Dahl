# Dahl and SDL3 on Windows x64

The sprite example opens a 640×360 window, polls input, and draws a generated texture. Use the left and right arrow keys or A and D to move. Close the window to quit. The game updates at 60 simulation steps per second and caps catch-up work at five steps per frame.

Use [SDL 3.4.4](https://github.com/libsdl-org/SDL/releases/tag/release-3.4.4). In the Visual C development ZIP, extract `SDL3-3.4.4/lib/x64/SDL3.dll` and `SDL3-3.4.4/LICENSE.txt`. The Windows x64 DLL used for conformance has SHA-256 `132e7f953951944f7628861227ecaea8c37a5a484f004c2072b7f3a1c343fa73`.

Run these commands from the extracted portable Dahl installation. Put `SDL3.dll` in that directory, beside the resulting `sprite.exe`. Keep the SDL license when distributing the game.

```powershell
.\bin\dahl.ps1 build examples\sdl3 --target sprite -o sprite.exe
.\sprite.exe
```

The game executable, SDL DLL, and SDL license form the runnable application directory. The compiler and its LLVM library are needed to build the program. Normal Dahl builds and the headless target use no SDL DLL.

```powershell
.\bin\dahl.ps1 build examples\sdl3\headless -o headless.exe
.\headless.exe
```

The `smoke` target opens, draws, and closes two sessions and checks that a duplicate session is rejected. The `files` target exercises a file round trip in the working directory. Run it in a scratch directory. The `media` target queues audio and checks for a controller. The SDL dummy video and audio drivers allow noninteractive runs.

The `sdl/game.dahl` wrapper owns the video session, window, renderer, and texture. `loadSprite` replaces the sprite with a BMP after a successful load. The library also includes UTF-8 path handling and bounded file reads, queued stereo PCM and WAV playback at 48 kHz, and first-controller polling. Raw calls stay inside the binding. Controller polling returns no state when an open controller disconnects.
