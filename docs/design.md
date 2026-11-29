# Design

What the rice is going for, in five decisions. Every file in
[`chrome/`](../chrome/) serves one of them. See
[`reference/v1/`](../reference/v1/README.md) for how each one looks.

![window at rest](../reference/v1/window.png)

## 1. Tabs live only in the sidebar

Sidebery is the only tab interface. Anything that assumes a horizontal tab
strip goes away: the strip itself, the titlebar drag spacers, the
notifications bar, and the sidebar's own "Main ✕" header. What's left is one
toolbar row, the sidebar and the page.

- [`tabstrip_hide.css`](../chrome/tabstrip_hide.css)
- [`toolbox_hide-spacers-and-notifications.css`](../chrome/toolbox_hide-spacers-and-notifications.css)
- [`sidebar_hide-header.css`](../chrome/sidebar_hide-header.css)

## 2. The window is one flat surface

No borders, no cards and no separate toolbar colour. The theme colour
(Flexoki Light) runs from the toolbar straight into the sidebar. The page is a
square cut-out with only one hairline, between sidebar and page. This undoes
Nova's rounded, outlined cards. Menus and panels lose their borders too.

- [`navbar_transparent-background.css`](../chrome/navbar_transparent-background.css)
- [`toolbox_remove-borders.css`](../chrome/toolbox_remove-borders.css)
- [`content-area_square-flush-edges.css`](../chrome/content-area_square-flush-edges.css)

## 3. Show what you can use now, and reveal the rest when you reach for it

Buttons that do nothing right now, or that you rarely need, collapse to zero
width:

- Back and Forward appear only when there's history.
- Page actions (star, reader view and so on) appear only when you hover or
  focus the URL bar.
- Pinned extensions and the puzzle button appear only when you hover the
  right end of the bar, after a delay, and in grayscale so they don't catch
  the eye.
- The "This time, search with" row is removed from the URL bar dropdown.

The one deliberate exception is the shield/lock identity box, which always
stays visible because it carries security information.

- [`navbar_hide-disabled-back-forward.css`](../chrome/navbar_hide-disabled-back-forward.css)
- [`urlbar_hide-page-actions-until-hover.css`](../chrome/urlbar_hide-page-actions-until-hover.css)
- [`extensions_reveal-pinned-on-hover.css`](../chrome/extensions_reveal-pinned-on-hover.css)
- [`extensions-button_reveal-on-hover.css`](../chrome/extensions-button_reveal-on-hover.css)
- [`extensions_grayscale-pinned-icons.css`](../chrome/extensions_grayscale-pinned-icons.css)
- [`urlbar-popup_hide-one-off-search-buttons.css`](../chrome/urlbar-popup_hide-one-off-search-buttons.css)
- [`urlbar_always-show-identity-box.css`](../chrome/urlbar_always-show-identity-box.css)

## 4. The URL bar is the toolbar

The URL bar stretches to fill the row instead of having a fixed width. It gets
a faint fill so you can still find it on a flat surface (the theme's field
colour matches the toolbar exactly). Both ends of the row get even padding
however many buttons are collapsed. Revealing buttons never shrinks the URL
bar under your cursor.

- [`urlbar_auto-width.css`](../chrome/urlbar_auto-width.css)
- [`urlbar_soft-fill.css`](../chrome/urlbar_soft-fill.css)
- [`navbar_edge-padding.css`](../chrome/navbar_edge-padding.css)
- [`navbar_menu-button-padding.css`](../chrome/navbar_menu-button-padding.css)

## 5. Compact controls, no labels

Where there is text chrome, it becomes icons inside the field. The find bar
uses icon toggles (`[ab]`, `Aa`, `àë`) and shows the match count inside a
borderless textbox. The bookmarks toolbar is tighter.

- [`findbar_icon-checkboxes.css`](../chrome/findbar_icon-checkboxes.css)
- [`findbar_borderless-textbox.css`](../chrome/findbar_borderless-textbox.css)
- [`bookmarks-toolbar_rounded-compact.css`](../chrome/bookmarks-toolbar_rounded-compact.css)

## Two constraints behind all five

- **Hiding something must never break it.** Hidden buttons stay at full size
  but invisible, so panels can still anchor to them. Everything comes back in
  Customize mode, and keyboard focus rings stay.
- **Follow the browser, don't hard-code it.** If a pref or Customize Toolbar
  can do it, use that instead of CSS. Colours are mixed from theme variables
  (`color-mix` of `--toolbar-text-color`), so a different theme still works.

## Where this goes past the old rice

The old rice (`reference/v0/goal.png`, Nova off, local only) is where these
decisions started. Two things are new in the Nova port:

- **The URL bar fill.** The old URL bar had none. With Nova, the bar
  disappears into the flat toolbar without one.
- **Revealing extensions on hover.** The old rice had no reveal-on-hover for
  extensions.

The old rice also showed a Downloads button at the right end. The current
toolbar shows only ☰ there.
