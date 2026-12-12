---
name: wezterm
description: >-
  Send text or commands to another WezTerm pane with `wezterm cli send-text`,
  including how to find the target pane id with `wezterm cli list`. Use when
  asked to type into, run a command in, or hand input to another WezTerm
  pane/tab/window (e.g. another shell, editor, REPL, or AI agent session).
---

# WezTerm: Sending Text to a Pane

Use `wezterm cli` to send text to another pane as if it were pasted or typed.
Only two subcommands are needed: `list` to find the target, `send-text` to send.

## 1. Find the Target Pane

```sh
wezterm cli list --format json
```

Each entry has `window_id`, `tab_id`, `pane_id`, `workspace`, `title`,
`tab_title`, `window_title`, `cwd`, `is_active`, and `tty_name`.
Pick the target by `title` / `cwd` / `tab_title`, e.g. with `jq`:

```sh
# Compact overview
wezterm cli list --format json \
  | jq -r '.[] | [.pane_id, .tab_id, .title, .cwd] | @tsv'

# Pane id whose title contains "vim"
wezterm cli list --format json \
  | jq -r '.[] | select(.title | test("vim"; "i")) | .pane_id'
```

- The current pane's id is in `$WEZTERM_PANE`. Exclude it unless the user
  explicitly wants to send to the current pane; `send-text` without
  `--pane-id` targets the current pane.
- If more than one pane matches, or none does, ask the user instead of guessing.

## 2. Send Text

```text
wezterm cli send-text [--pane-id <PANE_ID>] [--no-paste] [TEXT]
```

- `TEXT` omitted: reads from stdin.
- Default: sent as a paste (bracketed paste if the pane enabled it).
- `--no-paste`: sent as raw key input instead of a paste.

### Insert text without executing

```sh
wezterm cli send-text --pane-id 42 'echo hello'
```

### Run a command (text + Enter)

A newline inside a bracketed paste usually does **not** submit the line in
shells, REPLs, and TUIs. Send the text, then send Enter (`\r`) separately with
`--no-paste`:

```sh
wezterm cli send-text --pane-id 42 'echo hello'
printf '\r' | wezterm cli send-text --pane-id 42 --no-paste
```

For a plain shell, a single raw send also works:

```sh
printf 'echo hello\r' | wezterm cli send-text --pane-id 42 --no-paste
```

### Multi-line text

Pipe it through stdin so quoting and trailing newlines are preserved
(`$(...)` strips trailing newlines):

```sh
cat <<'EOF' | wezterm cli send-text --pane-id 42
line 1
line 2
EOF
```

### Control keys

Send control characters with `--no-paste`:

| Key    | Bytes    |
| ------ | -------- |
| Enter  | `\r`     |
| Ctrl-C | `\x03`   |
| Ctrl-D | `\x04`   |
| Esc    | `\x1b`   |

```sh
printf '\x03' | wezterm cli send-text --pane-id 42 --no-paste
```

## 3. Cautions

- Text sent to a pane is executed with that pane's privileges. Confirm the
  target pane and the content with the user before sending destructive or
  irreversible commands.
- Check what is running in the target (`title`) before sending: the same text
  means different things to a shell, `vim`, or a REPL.
- If `wezterm cli` cannot find the GUI (e.g. it was started with
  `--class NAME`), pass the same `--class NAME` to `wezterm cli`.
