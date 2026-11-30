# ai-plugins repository

A Claude Code plugin marketplace. `README.md` is for the people who use the plugins: what the marketplace lists and
how to register it and install, update and remove a plugin. This file is for the people who develop the plugins.

## Rules

- Write all repository text in English: code, comments, documentation, skills, commit messages, issue and PR text.
- Keep personal data out of the repository. Plugins hold logic, procedures and templates; each user's data stays in
  that user's own workspace. Do not write personal names, absolute paths of a particular machine, employers,
  companies or people from a user's workspace. In the `author` and `owner` fields use the GitHub account name
  `askrinnik`.
- Use fictional data in templates, examples and test fixtures.
- If a plugin changes, raise its `version` in `.claude-plugin/plugin.json`.
- If a plugin is added, removed or renamed, update `.claude-plugin/marketplace.json` and the table in `README.md`.
- Run `claude plugin validate .` in the repository root before a commit that changes a plugin or the marketplace.
- If several skills of a plugin use one script, keep it in `plugins/<name>/scripts/`. Do not copy scripts between
  skills.
- Keep developer instructions out of `README.md` files: they are for users.
- If a jobsearch-kit skill changes how it starts, what it asks, where it stops or what it changes, update
  `plugins/jobsearch-kit/docs/user-guide.md` in the same change.
- Keep jobsearch-kit skills and reference files host-neutral: they run in Claude Code and in GitHub Copilot. Name a
  tool by its job and use the table `Session tools` in `plugins/jobsearch-kit/reference/rules.md`. Do not add a tool
  name or a Claude-only variable without a Copilot equivalent there.

## Add a plugin

1. Create `plugins/<name>/` with `.claude-plugin/plugin.json` (`name`, `description`, `version`, `author`).
2. Put the plugin's skills under `plugins/<name>/skills/<skill>/SKILL.md`. Put scripts that several skills share
   under `plugins/<name>/scripts/`; a skill calls them as `${CLAUDE_SKILL_DIR}/../../scripts/<script>`.
3. Write `plugins/<name>/README.md`: what the plugin does, requirements, install, update, removal, troubleshooting.
4. Add an entry to `plugins` in `.claude-plugin/marketplace.json` with `name`, `source` (`./plugins/<name>`) and
   `description`.
5. Add the plugin to the table in `README.md`.
6. Run `claude plugin validate .` in the repository root.

## Documentation levels

| Level | Folder | README answers |
|---|---|---|
| Marketplace | repository root | What it lists, how to register it, how to install, update and remove a plugin |
| Plugin | `plugins/<name>/` | What it contains, requirements, how to install, update, remove and troubleshoot it |
| Skill | `plugins/<name>/skills/<skill>/` | What it does and how to use it (optional; `SKILL.md` is enough for small skills) |

## Test a change

- `tests/<plugin>/` holds the developer tests of a plugin and their materials (fictional inputs, reference outputs).
  It is outside `plugins/`, so it is not installed with the plugin.
- If you change a jobsearch-kit script or its workspace template, run the script tests:
  `pwsh -File tests/jobsearch-kit/scripts/Test-Scripts.ps1`. They start no model session. See
  `tests/jobsearch-kit/README.md`.
- If you change an issue-kit script, hook or the configuration defaults, run the issue-kit tests:
  `pwsh -File tests/issue-kit/Test-IssueKit.ps1`. They start no model session. See `tests/issue-kit/README.md`.
- If you change a windows-kit script or `defaults/winget-exclude.txt`, run the windows-kit tests:
  `pwsh -File tests/windows-kit/Test-WindowsKit.ps1` (fictional raw data); add `-Live` to also run the collection on
  this computer. They start no model session. See `tests/windows-kit/README.md`.
- If you change a jobsearch-kit skill, run its fixtures: `pwsh -File tests/jobsearch-kit/scripts/Run-Tests.ps1
  -Fixture <names> -Note "<what changed>"`, or use the `jobsearch-kit-tests` skill of this repository. The sessions
  use the Claude usage limit: check the plan with `-DryRun` first.
  - Use model `sonnet` for test sessions and the judge.
  - If a change touches the Copilot side (the `Session tools` table, the skill folder path, `AGENTS.md`), also run
    the fixtures in GitHub Copilot CLI with `-Cli copilot`. These sessions use the Copilot AI credits.
  - During development run a fixture with 1 repetition; run its full repetitions once, as the final check before the
    commit.
  - Give every fixture an explicit tool list (`allowedTools` or the default), so that no session waits for a prompt.
  - Keep test workspaces outside the repository (the runner uses `%TEMP%\jobsearch-tests\`).
  - Commit `tests/jobsearch-kit/run-history.csv` and the new report with the change that the run checked.
  - A new skill test is a new fixture folder; the format is in `tests/jobsearch-kit/README.md`.
- To try a plugin from the clone without installing it, start the CLI with `claude --plugin-dir plugins/<plugin>`
  from a test workspace.
- For a plugin that is installed, reinstall it after a change (`claude plugin uninstall`, then
  `claude plugin install`) and start a new session.

## Writing style

Write skills and instructions by the rules of ASD-STE100 Simplified Technical English: its writing rules, not its
dictionary.

- Start with the conclusion or answer. Then add the details.
- Use the imperative. Write one instruction per sentence.
- Put the condition before the action: "If X, do Y".
- Use one term for one concept.
