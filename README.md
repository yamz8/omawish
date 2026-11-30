# Omawish

A bar widget for things you want in Omarchy.

```bash
omarchy plugin add https://github.com/yamz8/omawish --enable
```

Write a wish in the panel. Send it now, or schedule the send. Either way it is handed to your default coding agent the same way a crash notification hands a diagnosis over: the agent reads `SKILL.md`, searches for an existing suggestion, shows you the draft, and files it as a GitHub Discussion only after you agree. A scheduled send waits until that time, including after a restart.

Wishes live in `~/.local/state/omarchy/omawish/wishes.json`. The `omawish` script in this folder is the only thing that should write that file.
