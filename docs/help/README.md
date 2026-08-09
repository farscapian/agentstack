# ask command help files

Terminal help for the `ask` CLI. Each `.txt` file is shown by `ask <topic> help`
(or `ask help <topic>`). Edit these files to change what users see in the shell.

Structure and naming rules: [docs/cli-help.md](../cli-help.md).

## Files

- **ask.txt** -- main menu (direct subcommands only)
- **ask-sync.txt** -- local-sync handoff
- **ask-sync-all.txt** -- align all session clones behind canonical
- **ask-adopt.txt** -- make an agent-created worktree ask-aware
- **ask-discover.txt** -- list agent worktrees + adopt status
- **ask-list.txt** -- list session worktrees
- **ask-status.txt** -- ahead/behind report
- **ask-info.txt** -- plain-language session summary by index
- **ask-drop.txt** -- collapse to one clone, archive by index, or copy work upstream
- **ask-up.txt** -- handoff + push origin main
- **ask-up-trim.txt** -- consolidate and prune stale clones
- **ask-publish.txt** -- publish agentstack and bump .agentstack in consumers

## Usage

```bash
ask help
ask sync help
ask help up trim
cat docs/help/ask-sync.txt
```

Workflow and policy (not duplicated here): [docs/ask.md](../ask.md).