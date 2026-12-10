{ den, ... }:
# Interactive machines with a desktop session.
{
  den.aspects.workstation.includes = [
    den.aspects.emacs
    den.aspects.direnv
    den.aspects.firefox
  ];

  den.aspects.workstation.homeManager =
    { pkgs, ... }:
    {
      fonts.fontconfig.enable = true;
      home.packages = with pkgs; [
        fira-code
        fira-code-symbols
      ];
    };
}
