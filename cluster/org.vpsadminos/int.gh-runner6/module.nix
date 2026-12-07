{ config, ... }:
{
  cluster."org.vpsadminos/int.gh-runner6" = rec {
    spin = "nixos";
    inputs.channels = [
      "nixos-stable"
      "os-staging"
    ];
    host = {
      name = "gh-runner6";
      domain = "int.vpsadminos.org";
    };
    addresses.primary = {
      address = "172.16.4.42";
      prefix = 32;
    };
    services = {
      nix-serve = { };
      node-exporter = { };
    };
    tags = [
      "target"
      "gh-runner"
    ];
  };
}
