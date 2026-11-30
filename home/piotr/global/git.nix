{
  pkgs,
  config,
  lib,
  ...
}:
{
  programs.git = {
    enable = true;
    package = pkgs.unstable.gitFull;

    settings = {
      user = {
        name = "Piotr Kwiecinski";
        email = "piotr.kwiecinski@codemanufacture.com";
      };
      init.defaultBranch = "main";
      pull.rebase = true;
      rebase.autoStash = true;

      # Config-based hook (git >= 2.54): runs in every repo alongside its own
      # hooks, even where core.hooksPath is set locally. Strips the session
      # trailer Claude Code appends to commit messages.
      hook.strip-claude-session = {
        event = "commit-msg";
        command = "${pkgs.writeShellScript "strip-claude-session" ''
          ${lib.getExe pkgs.gnused} -i '/^Claude-Session: /d' "$1"
        ''}";
      };
    };

    lfs.enable = true;

    includes =
      let
        hasSopsTemplate =
          name: (config ? sops) && (config.sops ? templates) && (config.sops.templates ? ${name});

        # Forgejo remotes come in both scp-style and ssh:// URL forms; a
        # hasconfig glob matches only one, so each rule is listed for both.
        forgejoConditions = [
          "hasconfig:remote.*.url:forgejo@forgejo.homeserver.local:*/**"
          "hasconfig:remote.*.url:ssh://forgejo@forgejo.homeserver.local/**"
        ];
        forgejoRule = attrs: map (condition: attrs // { inherit condition; }) forgejoConditions;
      in
      # Forgejo homeserver - fallback for hosts without sops
      lib.optionals (!(hasSopsTemplate "git-forgejo-homeserver.inc")) (forgejoRule {
        contents = {
          user = {
            email = "piotr@noreply.forgejo.homeserver.local";
            signingKey = "EC0DE1CB9D5258B4";
          };
          commit.gpgSign = true;
          tag.gpgSign = true;
          core.sshCommand = "ssh -i ~/.ssh/forgejo_homeserver";
        };
      })
      ++ lib.optionals (hasSopsTemplate "git-forgejo-homeserver.inc") (forgejoRule {
        path = config.sops.templates."git-forgejo-homeserver.inc".path;
      })
      # GitHub - fallback for hosts without sops. Listed after Forgejo so the
      # GitHub identity wins in repos that mirror to both.
      ++ lib.optionals (!(hasSopsTemplate "git-personal-github.inc")) [
        {
          condition = "hasconfig:remote.*.url:git@github.com:*/**";
          contents = {
            user = {
              email = "2151333+piotrkwiecinski@users.noreply.github.com";
              signingKey = "EC0DE1CB9D5258B4";
            };

            commit.gpgSign = true;
            tag.gpgSign = true;

            core.sshCommand = "ssh -i ~/.ssh/gh_rsa";

            # Forge reads its GitHub account from here
            github.user = "piotrkwiecinski";
          };
        }
      ]
      ++ lib.optionals (hasSopsTemplate "git-personal-github.inc") [
        {
          condition = "hasconfig:remote.*.url:git@github.com:*/**";
          path = config.sops.templates."git-personal-github.inc".path;
        }
      ];

    ignores = [
      "*~"
      "*.swp"
      ".idea/"
      "*.iml"
      "result/"
      "result"

      "node_modules/"

      "auth.json"

      "*.elc"
      ".dir-locals.el"

      ".claude/settings.local.json"
    ];
  };

  programs.ssh = {
    settings = {
      "forgejo.homeserver.local" = {
        User = "forgejo";
        HostName = "forgejo.homeserver.local";
        IdentityFile = "~/.ssh/forgejo_homeserver";
        IdentitiesOnly = true;
      };
    };
  };
}
