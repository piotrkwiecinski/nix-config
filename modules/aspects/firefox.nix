{
  den.aspects.firefox.homeManager =
    { pkgs, lib, ... }:
    {
      programs.firefox = {
        enable = true;
        package = lib.mkDefault pkgs.unstable.firefox;
        policies = {
          AppAutoUpdate = false;
          OfferToSaveLogins = false;
          DisableFirefoxAccounts = true;
          DisableFirefoxStudies = true;
          DisablePocket = true;
          DisableTelemetry = true;
          DisableSetDesktopBackground = true;
          PromptForDownloadLocation = true;
          EnableTrackingProtection = {
            Value = true;
            Locked = true;
            Cryptomining = true;
            Fingerprinting = true;
            EmailTracking = true;
          };
          EncryptedMediaExtensions = {
            Enabled = true;
            Locked = true;
          };
          Certificates.ImportEnterpriseRoots = true;
          DontCheckDefaultBrowser = true;
          ExtensionSettings = {
            # Blocked so Firefox uninstalls the formerly force-installed ActivityWatch watcher
            "aw-watcher-web@activitywatch.net".installation_mode = "blocked";
            "leechblockng@proginosko.com" = {
              installation_mode = "force_installed";
              install_url = "https://addons.mozilla.org/firefox/downloads/latest/leechblockng/latest.xpi";
            };
          };
        };
        profiles.piotr = {
          isDefault = true;
          settings = {
            # Firefox 141+ ships a new selectable-profiles backend that, on the
            # first launch after an update, can create a fresh empty profile and
            # repoint profiles.ini away from this one (losing access to history).
            # Disable it so this declarative profile stays the default.
            "browser.profiles.enabled" = false;
            "distribution.searchplugins.defaultLocale" = "en-GB";
            "general.useragent.locale" = "en-GB";
            "browser.disableResetPrompt" = true;
            "browser.shell.defaultBrowserCheckCount" = 1;
            "dom.security.https_only_mode" = true;
            "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
            "privacy.trackingprotection.enabled" = true;
            "security.webauth.webauthn_enable_usbtoken" = true;
            "security.webauth.enable_softtoken" = false;
            "security.webauth.u2f_softtoken_enabled" = false;
            "security.webauth.ctap2" = true;
          };
        };
      };
    };
}
