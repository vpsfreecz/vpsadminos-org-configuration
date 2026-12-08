{
  config,
  pkgs,
  lib,
  confLib,
  ...
}:
{
  imports = [
    ../../../environments/base.nix
    ../../../profiles/ct.nix
    ../../../configs/gh-runner.nix
  ];

  services.github-runners.runner = {
    name = "gh-runner5.int.vpsadminos.org";

    # Reserve this Intel runner for livepatch qualification. Without the default
    # self-hosted/OS/architecture labels, generic CI jobs cannot be scheduled here.
    noDefaultLabels = true;
    extraLabels = [ "intel-kvm" ];
  };

  system.stateVersion = "26.05";
}
