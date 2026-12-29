# agentstack command help files

Terminal help for the `agentstack` CLI. Each `.txt` file is shown by `agentstack <topic> help`
(or `agentstack help <topic>`). Edit these files to change what users see in the shell.

Structure and naming rules: [docs/cli-help.md](../cli-help.md).

## Files

- **agentstack.txt** -- main menu (direct subcommands only)
- **agentstack-sync.txt** -- local-sync handoff
- **agentstack-sync-all.txt** -- align all session clones behind canonical
- **agentstack-new.txt** -- create the shared clone and session branches
- **agentstack-adopt.txt** -- make an agent-created worktree agentstack-aware
- **agentstack-discover.txt** -- list agent worktrees + adopt status
- **agentstack-list.txt** -- list session worktrees
- **agentstack-status.txt** -- ahead/behind report
- **agentstack-info.txt** -- plain-language session summary by index
- **agentstack-drop.txt** -- collapse to one clone, archive by index, or copy work upstream
- **agentstack-up.txt** -- handoff + push origin main
- **agentstack-up-trim.txt** -- consolidate and prune stale clones
- **agentstack-publish.txt** -- publish agentstack and bump .agentstack in consumers

## Usage

```bash
agentstack help
agentstack sync help
agentstack help up trim
cat docs/help/agentstack-sync.txt
```

Workflow and policy (not duplicated here): [docs/agentstack.md](../agentstack.md).