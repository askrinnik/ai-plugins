# Lists of a snapshot

Write every list in the language of `software-inventory.json` (`language`). Keep the file names in English. Use
Markdown tables. Link the lists to each other with relative links.

## Sources in raw\

| File | Use it for |
|---|---|
| `registry.csv` | Installed programs. Show rows where `SystemComponent` and `HasParent` are `False`. `InstallLocation`, `DisplayIcon` and `UninstallString` show where the program lives |
| `appx.csv` | Store apps: rows with `SignatureKind` = `Store` |
| `winget-export.json` | Packages that winget can reinstall, with IDs |
| `winget-export.log` | Programs that winget cannot match to a package ("not available from any source"): they need a manual install or a hand-checked ID |
| `winget-list.csv` | Name to ID mapping, also for programs outside winget (`ARP\...`, `MSIX\...`) |
| `shortcuts.csv` | Desktop and Start Menu shortcuts: which programs the user starts, and portable programs |
| `portable-folders.csv` | Folders in the portable folders: main executable, size, uninstaller |
| `vscode-extensions.txt`, `vs-*.vsconfig`, `vs-extensions.csv` | VS Code and Visual Studio |
| `browser-extensions.csv` | Browser extensions per profile |
| `dev-tools.json`, `dev-tools.txt` | npm, Python (uv, pipx, pip --user), .NET SDKs, runtimes and tools, Rust, WSL |

To find a winget ID for a program that is not in `winget-export.json`, run `winget search "<name>"` and confirm with
`winget show --id <id> --exact`.

## README.md (main list)

1. **Title and source:** date of the snapshot; `raw\` is not in git.
2. **Restore order** as a short text diagram and numbered steps: Windows and drivers (computer maker's tool) →
   cloud storage sign-in → `winget import -i .\install-winget.json --accept-package-agreements` → manual
   installs → portable programs → development environment → browsers.
3. **Mark legend:** "yes" (install at once), "when needed", "?" (decide before the reinstall).
4. **Through winget:** one table per category with the columns *Program*, *winget ID*, *Needed*. Categories:
   utilities and system; communication and remote access; office, notes and learning; media; development; hardware
   and hobby; games. Leave out empty categories. Every ID in a table is in `install-winget.json` and the other way
   round.
5. **Manual installation:** programs without a usable winget package, and the excluded packages that need a special
   install (Visual Studio with its `.vsconfig`, WSL, a large server). Columns: *Program*, *How to install*,
   *Needed*. Name the vendor site in words; give a command when there is one.
6. **Games:** games of game launchers (Steam, Epic, and others) as one line per launcher; they come back from the
   launcher library.
7. **Do not install by hand:** drivers and vendor tools, runtimes and libraries, Windows built-ins. One line per
   group, names only.

## portable.md

1. **Where they live:** the portable folders from the settings, total size, the largest folders.
2. **Warning:** the portable folders come back only as a whole copy. Copy them before a reinstall (to another disk,
   to cloud storage or to the new computer) and put them back to the same paths. Do not look for other copies or
   distributions of the programs: the inventory does not rely on them.
3. **Table:** *Folder*, *Program*, *Desktop shortcut*, *winget alternative*.
4. **Installed into a portable folder:** programs with an uninstaller (`HasUninstaller`) or a registry entry that
   points into a portable folder. They come back with the folder, but without Start Menu entries and file
   associations. Give the installer in the folder or the winget ID as a fallback.
5. **How to restore:** copy the folders back to the same paths, restore PATH entries and autostart entries
   (`HKCU\...\Run`, `shell:startup`).

## development.md

Sections, each only when the computer has it: restore order as a text diagram; WSL (version, distributions; Docker
Desktop makes `docker-desktop` itself); Visual Studio (version, workloads in words, the `.vsconfig` file and the
`winget install ... --override "--passive --config <file>"` command, extensions); SQL Server Management Studio;
VS Code (`vscode-extensions.txt`, a one-line install command, the main groups in words; Settings Sync restores them
too); Node.js (version, one `npm install -g` command); Python (uv versions, `uv python install`, uv tools, pipx,
pip --user); .NET (SDKs, runtimes that projects need, one `dotnet tool install -g` line per tool; NuGet packages
restore per project, only private feeds in `%APPDATA%\NuGet\NuGet.Config` need a copy); Rust (toolchains, targets,
`cargo install` tools); cloud CLIs (sign in again after the install; credentials are not listed).

## browsers.md

Per browser and profile: a table *Extension*, *Purpose*. Browser sync restores extensions after sign-in, so say so.
Then the installed web apps (Chrome shortcuts with `--app-id`): reinstall from the site. Leave out crypto wallets.

## changes.md

The script writes it on every run. Do not edit it by hand: it is the record of what the run found.

## Private data

The lists may go to a public repository.

- No user names, machine names, e-mail addresses or personal folder structures. Use `%USERPROFILE%`, `%OneDrive%`,
  `%APPDATA%`, or describe the place in words.
- No shortcuts to personal documents and folders. Say only that the desktop comes back with the cloud storage when
  it is synchronized.
- No crypto wallets, keys, licenses, tokens or passwords.
- Names of banks, employers and VPNs of an employer: ask the user before you list them.
