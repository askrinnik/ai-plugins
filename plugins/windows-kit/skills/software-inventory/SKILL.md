---
name: software-inventory
description: 'Take an inventory of the software on a Windows computer so that the environment can be restored after a Windows reinstall: installed programs with winget IDs, portable programs, VS Code, Visual Studio and browser extensions, npm, Python, .NET, Rust and WSL. "init" sets up an inventory folder (language, portable program folders); "collect" makes a dated snapshot, drafts install-winget.json and changes.md and updates the lists with the user. Use when the user asks to list the installed programs, to prepare for a Windows reinstall, to take or refresh a software inventory, or to see what was installed since the last inventory.'
argument-hint: 'init | collect'
---

# software-inventory

Makes and refreshes a software inventory of a Windows computer. The scripts collect data and draft files; you
and the user make the decisions: what to reinstall, what is portable, what stays out of the lists.

Scripts are in `${CLAUDE_SKILL_DIR}/scripts/`. Run them with `pwsh -NoProfile -File <script> <arguments>`. They read
the system, need no admin rights and write only inside the inventory folder.

## Inventory folder

```
<inventory>\
├── software-inventory.json      settings: language, portableDirs
├── README.md                    what the folder is, how to refresh it
├── rules\
│   ├── winget-exclude.txt       winget IDs of this computer that never go into install-winget.json
│   ├── winget-undetected.txt    winget IDs kept in install-winget.json although winget export misses them
│   └── notes.md                 other decisions of the user (optional)
├── .gitignore                   /*/raw/
└── <yyyy.MM.dd>\                one snapshot
    ├── README.md                main list by category, restore order
    ├── portable.md              portable programs
    ├── development.md           development environment
    ├── browsers.md              browser extensions and installed web apps
    ├── changes.md               what changed since the previous snapshot (written by the script)
    ├── install-winget.json      for "winget import"
    ├── vscode-extensions.txt    written by the script
    ├── <product>.vsconfig       written by the script
    └── raw\                     raw data, private: never commit, never quote paths from it in lists
```

The format and the rules of each list are in `${CLAUDE_SKILL_DIR}/references/lists.md`. Read it before you write or
change a list.

## Find the inventory folder

1. If the user names a folder, use it.
2. Else, if the current working directory or its subfolder `SoftwareInventory` has `software-inventory.json`, use
   that folder.
3. Else ask the user. Suggest `<working directory>\SoftwareInventory`.

## init

Sets up a new inventory folder or changes the settings of an existing one.

1. Find the inventory folder. If it has `software-inventory.json`, show the settings and ask what to change.
2. Ask the language of the lists. Suggest the language of the conversation. Use an ISO 639-1 code.
3. Find candidate portable folders: folders outside `Program Files`, `Windows`, `ProgramData` and `AppData` that the
   desktop and Start Menu shortcuts point to, and folders such as `C:\Programs`, `C:\Tools`, `C:\PortableApps`,
   `D:\Apps`. List the shortcut targets with:

   ```powershell
   $sh = New-Object -ComObject WScript.Shell
   foreach ($d in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('CommonDesktopDirectory')) {
     Get-ChildItem $d -Filter *.lnk | ForEach-Object { $sh.CreateShortcut($_.FullName).TargetPath } }
   ```

   Show the candidates and ask which ones hold portable programs. The answer may be "none".
4. Run `Initialize-Inventory.ps1 -InventoryDir <folder> -Language <code> -PortableDirs <folder1>,<folder2>`. It keeps
   existing rules files. Write a folder under the user profile or cloud storage with an environment variable
   (`%USERPROFILE%\...`, `%OneDrive%\...`), so that the settings carry no user name: the scripts expand it.
5. Write `<inventory>\README.md` in the chosen language: what the folder is, the folder tree above in short, how to
   refresh the inventory (run this skill with `collect`), and that `raw\` holds private data. Do not overwrite an
   existing README: change only the parts that are out of date.
6. If the inventory folder is inside a git repository, say that `.gitignore` keeps `raw\` out of git. Commit nothing.

## collect

Makes a snapshot for today. Run `init` first if the folder has no `software-inventory.json`.

1. **Collect.** Run `Collect-Inventory.ps1 -InventoryDir <folder>` in the background: it takes one to three
   minutes. A second run on the same day replaces `raw\` of that day.
2. **Prepare.** Run `Update-Snapshot.ps1 -InventoryDir <folder>`. It copies the lists of the previous snapshot (only
   the files that today's folder does not have yet), writes `vscode-extensions.txt` and the `.vsconfig` files,
   updates `install-winget.json` and writes `changes.md`.
3. **Read `changes.md`.** It is the work list of this run.
   - On the first snapshot every list is new: write `README.md`, `portable.md`, `development.md` and `browsers.md`
     from `raw\` by the rules in `references/lists.md`.
   - On a later snapshot change only what `changes.md` names. Keep the user's earlier decisions.
4. **Decide with the user.** Show in short:
   - the packages that the script added to `install-winget.json`;
   - the programs, portable folders and extensions that appeared or disappeared;
   - the packages in `install-winget.json` that winget export does not report.

   Ask about each group, not about each item: "keep all", "remove these", "mark these as not needed". Programs that
   the user did not decide on get the mark "?" in `README.md`.
5. **Record the decisions.**
   - A package that must never come back: add its ID to `rules\winget-exclude.txt` with a short comment, then run
     `Update-Snapshot.ps1` again: it removes the package from the list.
   - A package that the user adds by hand and winget export does not report: add it to `install-winget.json` and to
     `rules\winget-undetected.txt`. Check the ID first with `winget show --id <id> --exact`.
   - Any other lasting decision (for example "copy folder X before a reinstall"): add it to `rules\notes.md`.
6. **Update the lists** and fix the counts and links between them. Keep the lists free of private data (see
   `references/lists.md`).
7. **Report** in the language of the conversation: the snapshot folder, what changed, what the user still has to
   decide, and what to copy before a reinstall (the portable folders). Commit nothing unless the user asks.

## Rules

- Never install, remove or update software. Never change system settings. The scripts only read the system.
- Never copy text from `raw\` into a list when it holds a user name, a personal folder structure, an e-mail address
  or a machine name. Write `%USERPROFILE%`, `%OneDrive%` or describe the place in words.
- Leave out crypto wallets, password managers' vaults, keys, licenses and tokens. Mention a crypto wallet only in
  the chat, as a reminder to back up its recovery phrase.
- Do not run `winget import` or `winget install` for the user. Write the commands into the lists.
