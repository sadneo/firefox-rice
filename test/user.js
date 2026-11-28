// Prefs for the throwaway screenshot profile (scripts/shoot.sh).
// Add prefs here to mirror your real setup (theme, density, toolbar layout...).
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);

// Quiet, deterministic startup.
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.aboutwelcome.enabled", false);
user_pref("browser.startup.homepage_override.mstone", "ignore");
user_pref("startup.homepage_welcome_url", "");
user_pref("browser.tabs.warnOnClose", false);
user_pref("browser.warnOnQuit", false);
user_pref("browser.sessionstore.resume_from_crash", false);
user_pref("browser.aboutConfig.showWarning", false);
user_pref("datareporting.policy.dataSubmissionEnabled", false);
user_pref("browser.tabs.loadInBackground", true);

// Nova redesign (the target chrome).
user_pref("browser.nova.enabled", true);

// Mirror the real profile: revamped sidebar hosting Sidebery, no native vertical tabs.
user_pref("sidebar.revamp", true);
user_pref("sidebar.verticalTabs", false);
user_pref("browser.toolbars.bookmarks.visibility", "never");
user_pref("browser.download.autohideButton", true);
user_pref("browser.theme.toolbar-theme", 1);
user_pref("extensions.activeThemeID", "{cb1e6534-4545-429e-9ee6-bc50c22ad5e2}");
user_pref("browser.uiCustomization.state", "{\"placements\":{\"widget-overflow-fixed-list\":[],\"unified-extensions-area\":[],\"nav-bar\":[\"customizableui-special-spring1\",\"customizableui-special-spring4\",\"back-button\",\"forward-button\",\"vertical-spacer\",\"urlbar-container\",\"reset-pbm-toolbar-button\",\"customizableui-special-spring2\",\"customizableui-special-spring5\",\"downloads-button\",\"unified-extensions-button\",\"_d634138d-c276-4fc8-924b-40a0ea21d284_-browser-action\"],\"toolbar-menubar\":[\"menubar-items\"],\"TabsToolbar\":[\"tabbrowser-tabs\",\"new-tab-button\",\"alltabs-button\"],\"vertical-tabs\":[],\"PersonalToolbar\":[\"personal-bookmarks\"]},\"seen\":[],\"dirtyAreaCache\":[],\"currentVersion\":23,\"newElementCount\":0}");

// Enable sideloaded extensions from test/extensions.txt without prompts.
user_pref("extensions.autoDisableScopes", 0);
user_pref("extensions.enabledScopes", 15);
user_pref("extensions.startupScanScopes", 15);

// Open the classic sidebar on Sidebery at startup (same shape as the real profile).
user_pref("sidebar.backupState", "{\"command\":\"_3c078156-979c-498b-8990-85f7987dd929_-sidebar-action\",\"panelOpen\":true,\"panelWidth\":300,\"launcherVisible\":false}");
