{
  den.aspects.emacs.homeManager =
    {
      pkgs,
      ...
    }:
    {
      home.packages = with pkgs; [
        nodejs
        bash-language-server
        typescript
        typescript-language-server
        yaml-language-server
        lldb
        emacs-lsp-booster
        taplo
        unstable.phpactor
        lua-language-server
        pandoc
        fd # consult-fd
      ];

      xdg.configFile."emacs/init.el".source = ./init.el;
      xdg.configFile."emacs/early-init.el".source = ./early-init.el;
      xdg.configFile."emacs/php-debug".source =
        "${pkgs.vscode-extensions.xdebug.php-debug}/share/vscode/extensions/xdebug.php-debug";

      programs.emacs.enable = true;
      programs.emacs.package = pkgs.unstable.emacsWithPackagesFromUsePackage {
        config = ./init.el;
        package = pkgs.unstable.emacs31-pgtk;
        alwaysEnsure = true;
        # Let auto-detection fall back to the Nix cache-clean, after the project's
        # vendor/bin one and anything on exec-path. Its cache-clean.js is a wrapper
        # with node built in, so it doesn't need node on exec-path.
        override = _: super: {
          magento-cache-clean = super.magento-cache-clean.overrideAttrs (old: {
            postPatch = (old.postPatch or "") + ''
              substituteInPlace magento-cache-clean.el \
                --replace-fail '("cache-clean.js" . t))' \
                  '("cache-clean.js" . t) ("${pkgs.unstable.magento-cache-clean}/bin/cache-clean.js" . nil))'
            '';
          });
        };
        extraEmacsPackages =
          epkgs: with epkgs; [
            (treesit-grammars.with-grammars (ts: [
              ts.tree-sitter-bash
              ts.tree-sitter-css
              ts.tree-sitter-graphql
              ts.tree-sitter-javascript
              ts.tree-sitter-json
              ts.tree-sitter-markdown
              ts.tree-sitter-markdown-inline
              ts.tree-sitter-nix
              ts.tree-sitter-php
              ts.tree-sitter-jsdoc
              ts.tree-sitter-python
              ts.tree-sitter-rust
              ts.tree-sitter-lua
              ts.tree-sitter-toml
              ts.tree-sitter-tsx
              ts.tree-sitter-typescript
              ts.tree-sitter-yaml
              ts.tree-sitter-html
              ts.tree-sitter-phpdoc
            ]))
            pkgs.claude-code-ide
            pkgs.claude-code-ide-companion
            ghostel
            ob-php
          ];
      };

      services.emacs = {
        enable = true;
        socketActivation.enable = true;

        client = {
          enable = true;
        };
      };

      # org-protocol:// links (capture bookmarklets) go to the running daemon.
      # Without a handler for the scheme, gio refuses them before Emacs sees them.
      xdg.desktopEntries.org-protocol = {
        name = "Org Protocol";
        exec = "emacsclient -- %u";
        noDisplay = true;
        mimeType = [ "x-scheme-handler/org-protocol" ];
      };

      home.sessionVariables = {
        ALTERNATIVE_EDITOR = "";
        EDITOR = "emacsclient -t";
        VISUAL = "emacsclient -c -a emacs";
      };
    };
}
