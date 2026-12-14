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

Write a wish in the panel. Send it now, or schedule the send. Either way it is handed to your default coding agent the same way a crash notification hands a diagnosis over: the agent reads `SKILL.md`, searches for an existing suggestion, shows you the draft, and files it as a GitHub Discussion only after you agree. A scheduled send waits until that time, including after a restart. When the time comes, the agent picker opens on your screen whether or not you are at the computer, and nothing is posted until you approve the draft.

Keys in the panel: Enter adds what you typed, and ↓ moves to the list. On a wish, Enter sends it now, S schedules it, and Delete or X removes it. Tab moves to the next panel on the bar, and Esc closes.

The plugin itself depends only on what Omarchy already ships: `jq`, `python3`, `systemd-run`, and `omarchy-agent`. Keeping the list in a repo also needs `git`. Filing a suggestion, and syncing the list to GitHub, need `gh` signed in to GitHub. It does not install packages or change other configuration.

Keeping the list in its own repo is optional and off until you ask. In the panel, **Keep this list in a repo** makes a local git repo. **Sync to GitHub** asks first, then creates a public `<username>-omawish-list` repo on that account and keeps the list in step across machines. If that repo already exists it is used as it is: a private one stays private. A wish removed on one machine stays removed after a sync. If git has no name and email set, commits to the list use `Omawish <omawish@localhost>`. **Stop syncing** leaves the git history where it is and stops new commits. Wish text is stored as file content, never put into a shell command.

The panel follows Omarchy's language setting. It ships English, German, Spanish, French, Brazilian Portuguese and Arabic; other languages fall back to English. Add one by copying `i18n/en.json` to `i18n/<code>.json`, with codes as in Omarchy's `default/i18n/locales.json`.

Run the tests with `bash test/file-wish-test.sh`, `bash test/repo-test.sh` and `node test/wishes-test.js`.

License: MIT. See `LICENSE`.
