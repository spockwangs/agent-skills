# Feature Map Format

`<skills>/verify-<app>/features/` contains one `README.md` index and one markdown file per user-facing feature. Keep implementation details out of the map — record only user paths, stable handles, required state, exact commands, and observable proof.

## `features/README.md` structure

Include these sections:

- **Baseline preconditions**: URL/binary, isolated data dir or env vars, seed data, doctor check, and isolation rule (never drive an instance not started by this run).
- **Driving conventions**: baseline reset rule, selector/handle preference (ARIA roles/names, prompts, JSON flags), literal command convention, and fixture cleanup rule (never delete proof artifacts).
- **Proof and skip reporting**: required artifacts per surface (e.g. ARIA snapshot + screenshot with app identity for UI; command, stdout, stderr, exit code for CLI; second read-only view for mutations), artifact labeling, and unreachable-path reporting (attempted command + unmet precondition; never report a skipped entry point as verified via another path).
- **Feature entry contract**: rules for feature files (below).
- **Features**: bullet index linking each `./<feature>.md` with a one-line scope summary.

## Feature file contract

Each feature file starts with an H1 title and one paragraph describing the user-visible behavior, followed by **exactly four H2 sections in this order**:

1. `Sub-features` — short IDs with one line per behavior.
2. `How to get to it (user POV)` — every user entry point.
3. `Driving it with <harness>` — starts with `Preconditions:`, then labeled bullets pairing each user action with an exact command and observable result, ending with `**Proof.**`.
4. `Gotchas` — traps, focus/timing quirks, or missing preconditions that waste or invalidate runs.

## Example feature file (`features/create-note.md`)

```markdown
# Create a note

Create note lets a user save a titled note from the browser or CLI, cancel an unfinished draft, and confirm the saved note from a second user-facing view.

## Sub-features

- `create-open` opens a blank editor from each browser entry point.
- `create-save` persists a title and body.
- `create-cancel` discards an unfinished browser draft.
- `create-cli` creates the same note shape from the terminal.

## How to get to it (user POV)

- Choose the `New note` button in the browser toolbar.
- Press `n` in the browser while focus is outside an editable field.
- Run `notes create --title <title> --body <body>` in a terminal.

## Driving it with control-notes

Preconditions:

- Notes is healthy at `http://127.0.0.1:4173`.
- No note is titled `Release checklist`.
- `control-notes doctor` reports the expected URL and disposable data directory.

- **Open editor.** Choose `New note`. Run `control-notes browser click --role button --name "New note"`. A form named `Note editor` appears with focus in the `Title` textbox.
- **Enter content.** Type the title and body. Run `control-notes browser fill --role textbox --name "Title" --value "Release checklist"` and `control-notes browser fill --role textbox --name "Body" --value "Tag and publish"`. The `Save note` button becomes enabled.
- **Save note.** Choose `Save note`. Run `control-notes browser click --role button --name "Save note"`. A status named `Note saved` appears and the heading reads `Release checklist`.
- **Confirm persistence.** Return to the note list and reopen the note. Run `control-notes browser click --role link --name "All notes"` and `control-notes browser click --role link --name "Release checklist"`. The editor shows both saved values.
- **Cancel draft.** Open a new note, enter `Discard me`, and choose `Cancel`. Run `control-notes browser click --role button --name "New note"`, `control-notes browser fill --role textbox --name "Title" --value "Discard me"`, and `control-notes browser click --role button --name "Cancel"`. The note list returns and has no `Discard me` link.
- **CLI entry.** Create a second note. Run `control-notes cli -- notes create --title "CLI note" --body "Created from terminal" --format json`. Exit code `0` and stdout contain the new note ID and title.
- **Proof.** Reopen both saved notes from `All notes`. Run `control-notes browser snapshot --aria --path artifacts/create-note/list.aria.txt` and `control-notes browser screenshot --path artifacts/create-note/list.png`. The artifacts show `Release checklist` and `CLI note`.

## Gotchas

- Pressing `n` while a textbox has focus types the character instead of opening a new editor.
- Titles are trimmed on save. Assert the rendered title, not the draft input value.
- A save status alone is insufficient proof. Reopen the note from the list.
- Remove `Release checklist` and `CLI note` during fixture cleanup, but retain their proof artifacts.
```
