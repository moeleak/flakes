# The NixOS machine in OrbStack on LoliIsland-Mac (`orb list`: nixos, so
# nixos.orb.local), a container in OrbStack's Linux VM: what OrbStack wrote in
# its /etc/nixos, less what it does not need, and with sshd, so that
# `ssh moeleak@nixos.orb.local` works besides `ssh orb`. The Mac's sing-box
# carries its traffic. Deployed from inside it, where the Mac's files are at
# the same paths:
#   nixos-rebuild switch --sudo --flake /Users/lolimaster/Projects/flakes#LoliIsland-Orb
{
  lib,
  modulesPath,
  pkgs,
  ...
}:
{
  imports = [ "${modulesPath}/virtualisation/lxc-container.nix" ];

  my = {
    services.sing-box = null;
    services.openssh = { };
  };

  # moeleak, with the UID of the Mac's user (lolimaster), so that the Mac's
  # files it sees are its own. OrbStack logs in as it (`orb`, `ssh orb`)
  # after `orb config set machine.nixos.username moeleak` on the Mac.
  users = {
    mutableUsers = false;
    groups.orbstack.gid = 67278;
    users.moeleak = {
      uid = 501;
      # A normal user, but isNormalUser takes no UID under 1000.
      isSystemUser = true;
      group = "users";
      extraGroups = [
        "wheel"
        "orbstack"
      ];
      createHome = true;
      home = "/home/moeleak";
      homeMode = "700";
      # With the prompt (starship) of modules/common/programs/fish.nix.
      shell = pkgs.fish;
      openssh.authorizedKeys.keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMz+2frjnWmRB86/XlWOaPLxSWnQRIAwf7x83v8xTaHw i@leak.moe"
      ];
    };
  };
  security.sudo.wheelNeedsPassword = false;

  # It always is a container: starship need not say so on every prompt
  # (`⬢ [Systemd]`).
  home-manager.users.moeleak.programs.starship.settings.container.disabled = true;

  # eth0 by DHCP, and names from OrbStack's resolver.
  networking = {
    useDHCP = false;
    useHostResolvConf = false;
    resolvconf.enable = false;
  };
  services.resolved.enable = false;
  environment.etc."resolv.conf".source = "/opt/orbstack-guest/etc/resolv.conf";
  systemd.network = {
    enable = true;
    networks."50-eth0" = {
      matchConfig.Name = "eth0";
      networkConfig = {
        DHCP = "ipv4";
        IPv6AcceptRA = true;
      };
      linkConfig.RequiredForOnline = "routable";
    };
  };

  # OrbStack's commands in PATH, and the Mac's SSH agent (before any Host
  # block, which would otherwise scope the Include).
  environment.shellInit = ''
    . /opt/orbstack-guest/etc/profile-early
    . /opt/orbstack-guest/etc/profile-late
  '';
  programs.ssh.extraConfig = lib.mkBefore "Include /opt/orbstack-guest/etc/ssh_config";

  # No systemd watchdogs, as OrbStack has it.
  systemd.services =
    lib.genAttrs [
      "systemd-hostnamed"
      "systemd-homed"
      "systemd-importd"
      "systemd-journal-remote"
      "systemd-journal-upload"
      "systemd-journald"
      "systemd-journald@"
      "systemd-localed"
      "systemd-logind"
      "systemd-machined"
      "systemd-networkd"
      "systemd-nspawn@"
      "systemd-oomd"
      "systemd-portabled"
      "systemd-timedated"
      "systemd-timesyncd"
      "systemd-udevd"
      "systemd-userdbd"
    ] (_: { serviceConfig.WatchdogSec = 0; });

  # It runs x86_64 binaries too, through OrbStack.
  nix.settings.extra-platforms = [
    "x86_64-linux"
    "i686-linux"
  ];

  time.timeZone = "Asia/Shanghai";
  system.stateVersion = "27.05";
}
