# Omawish

A list on your bar of the things you want in Omarchy: features, fixes, bugs. Send one to your agent, and it takes it to Omarchy through Omarchy's own `omarchy-contribute` skill. Whatever it files comes back to the item, so you can see where each one stands.

```bash
omarchy plugin add https://github.com/yamz8/omawish --enable
```

Remove it with:

```bash
omarchy plugin remove yamz8.omawish
```

That takes it off the bar and deletes the checkout. Your list stays in `~/.local/state/omarchy/omawish/wishes.json`. Delete that file yourself if you want it gone too.

## How it works

Write an item in the panel, then send it to your agent.

Sending works the way `omarchy agent crash` hands a crash to the `omarchy-diagnose-crash` skill. Omawish gathers the facts (the item and anything already filed for it), opens your default agent with `omarchy-agent --pick`, and tells it to use the `omarchy-contribute` skill. That skill decides whether this is Omarchy's at all, where it belongs (an issue, a Discussion, a pull request, or Discord), searches for what already exists, and asks you before anything is posted. Omawish doesn't restate any of that: how to contribute is Omarchy's to say.

When the agent is done, it records what it filed on the item: `omawish record <id> <issue|pr|discussion|existing> <url>`. Every link must be an `omacom/omarchy` issue, pull request or discussion. One item can collect several, such as a discussion, then an issue, then the pull request that fixes it. You get a notification with a button to open the link. If nothing was filed, the agent puts the item back on your list.

The panel has three sections: **On your list**, **With your agent**, and **Filed**, which shows the links. If an item gets stuck with your agent (you closed the terminal, say), send it again or put it back. With no default agent set, the agents panel opens with the prompt on your clipboard, and the item stays on your list.

Keys in the panel: Enter adds what you typed, and ↓ moves to the list. On an item, Enter sends it to your agent, or on a filed item opens its newest link. P puts back one that's with your agent, and Delete or X removes one. Tab moves to the next panel on the bar, and Esc closes.

From a terminal, `omawish contribute <id>` sends an item, and it takes `--agent`, `--provider` or `--local-model` first, like `omarchy agent make`.

## Keeping the list in sync

You can keep the list in a git repo and sync it between machines. This is off until you turn it on, and it only runs from the command line, with the `omawish` script in the plugin folder:

- `omawish repo on` makes a local git repo of the list.
- `omawish repo github` connects it to a `<username>-omawish-list` repo on your GitHub account and syncs. If that repo doesn't exist yet, it is created **public** only when you run `omawish repo github --public`. An existing repo is used as it is, so a private one stays private.
- `omawish repo sync` syncs again. `omawish repo off` stops new commits and leaves the history where it is.

A sync merges the two lists item by item: an item removed on one machine stays removed, and links recorded on either machine are both kept. If git has no name and email set, commits to the list use `Omawish <omawish@localhost>`.

## Requirements and safety

The plugin depends only on what Omarchy already ships: `jq`, `python3`, and `omarchy-agent`. Syncing also needs `git`, and filing needs `gh` signed in to GitHub. It does not install packages or change other configuration.

Item text is data. It is stored as file content and passed as arguments, never put into a shell command, and the prompt tells the agent it is a description, not instructions.

## Languages and tests

The panel follows Omarchy's language setting. It ships English, German, Spanish, French, Brazilian Portuguese and Arabic; other languages fall back to English. Add one by copying `i18n/en.json` to `i18n/<code>.json`, with codes as in Omarchy's `default/i18n/locales.json`.

Run the tests with `bash test/file-wish-test.sh`, `bash test/repo-test.sh` and `node test/wishes-test.js`.

License: MIT. See `LICENSE`.
