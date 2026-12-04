# Package a Windows x64 release

The portable ZIP includes Dahl, its runtime, and the Zig executable for LLVM code generation. Dahl links PE executables and creates archives in the compiler process. The launcher reads the active version from `.dahl/active.txt`. Its location under `bin` stays the same between updates.

If Windows marks the downloaded ZIP, use `Unblock-File .\dahl-windows-x64.zip` before extracting it. If PowerShell blocks local scripts, `Set-ExecutionPolicy -Scope Process RemoteSigned` permits them in the current window where local policy allows it.

From the source checkout, package the compiler and runtime in `bin` for a release such as `v0.29.0`.

```powershell
.\release\package-windows.ps1 -Version 0.29.0 -OutputDir build\v0.29.0
.\release\test-windows.ps1 -ReleaseDir build\v0.29.0
```

The first pack downloads the pinned Zig ZIP from Zig and verifies its SHA-256. Later packs reuse the toolchain ZIP from `build\release-cache`. Increase the toolchain revision when changing the contents of the bundled toolchain. `-ZigDirectory` accepts a trusted, already extracted copy of the pinned Zig version for offline builds. The separate toolchain asset preserves the two import archives checked by the 0.26 updater so existing installations can upgrade. The native linker generates its import table from declarations built into Dahl.

Attach all six files to each GitHub Release, using a tag of the form `vMAJOR.MINOR.PATCH`. The first two version components can track the language draft, with the last component incremented for release fixes.

| Asset | Purpose |
| --- | --- |
| `dahl-windows-x64.zip` and its `.sha256` | Complete portable installation |
| `dahl-update-windows-x64.zip` and its `.sha256` | Compiler, runtime, and versioned PowerShell scripts |
| `dahl-toolchain-<id>-windows-x64.zip` and its `.sha256` | Toolchain for installations without this ID cached |

[GitHub's linking-to-releases documentation](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases) describes the stable latest-release download link. The updater resolves the latest published release once and downloads matching assets from its tag.

Use the GitHub CLI to publish the release after pushing `dev`.

```powershell
$assets = (Get-ChildItem .\build\v0.29.0 -File -Filter 'dahl-*').FullName
gh release create v0.29.0 --target dev --title "Dahl 0.29.0" --generate-notes @assets
```
