# windows-kit

Tools for a Windows workstation. Claude Code only.

| Skill | What it does |
|---|---|
| `software-inventory` | Lists the software of the computer so that you can restore your environment after a Windows reinstall |

## software-inventory

The skill keeps dated snapshots in an inventory folder that you choose. Each snapshot has:

- `README.md`: the programs by category, the winget ID of each, and the restore order;
- `install-winget.json`: one `winget import` installs the programs that winget knows;
- `portable.md`: portable programs (copied, not installed) and what to back up before a reinstall;
- `development.md`: Visual Studio workloads, VS Code extensions, npm, Python, .NET, Rust and WSL;
- `browsers.md`: browser extensions and installed web apps;
- `changes.md`: what appeared and disappeared since the previous snapshot.

Usage:

| Command | What happens |
|---|---|
| `/windows-kit:software-inventory init` | Claude asks for the inventory folder, the language of the lists and the folders of your portable programs, and creates the settings |
| `/windows-kit:software-inventory collect` | A script collects the data (one to three minutes, read-only, no admin rights); Claude shows what is new and updates the lists with you |

Your decisions are kept in the inventory folder and apply to every next snapshot: `rules\winget-exclude.txt` (packages
that never go into the winget list), `rules\winget-undetected.txt` (packages that you added by hand) and
`rules\notes.md`.

Each snapshot has a `raw\` folder with the collected data. It holds your user name and private paths. The inventory
`.gitignore` keeps it out of git.

## Requirements

- Windows 10 or 11 with PowerShell 7 (`pwsh`).
- `winget` (App Installer). Without it the skill lists the programs but cannot draft `install-winget.json`.
- Optional: `code`, `npm`, `uv`, `dotnet`, `rustup`, `wsl` on PATH. A missing tool is skipped.

## Install, update, remove

| Task | Command |
|---|---|
| Install | `claude plugin install windows-kit@ai-plugins`, then start a new session |
| Update | `claude plugin uninstall windows-kit@ai-plugins`, then `claude plugin install windows-kit@ai-plugins`, then start a new session |
| Remove | `claude plugin uninstall windows-kit@ai-plugins`. Your inventory folder stays |

## Troubleshooting

| Problem | Fix |
|---|---|
| `pwsh` is not found | Install PowerShell 7: `winget install Microsoft.PowerShell` |
| The scripts do not start: execution policy | The skill runs them with `pwsh -NoProfile -File`. If your policy blocks local scripts, run `Unblock-File` on the plugin's `scripts` folder |
| A package that you installed by hand is reported as missing | winget cannot match it. Add its ID to `rules\winget-undetected.txt` |
| A package keeps coming back to `install-winget.json` | Add its ID to `rules\winget-exclude.txt` |
| A portable program is listed in `install-winget.json` | Its folder is not in `portableDirs`. Run `init` again and add the folder |
