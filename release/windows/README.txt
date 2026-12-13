Dahl for Windows x64

Open PowerShell in this folder. Build and run the included example:

    .\bin\dahl.ps1 build .\examples\hello.dahl -o .\hello.exe
    .\hello.exe

Run .\bin\dahl.ps1 --version to see the installed release.
Optionally add this folder's bin directory to your user PATH to use dahl
in any PowerShell session. If Windows marks the downloaded scripts, run
Unblock-File on the ZIP before extracting it.

Update this installation from the same folder:

    .\updatedahl.ps1

To migrate an existing Dahl 0.30 installation, verify this ZIP against its
release SHA-256 before extraction. Extract to a separate folder, then run
the updater from that folder with the existing installation path:

    .\updatedahl.ps1 -InstallRoot 'C:\path\to\existing\Dahl'

Run .\updatedahl.ps1 from the existing installation for later updates.

Keep the bin and .dahl directories with this installation.
For the graphical sprite example and its SDL3 DLL, see examples\sdl3\README.md.
Documentation: https://widuck1.github.io/Dahl/docs/
