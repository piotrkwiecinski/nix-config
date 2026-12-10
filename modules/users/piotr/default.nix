# piotr: walked once per host that lists `users.piotr` (modules/hosts/*). The
# `homeManager` parts (home.nix, git.nix) land in piotr's home there; `nixos`
# lands in the host itself.
{ den, lib, ... }:
{
  den.aspects.piotr = {
    includes = [
      # users.users.piotr (isNormalUser, home) and home.username/homeDirectory
      den.batteries.define-user
      # wheel and networkmanager
      den.batteries.primary-user
      # emacs, direnv, firefox and fonts on machines with a desktop
      (
        { host, ... }:
        {
          includes = lib.optionals host.isWorkstation [ den.aspects.workstation ];
        }
      )
    ];

    # users.users.piotr (den's `user` class)
    user = {
      description = "Piotr Kwiecinski";
      openssh.authorizedKeys.keys = [
        "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQC1AkWOqdmzCuLtD1hbJHNbli12oqco1Zh8BHf1tif7zFAz6sNgkFGSp4+gySMIBv+Qk2SbNpGCI1XL2kpgTFUu2LbF3tfOjdP5uXGZfb1Af+rv/ESprBJjjiM8YuvD1TZ4Q25ie1eIyjcey30JJReA4K9nvHPr/nthpch7xfgnoO7Pkyf1OlEeZbp1Luo1s8mqb+oFYW9mcIfDzn5R7YvPshfflMQMXfbgXQ4usKpLNNrr5NjKpBETu9/wf/T9OUD/+2BFyiMrRZkJWtM3QCoXEYDWqcW0qvc4uSXMUyCYbHNtrxuhU1VIbDXDx2Gmkcs58NPnpxw9ONdkA5XS2pfEihElYNc8jF7uh24mjs1MICFZqFgsWWz6S9bYkqW1y/MDuhKy8IA2vdHiSFxVZbSFv6jf8LMQXDbxIHNhGoF8wTJCK/zNRtmOmSQnzi1DQcncYxy0WqoHTlR/beiPqtyaUNSEEyapr9vwagePvuY/4BKMTpamfEe/nGADJpBfcvs= piotr@piotr-laptop"
      ];
    };

    nixos =
      { config, lib, ... }:
      let
        # Hosts whose sops file carries the hash get a declarative password; the
        # rest (e.g. a host not yet enrolled in .sops.yaml) keep a mutable one.
        passwordSecret = config.sops.secrets."piotr-password-hash" or null;
      in
      {
        users.users.piotr.hashedPasswordFile = lib.mkIf (passwordSecret != null) passwordSecret.path;
      };
  };
}
