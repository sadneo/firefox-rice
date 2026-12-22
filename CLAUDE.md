# firefox-rice

LibreWolf `userChrome.css` rice. The user describes what they want; Claude implements and verifies it visually.

Target: LibreWolf 161 with the **Nova** redesign (`browser.nova.enabled`, default on), the revamped sidebar (`sidebar.revamp=true`, launcher hidden) hosting **Sidebery**, tab strip hidden, **Flexoki Light** theme.

## Layout

- `chrome/userChrome.css` — entry point: only `@import`s of feature files.
- `chrome/<area>_<change>.css` — one file per feature, e.g. `navbar_hide-disabled-back-forward.css`, `urlbar_hide-page-actions-until-hover.css`, `findbar_icon-checkboxes.css`.
- `reference/v0/` — before the Nova port: `goal.png` (the old rice, Nova off, 1920×1080; gitignored, contains personal info, local only) and `baseline-nova.png` / `baseline-classic.png` (stock test profile, no userChrome, Nova on / off).
- `reference/v2/` — the current rice in every state it changes (idle window, hovers, focus, dropdown, panels, menus, find bar, bookmarks toolbar), cropped, with a `README.md` index. Made by `scripts/reference.sh <dir>`; a new set after a notable change or LibreWolf update goes in the next `vN/`. `v1/` is the same on LibreWolf 160.
- `scripts/states.py` — the states behind `reference.sh`: drives the test window over Marionette (chrome context; hover forced with `InspectorUtils` pseudo-class locks, so the real pointer never moves) and crops each capture with grim. Add a state there when a feature adds a hover, menu or panel look.
- `scripts/shoot.sh` — screenshot harness.
- `test/user.js` — prefs for the test profile (mirrors the real profile: toolbar layout, sidebar, theme).
- `test/extensions.txt` — extensions sideloaded into the test profile, pinned to the real profile's versions.
- `scripts/import-sidebery.sh` — snapshots Sidebery data (settings, panels, styles, tab tree) and the browser session from the real profile into `test/.cache/sidebery/`. `shoot.sh` seeds Sidebery into the template under the same extension UUID and restores the session lazily each run (only the selected tab loads), so all panels and the tab tree look like the real browser. Re-run to refresh.
- `flake.nix`, `nix/` — `homeModules.default` (`programs.firefox-rice`), `lib.mkChecks { pkgs }`, the `firefox-rice` package, and `packages.vm-test`. Consumed by Regulus (`/etc/nixos`).
- `config/settings.json` — prefs and shortcuts the rice needs, grouped by purpose, each with a `why`. Prefs go into the wrapped browser by `mode` (`locked`, `default`), or into the profile (`migrate`). Prefs unrelated to the rice belong in Regulus.
- `scripts/migrate.py` — the `firefox-rice migrate` / `status` command: about:keyboard clears, Sidebery shortcuts, active theme.
- `sidebery/settings.json` — Sidebery's own options, for its importer. No panels, styles, favicons or `sync*` keys (personal or per machine).
- `test/behaviour.py` — assertions the VM test makes over Marionette.
- `test/page.html` — static first tab. `test/.cache/` and `screenshots/` are gitignored.
- `.claude/skills/good-css` — CSS skill (from skills.sh, `vojtaholik/good-css`).

## Workflow (every change)

1. Implement in `chrome/`. Follow `good-css` where it applies to browser chrome, plus the userChrome rules below.
2. Run `scripts/shoot.sh` (default output `screenshots/latest.png`; args `[out.png] [url ...]`).
   It copies a cached template profile (extensions installed, theme enabled), adds `chrome/`, opens LibreWolf on a temporary off-screen sway output, captures the whole window with grim, then quits and removes the output and profile. ~6s; first run after `test/` changes rebuilds the template (~+5s).
   Env: `RICE_SIZE=1920x1080`, `RICE_WAIT=5`, `RICE_NO_CHROME=1` (stock), `RICE_PREFS='user_pref("browser.nova.enabled", false);'` (one-off prefs), `RICE_KEEP=1` (keep profile), `RICE_REBUILD=1`, `RICE_NO_SESSION=1` (test tabs instead of the real session), `RICE_KEYS="ctrl+e ctrl+e"` (after the first capture, focus the window, press each combo with wtype and capture `<out>-N.png`; briefly takes keyboard focus), `RICE_KEY_WAIT=1.5`, `RICE_SETTINGS=1` (apply `config/settings.json` to the temp profile), `RICE_DRIVER="cmd"` (launch with Marionette and run cmd after the first capture, with `RICE_MARIONETTE_PORT`, `RICE_WINDOW`, `RICE_OUT`; used by `reference.sh`).
3. Read the screenshot, compare with the request / `reference/v2/` (and `reference/v0/goal.png`), iterate. For hover, menu or panel looks, run `RICE_STATES=name,name scripts/reference.sh <scratch dir>`. Report with the final screenshot.

## userChrome rules (beyond good-css)

- Verify every selector and `--variable` exists in the installed build before using it: run `nix flake check`, or `scripts/check-selectors.sh <lib/librewolf dir>` (needs python3 and unzip). It checks every `#id`, `.class` and `--var` in `chrome/` against `omni.ja`, by kind; `--rice-*` must be defined in `chrome/`. To read Firefox's own rules, `unzip` both `omni.ja` files (exit code 2 is normal) into `test/.cache/omni/`. Firefox renames tokens often (e.g. `--toolbarbutton-outer-padding` → `--toolbarbutton-padding-outer` in 160). `uvx fxcss audit` (via `nix shell nixpkgs#uv nixpkgs#python3`) is a second opinion.
- Overrides need `!important` — a user sheet only beats browser CSS that way. Use it consistently.
- Each feature file starts with a header comment: what it does and why, and `Tested: LibreWolf <version>`. Comments explain intent, never history.
- Custom properties are prefixed `--rice-` and live in `chrome/variables.css`. No repeated magic calcs.
- Prefer a pref or Customize Toolbar over CSS when one does the job (e.g. removing a button).
- No commented-out code; CSS comments don't nest.
- Sidebery's internals (tabs, panels) are an extension page: style them in Sidebery's own Styles editor, not userChrome. Keep those files in the repo under `sidebery/` if needed.

## Notes

- Never touch the user's real profile (`~/.librewolf`) except to read from it (prefs for mirroring, `scripts/import-sidebery.sh`). Never write to it.
- `firefox-rice migrate` on a real profile is run by the user, never by Claude. `status` and `--dry-run` are read-only. Test on a scratch profile, with `RICE_SETTINGS=1`, or with `nix build .#vm-test`.
- Check `hostname`: `babel` is a production machine, so only edit and read there. Build, test and run the harness on `waka`. To leave the sway session on Waka alone, run the harness inside a headless sway (`WLR_BACKENDS=headless`).
- Screenshots taken with the real session show personal info (email addresses, tab titles). Never commit them; anything committed under `reference/` must be shot with `RICE_NO_SESSION=1`.
- Sidebery has "hide empty tabs panels" on; without the session (`RICE_NO_SESSION=1`) only the Main panel shows.
- `shoot.sh` alone captures the idle window; hover states, menus and popups need `scripts/reference.sh` (Marionette). Context menus on page content aren't covered.
- Host sway is SwayFX with `default_dim_inactive`; the harness sets `dim_inactive 0` on the test window so colours are true.
- The harness sets `border none` on the test window and grows the output by swaybar's height, so the capture is exactly `RICE_SIZE`.
