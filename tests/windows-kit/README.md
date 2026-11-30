# windows-kit tests

Developer tests of the `software-inventory` scripts. They are outside `plugins/`, so they are not installed with
the plugin.

| Command | What it checks | Data |
|---|---|---|
| `pwsh -NoProfile -File tests/windows-kit/Test-WindowsKit.ps1` | `Initialize-Inventory.ps1` and `Update-Snapshot.ps1`: settings, rules, the `install-winget.json` draft (exclusions, portable programs, undetected packages, reruns) and every section of `changes.md` | Fictional raw data in `materials/` |
| `pwsh -NoProfile -File tests/windows-kit/Test-WindowsKit.ps1 -Live` | The above, and `Collect-Inventory.ps1` on this computer: every raw file exists and parses, `Update-Snapshot.ps1` runs on the result | This computer, read-only, written to `%TEMP%\windows-kit-tests\` and deleted |

The tests start no model session. Run them after a change of a script or of `defaults/winget-exclude.txt`.

## Materials

`materials/` holds two fictional snapshots in the format that `Collect-Inventory.ps1` writes:

- `snapshot-1/`: raw data of a first snapshot and the lists that a user kept after it (`README.md`, `portable.md`,
  `install-winget.json`, an old `changes.md` that must not be copied).
- `snapshot-2/raw/`: a later snapshot. Delta Player is removed; Epsilon CLI, a portable NewTool (found by a cut winget
  name and a desktop shortcut), a Store app, a VS Code extension, a Visual Studio workload, a browser extension, an
  npm package and a WSL distribution are added; several programs and extensions are updated.

A new case: add the data to a snapshot (or add a `snapshot-3/`), then add `Assert-Case` lines to
`Snapshot.Cases.ps1`. Use fictional names (Contoso, Fabrikam, Northwind) and fictional paths (`C:\Tools`).
