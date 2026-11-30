# Omawish

A bar widget for things you want in Omarchy.

```bash
omarchy plugin add https://github.com/yamz8/omawish --enable
```

Remove it with:

```bash
omarchy plugin remove yamz8.omawish
```

That takes it off the bar and deletes the checkout. Your wishes stay in `~/.local/state/omarchy/omawish/wishes.json`. Delete that file yourself if you want them gone too. A scheduled send also leaves a user timer named `omawish-send-<id>`. Removing the plugin does not cancel one that is already waiting. List them with `systemctl --user list-timers 'omawish-send-*'` and stop a timer with `systemctl --user stop omawish-send-<id>.timer`.

Write a wish in the panel. Send it now, or schedule the send. Either way it is handed to your default coding agent the same way a crash notification hands a diagnosis over: the agent reads `SKILL.md`, searches for an existing suggestion, shows you the draft, and files it as a GitHub Discussion only after you agree. A scheduled send waits until that time, including after a restart.

The plugin itself depends only on what Omarchy already ships: `jq`, `python3`, `systemd-run`, and `omarchy-agent`. Filing a suggestion needs `gh` signed in to GitHub. It does not install packages or change other configuration.

License: MIT. See `LICENSE`.
