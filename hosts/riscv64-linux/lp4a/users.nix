{ pkgs, ... }:
let
  publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMz+2frjnWmRB86/XlWOaPLxSWnQRIAwf7x83v8xTaHw i@leak.moe";
in
{
  users.users."moeleak" = {
    isNormalUser = true;
    home = "/home/moeleak";
    # Plain fish: the prompt and helpers of modules/common/programs/fish.nix
    # are Home Manager's, which this host leaves out (my.home = null).
    shell = pkgs.fish;
    extraGroups = [
      "users"
      "wheel"
      "docker"
      "video"
    ];
    openssh.authorizedKeys.keys = [ publicKey ];
  };

  users.users."junzhema" = {
    isNormalUser = true;
    home = "/home/junzhema";
    extraGroups = [
      "users"
      "docker"
    ];
    openssh.authorizedKeys.keys = [ publicKey ];
  };

  users.users.root.openssh.authorizedKeys.keys = [ publicKey ];

  users.groups = {
    docker = { };
  };
}
