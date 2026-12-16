# Shared base for the headless Raspberry Pi 4B servers. Host-specific services
# stay in hosts/<name>.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
{
  imports = [
    inputs.hardware.nixosModules.raspberry-pi-4
    "${inputs.nixpkgs}/nixos/modules/installer/sd-card/sd-image-aarch64.nix"
    ./server.nix
    ../features/wifi-watchdog.nix
  ];

  # nixos-hardware's firmware module replaces the sd-image firmware partition;
  # without U-Boot the Pi firmware has no kernel= to load (black screen)
  hardware.raspberry-pi.firmware.uboot.enable = true;

  # Mainline kernel is in cache.nixos.org; the nixos-hardware vendor kernel
  # (linux-rpi) is not and takes hours to build
  boot.kernelPackages = pkgs.linuxPackages;

  # The installer's profiles/base.nix enables ZFS; the Pis have no pool (ext4
  # root, vfat firmware), so skip the module build and the 26.11
  # forceImportRoot warning.
  boot.supportedFilesystems.zfs = lib.mkForce false;

  # Headless: vc4 HDMI audio defers forever on the firmware DT + mainline
  # kernel (-EPROBE_DEFER on the DMA channel), so vc4 rebinds in a loop and
  # blanks the console. U-Boot's simple-framebuffer still gives a text console.
  boot.blacklistedKernelModules = [ "vc4" ];

  nix = {
    settings = {
      builders-use-substitutes = true;
      max-jobs = 4;
      # With keep-derivations (the default), a rooted build result keeps
      # everything that built it: nixbot's roots on homerpilab then hold the
      # cargo dependency builds too, not only the check outputs, and Harmonia
      # goes on serving them.
      keep-outputs = true;
      # The store is only collected when the disk runs low, during a build:
      # below 30 GiB free, until 60 GiB are. A native rebuild of a crate's
      # dependencies takes the Pi far longer than the space is worth.
      min-free = 30 * 1024 * 1024 * 1024;
      max-free = 60 * 1024 * 1024 * 1024;
    };

    # base.nix's weekly `nix-collect-garbage --delete-older-than 7d` sweeps
    # every unrooted path, which is most of what CI and the agent loop built
    # that week. nix-expire-generations below still drops the old generations.
    gc.automatic = lib.mkForce false;

    distributedBuilds = true;
    buildMachines = [
      {
        hostName = "thinkpad-x1-g3.local";
        sshUser = "nix-ssh";
        sshKey = config.sops.secrets."builder-key".path;
        # x86_64 only: aarch64 under binfmt emulation is slower than the Pi
        # building natively (rustc, twisted's test suite)
        system = "x86_64-linux";
        protocol = "ssh-ng";
        maxJobs = 8;
        speedFactor = 10;
        supportedFeatures = [
          "nixos-test"
          "big-parallel"
          "kvm"
        ];
      }
    ];
  };

  # home-manager's own weekly collection (home/piotr/global) sweeps the whole
  # store as well.
  home-manager.users.piotr.nix.gc.automatic = lib.mkForce false;

  # Drops system, user and home-manager generations older than a week without
  # collecting the store: the paths they held go when min-free next triggers.
  systemd.services.nix-expire-generations = {
    description = "Drop Nix profile generations older than 7 days";
    startAt = "weekly";
    path = [ config.nix.package ];
    script = ''
      for profile in /nix/var/nix/profiles/system \
        /home/*/.local/state/nix/profiles/profile \
        /home/*/.local/state/nix/profiles/home-manager; do
        [ -e "$profile" ] || continue
        nix profile wipe-history --profile "$profile" --older-than 7d
      done
    '';
    serviceConfig.Type = "oneshot";
  };

  # The thinkpad is the remote builder; pin its host key instead of trusting
  # on first use.
  programs.ssh.knownHosts.thinkpad-x1-g3 = {
    hostNames = [
      "thinkpad-x1-g3"
      "thinkpad-x1-g3.local"
    ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGuvmI3g8KhNa3ZQBtCuqHXMRatB+1SeqXesixRVCMHj";
  };

  # brcmfmac power-save wedges the SDIO bus on the Pi 4 (see wifi-watchdog.nix)
  networking.networkmanager.wifi.powersave = false;

  # No RTC: after a long power-off the clock lags and DoH/TLS-dependent DNS
  # fails (cert "not yet valid"), so DNS-named NTP servers may never resolve.
  # Plain NTP by IP needs neither DNS nor valid certs.
  networking.timeServers = [
    "162.159.200.1" # time.cloudflare.com
    "162.159.200.123" # time.cloudflare.com
    "216.239.35.0" # time.google.com
    "216.239.35.4" # time.google.com
  ];

  security.sudo.wheelNeedsPassword = false;
}
