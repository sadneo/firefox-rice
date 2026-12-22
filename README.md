<img src="assets/icon.svg" width="64" height="64" alt="">

# firefox-rice

LibreWolf `userChrome.css` rice for the Nova redesign, with Sidebery in the
revamped sidebar and the Flexoki Light theme.

**What it's going for:** [docs/design.md](docs/design.md) covers the five
design decisions behind every file in `chrome/`.

## Install

The rice is a flake with a Home Manager module. In the consuming flake
(Regulus):

```nix
inputs.firefox-rice = {
  url = "github:sadneo/firefox-rice/<commit>";
  inputs.nixpkgs.follows = "nixpkgs";
  inputs.home-manager.follows = "home-manager";
};
```

In the Home Manager modules:

```nix
imports = [ inputs.firefox-rice.homeModules.default ];

programs.firefox-rice = {
  enable = true;
  profile = "ydeakady.default"; # directory name under ~/.librewolf
};
```

This:

- links `~/.librewolf/<profile>/chrome` to `chrome/` in the Nix store
- turns on `programs.librewolf` and adds the prefs from
  [config/settings.json](config/settings.json) to its package. Your own
  `programs.librewolf.policies` and `.settings` still apply. `profiles.ini` is
  left alone.
- installs the `firefox-rice` command, set to that profile

Remove any other LibreWolf from `home.packages`. A second copy lacks the
prefs, and the two collide in the profile.

### Prefs

Each pref in `settings.json` has a `why` and a `mode`:

- `locked`: can't be changed in the browser. This is all but two of them.
- `default`: `browser.theme.toolbar-theme`, because LibreWolf rewrites it
  whenever a theme is activated.
- `migrate`: `extensions.activeThemeID`. The add-on database also records the
  active theme, so `firefox-rice migrate` sets both.

### First switch

`scripts/install.sh` used to copy a real `chrome/` directory into the profile,
and Home Manager won't replace it.

1. In LibreWolf, install Sidebery (enabled) and Flexoki Light.
2. Quit LibreWolf.
3. Move the old directory aside:

   ```sh
   mv ~/.librewolf/<profile>/chrome ~/.librewolf/<profile>/chrome.before-nix
   ```

4. Switch to the new Home Manager generation.
5. Set the shortcuts and theme, with LibreWolf still closed:

   ```sh
   firefox-rice migrate --dry-run
   firefox-rice migrate
   firefox-rice status
   ```

6. Start LibreWolf and open Sidebery in the sidebar. On a new profile, import
   [sidebery/settings.json](sidebery/settings.json) in Sidebery's Settings →
   Help, and arrange the toolbar with Customize Toolbar.

### `firefox-rice`

- `migrate [--dry-run]` sets what Nix can't own: the Alt+1–4 clears
  (`customKeys.json`), Sidebery's shortcuts (`extension-settings.json`) and the
  active theme (`extensions.json`, `prefs.js`). Other entries are kept. It
  refuses to run while LibreWolf is open on the profile, and changes nothing if
  Sidebery or the theme is missing. A second run changes nothing.
- `status` lists drift in those and in the `chrome` link, and exits 1 if there
  is any. It never writes. LibreWolf saves some of these files late, so quit it
  first for an exact answer.

Both take `--profile <path>`, for a scratch profile. It is required with
`nix run github:sadneo/firefox-rice -- status --profile <path>`.

### Update

1. Pin the new commit and run `nix flake update firefox-rice`.
2. Quit LibreWolf and switch.
3. Run `firefox-rice status`, and `firefox-rice migrate` if it reports drift.

To test the LibreWolf you are about to install, add the rice's checks to your
own. They run offline against your `pkgs.librewolf-unwrapped`:

```nix
checks.${system} = inputs.firefox-rice.lib.mkChecks { inherit pkgs; };
```

### Roll back

1. Quit LibreWolf.
2. Switch to the previous Home Manager generation. This brings back the old
   browser package and removes the `chrome` link.
3. If that was the first switch, put the old directory back:

   ```sh
   mv ~/.librewolf/<profile>/chrome.before-nix ~/.librewolf/<profile>/chrome
   ```

4. To undo a migration too, copy the files from the
   `.firefox-rice-backup-*` directory it printed back into the profile, and
   delete any file listed in that backup's `created.json`. Skip
   `extensions.json` and `addonStartup.json.lz4` if you have changed add-ons
   since, and pick the theme in `about:addons` instead.

## Reference

The rice in every state it changes: LibreWolf 161, test profile, no real
session. Regenerate with `scripts/reference.sh`; index in
[reference/v2/](reference/v2/README.md).

**Window at rest**

![window at rest](reference/v2/window.png)

**Nav bar**: at rest. No Back/Forward, extensions collapsed, soft URL bar fill.

![navbar](reference/v2/navbar.png)

**Back/Forward**: slide in once there is history.

![navbar-back-forward](reference/v2/navbar-back-forward.png)

**URL bar hovered**: stronger fill, page actions (star, reader view…) shown.

![urlbar-hover](reference/v2/urlbar-hover.png)

**URL bar focused**

![urlbar-focused](reference/v2/urlbar-focused.png)

**URL bar dropdown**: no "This time, search with" row.

![urlbar-dropdown](reference/v2/urlbar-dropdown.png)

**Right end of the nav bar hovered**: pinned extensions and the Extensions
button revealed, in grayscale.

![navbar-end-hover](reference/v2/navbar-end-hover.png)

