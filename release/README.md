# Package a Windows x64 release

The portable ZIP includes Dahl, its runtime, and the pinned LLVM 20.1.2 C API DLL. The compiler calls the DLL directly, links PE executables, and creates archives in the compiler process. The launcher reads the active version from `.dahl/active.txt`. Its location under `bin` stays the same between updates.

If Windows marks the downloaded ZIP, use `Unblock-File .\dahl-windows-x64.zip` before extracting it. If PowerShell blocks local scripts, `Set-ExecutionPolicy -Scope Process RemoteSigned` permits them in the current window where local policy allows it.

From the source checkout, package the compiler and runtime in `bin`. For the first pack, supply `-LLVMDirectory` with `bin\LLVM-C.dll` and `LICENSE.TXT`. Extract the DLL from the [official LLVM 20.1.2 Windows x64 package](https://github.com/llvm/llvm-project/releases/tag/llvmorg-20.1.2) and use the [license from the same tag](https://github.com/llvm/llvm-project/blob/llvmorg-20.1.2/llvm/LICENSE.TXT). The packager checks both pinned SHA-256 hashes. Later packs reuse the ZIP in `build\release-cache` and can omit `-LLVMDirectory`. Change the toolchain revision when its contents change.

```powershell
.\release\package-windows.ps1 -Version 0.31.0 -OutputDir build\v0.31.0 -LLVMDirectory C:\toolchains\llvm-20.1.2
.\release\test-windows.ps1 -ReleaseDir build\v0.31.0
```

Attach all six files to each GitHub Release, using a tag of the form `vMAJOR.MINOR.PATCH`. The first two version components can track the language draft, with the last component incremented for release fixes.

| Asset | Purpose |
| --- | --- |
| `dahl-windows-x64.zip` and its `.sha256` | Complete portable installation |
| `dahl-update-windows-x64.zip` and its `.sha256` | Compiler, runtime, and versioned PowerShell scripts |
| `dahl-toolchain-<id>-windows-x64.zip` and its `.sha256` | Toolchain for installations without this ID cached |

[GitHub's linking-to-releases documentation](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases) describes the stable latest-release download link. The updater resolves the latest published release once and downloads matching assets from its tag.

Use the GitHub CLI to publish the release after pushing `dev`.

```powershell
$assets = (Get-ChildItem .\build\v0.31.0 -File -Filter 'dahl-*').FullName
gh release create v0.31.0 --target dev --title "Dahl 0.31.0" --generate-notes @assets
```

## Migrate from Dahl 0.30

1. Download `dahl-windows-x64.zip` and `dahl-windows-x64.zip.sha256` from the new release. Compare the output of `Get-FileHash .\dahl-windows-x64.zip -Algorithm SHA256` to the checksum file before extracting.
2. Extract the ZIP to a separate folder and open PowerShell there. Run the new updater with the path of your existing installation.

   ```powershell
   .\updatedahl.ps1 -InstallRoot 'C:\path\to\existing\Dahl'
   ```

3. From the existing installation, run `.\bin\dahl.ps1 --version` and build a sample. The updater keeps your projects and `PATH` entry in place. Run `.\updatedahl.ps1` there for later releases.
4. After verifying the upgrade, you can remove the unused directories for older versions under `.dahl\versions` and the old `zig-*` cache under `.dahl\toolchains`. Keep the version named in `.dahl\active.txt` and the LLVM toolchain used by that version. Keep older versions and their toolchains if you want the option to roll back.
