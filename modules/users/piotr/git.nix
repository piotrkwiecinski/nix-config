{
  den.aspects.piotr.homeManager =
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

          # Signing is turned on only by the includeIf rules below, so a repo whose
          # remotes match none of them would commit unsigned without a word. These
          # two hooks refuse that. Repos with no remote (scratch repos) are left
          # alone; opt any other repo out with `git config signing.optional true`.
          hook.require-signing-commit = {
            event = "pre-commit";
            command = "${pkgs.writeShellScript "require-signing-commit" ''
              set -euo pipefail
              [ "$(git config --bool signing.optional || true)" = true ] && exit 0
              [ -n "$(git remote)" ] || exit 0
              [ "$(git config --bool commit.gpgsign || true)" = true ] && exit 0
              {
                echo "require-signing: commit.gpgsign is not true here, so this commit would be unsigned."
                echo "No identity rule in nix-config home/piotr/global/git.nix matches these remotes:"
                git remote -v | ${lib.getExe pkgs.gawk} '{print "  " $1 " " $2}' | sort -u
                echo "Fix the remote URL or the rule, or opt this repo out: git config signing.optional true"
              } >&2
              exit 1
            ''}";
          };

          # Gate on what actually leaves the machine: every commit being pushed
          # that I committed must carry a signature. Others' commits (e.g. upstream
          # ones on a nixpkgs branch) are skipped, and "E" (key not in this
          # keyring) is accepted, since the signature is there.
          hook.require-signing-push = {
            event = "pre-push";
            command = "${pkgs.writeShellScript "require-signing-push" ''
              set -euo pipefail
              [ "$(git config --bool signing.optional || true)" = true ] && exit 0
              me=$(git config user.name || true)
              zero=$(git hash-object --stdin </dev/null | tr '0-9a-f' '0')
              bad=""
              while read -r _lref loid _rref roid; do
                [ "$loid" = "$zero" ] && continue # branch deletion
                range=("$loid" --not --remotes)
                if [ "$roid" != "$zero" ] && git cat-file -e "$roid^{commit}" 2>/dev/null; then
                  range+=("$roid")
                fi
                out=$(git log --format='%G?%x09%h%x09%cn%x09%s' "''${range[@]}" |
                  ${lib.getExe pkgs.gawk} -F'\t' -v me="$me" \
                    '$3 == me && ($1 == "N" || $1 == "B") {print "  " $1 " " $2 " " $4}')
                [ -n "$out" ] && bad+="$out"$'\n'
              done
              [ -z "$bad" ] && exit 0
              {
                echo "require-signing: refusing to push commits by $me that are unsigned (N) or badly signed (B):"
                printf '%s' "$bad"
                echo "Re-sign them: git rebase --exec 'git commit --amend --no-edit -S' <base>"
                echo "Or opt this repo out: git config signing.optional true"
              } >&2
              exit 1
            ''}";
          };
        };

        lfs.enable = true;

        # The catch-all identities go first (mkBefore): git applies includes in
        # order, so the narrower rules other modules add (work orgs, single repos,
        # nix-config-private) come later and win, whichever module is merged first.
        includes = lib.mkBefore (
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
          ]
        );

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
    };
}
