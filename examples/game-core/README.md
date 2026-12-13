# Dahl game data and math examples

This reusable bundle demonstrates growable buffers of copyable values, small insertion-ordered maps, basic 2D affine transforms, and a fixed-capacity entity registry whose generations invalidate removed IDs. The map uses a linear search, which is suitable for small tables. Buffers allocate a replacement before changing the original, and entity slots are retired if their generation wraps.

```powershell
.\bin\dahl.ps1 build examples\game-core --target checks -o checks.exe
.\checks.exe
```

The fixtures cover buffer growth, map replacement, entity slot reuse, stale IDs, and vector math. These examples use ordinary Dahl types and contain no native imports.