**Extensions panel**: no border. Pinned extensions live in the nav bar, so it
lists none.

![extensions-panel](reference/v2/extensions-panel.png)

**Bookmark star panel**: the page actions stay shown while it is open.

![bookmark-panel](reference/v2/bookmark-panel.png)

**☰ menu**: borderless panel, ☰ button kept off the window edge.

![app-menu](reference/v2/app-menu.png)

**Context menu** (toolbar): no border.

![context-menu](reference/v2/context-menu.png)

**Find bar**: borderless field with the match count inside, icon toggles.

![findbar](reference/v2/findbar.png)

**Sidebar/page splitter hovered**: the revamp highlight on a single hairline.

![sidebar-splitter-hover](reference/v2/sidebar-splitter-hover.png)

**Bookmarks toolbar** (off in the real profile): rounded top corners, compact
buttons.

![bookmarks-toolbar](reference/v2/bookmarks-toolbar.png)

**Stock LibreWolf for comparison** (no userChrome): Nova on, then Nova off.

![stock, Nova on](reference/v0/baseline-nova.png)

![stock, Nova off](reference/v0/baseline-classic.png)

## Where I left off

- [ ] **Sidebery: group pages go stale** (details below). Until it's fixed,
  press F5 on a group page that looks wrong. To fix it: patch Sidebery and/or
  send the fix upstream.
- [ ] **Sidebery: outdent only works on the last tab in a branch**
  ([#1199](https://github.com/mbnuqw/sidebery/issues/1199), open upstream
  since 2023). Workaround: drag the tab. To fix it: patch Sidebery and/or
  comment a repro on the issue.

### Sidebery: group pages show a stale tree, or drop tabs

A group tab's page (`sidebery/group.html`) can disagree with the sidebar: tabs
sit at the wrong depth, and sometimes vanish from the page.

- **Cause** (Sidebery 5.6.1): the page builds its list when it loads. After
  that, the sidebar only sends it updates when a moved tab's *direct* parent
  is the group. Indenting, outdenting or moving a tab deeper in the branch
  never reaches an open group page.
- **Vanishing tabs** are probably the same thing: the page stops listing at
  the first tab whose (stale) depth puts it outside the group. Not yet
  reproduced on its own.
- **Repro:** open a group page whose branch is at least 3 levels deep, switch
  to a grandchild tab, outdent it, switch back: the page shows the old depth.
  Unloaded group tabs are fine; they rebuild when opened.
- **Fix idea:** after any move, refresh the nearest group above both the
  tab's old and new positions.

### Running a patched Sidebery (if I go that way)

Build from upstream's `v5` branch with the patch, keeping Sidebery's add-on ID
so settings and the tab tree carry over. It's unsigned, so it needs
`xpinstall.signatures.required=false`. Sidebery also ships signed **nightly**
builds that auto-update (link in its README); once a fix is merged upstream,
switching to nightly gets it within weeks without patching. Stable releases
come every 3–4 months. Small PRs there usually merge within days, often with
no review comments.

### Sidebery's settings

[sidebery/settings.json](sidebery/settings.json) is a copy of Sidebery's own
options from Babel (e.g. "Select the active tab first" and "Cyclically", both
off). Import it in Settings → Help. Nothing applies it automatically or notices
drift. It leaves out panels, styles and favicons, which name sites and
accounts, and the `sync*` options, which belong to one machine. To refresh it,
use "Export addon data" with only Settings ticked, and remove the `sync*` keys.

## Screenshots and checks

- `scripts/shoot.sh [out.png] [url …]`: opens LibreWolf off-screen with a
  throwaway copy of the setup and saves a screenshot (`screenshots/latest.png`).
  Options are environment variables, listed at the top of the script (e.g.
  `RICE_NO_SESSION=1` for test tabs instead of your real ones).
- `nix flake check` (offline once built): every id, class and variable in
  `chrome/` exists in LibreWolf as that kind of name, LibreWolf still loads
  `userChrome.css`, and a sample Home Manager config keeps both the rice's prefs
  and its own policies.
- `nix build .#vm-test`: boots a VM, migrates a scratch profile, and asserts
  how LibreWolf behaves (locked prefs, policies, shortcuts, theme, tab strip,
  Back). Needs KVM and takes about two minutes. `result/` has two screenshots to
  look at.
- `scripts/reference.sh reference/vN`: screenshots of the rice in every state
  it changes (hovers, focused URL bar, dropdown, menus, panels, find bar), each
  cropped, with a `README.md` index. No real tabs, so safe to commit.
- `reference/v2/` is the current look ([index](reference/v2/README.md)), on
  LibreWolf 161; `reference/v1/` is the same on 160.
  `reference/v0/` is from before the Nova port: the old rice (`goal.png`, local
  only) and stock LibreWolf with Nova on and off.
- Screenshots taken with the real session show personal info. Don't commit
  them; anything committed under `reference/` is shot with `RICE_NO_SESSION=1`.

## After an update

- **LibreWolf:** run `nix flake check` and
  `nix build .#vm-test`, run `scripts/reference.sh reference/vN` (the next
  number), compare it with the previous set, and bump the
  `Tested: LibreWolf <version>` header in each file you re-verify
  (`chrome/*.css`).
- **Sidebery:** bump `test/extensions.txt`. If migration stops
  matching a shortcut, the command was renamed: check Sidebery's
  `manifest.json`. Check whether the two Sidebery issues above are fixed.
