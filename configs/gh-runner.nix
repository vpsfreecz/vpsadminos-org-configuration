{
  config,
  lib,
  pkgs,
  ...
}:
let
  runnerUser = config.services.github-runners.runner.user;
  runnerGroup = config.services.github-runners.runner.group;
  testStateCache = "github-runner-test-state";
  # OsVm and livepatch profiles construct Unix socket names below this path.
  testStateRoot = "/ci";
  gcThreshold = 60;
  # Keep the privileged collector independent of the runner's HOME and PATH.
  checkStore = lib.concatStringsSep " " [
    "+${pkgs.coreutils}/bin/env"
    "-i"
    "HOME=/root"
    "PATH=${pkgs.coreutils}/bin"
    "${pkgs.bash}/bin/bash"
    "${./gh-runner/nix-gc.bash}"
    "/nix/store"
    (toString gcThreshold)
    "${config.nix.package.out}/bin/nix-collect-garbage"
  ];
in
{
  nix.settings = {
    substituters = [ "https://cache.vpsadminos.org" ];
    trusted-public-keys = [ "cache.vpsadminos.org:wpIJlNZQIhS+0gFf1U3MC9sLZdLW3sh5qakOWGDoDrE=" ];
  };

  systemd.tmpfiles.rules = [
    "d /nix/var/nix/gcroots/per-user/${runnerUser} 0755 ${runnerUser} ${runnerGroup} -"
  ];

  networking.firewall.extraCommands = ''
    # socket network for vpsAdminOS test-runner
    iptables -A nixos-fw -m pkttype --pkt-type multicast -p udp --dport 10000:30000 -j ACCEPT
  '';

  services.github-runners.runner = {
    enable = true;
    tokenFile = "/private/gh-runner/token.txt";
    url = "https://github.com/vpsfreecz";
    runnerGroup = "vpsAdminOS runners";
    extraEnvironment = {
      TEST_STATE_ROOT = testStateRoot;
    };
    extraPackages = with pkgs; [
      gnumake
      openssh
      util-linux
    ];
    user = "github-runner";
    group = "github-runner";
    serviceOverrides = {
      # One job per systemd invocation. Keep the persistent GitHub registration
      # (including runner labels) while systemd reaps leftover VM processes.
      ExecStart = lib.mkForce "${config.services.github-runners.runner.package}/bin/Runner.Listener run --startuptype service --once";
      ExecStartPre = lib.mkBefore [
        # The stock token-preparation step creates .current-token later, so
        # these checks must run outside its required mount namespace.
        "+${pkgs.bash}/bin/bash ${./gh-runner/check-cgroup.bash} %n"
        checkStore
      ];
      Restart = lib.mkForce "always";
      RestartSec = "5s";
      KillMode = "control-group";
      # Collecting a large store can take longer than the host's 15 minute default.
      TimeoutStartSec = "45min";
      TimeoutStopSec = "30s";
      # The shared test-state actions retain unpublished evidence on disk.
      CacheDirectory = testStateCache;
      CacheDirectoryMode = "0700";
      BindPaths = [ "/var/cache/${testStateCache}:${testStateRoot}" ];

      # Allow access to /dev/kvm
      PrivateDevices = false;
      ReadWritePaths = [
        "/nix/var/nix/gcroots/per-user/${runnerUser}"
      ];

      # Permissions for virtiofsd
      RestrictNamespaces = false;
      NoNewPrivileges = false;
      PrivateUsers = false;
      SystemCallFilter = [
        ""
      ];
    };
  };

  users = {
    users.github-runner = {
      isSystemUser = true;
      shell = pkgs.bash;
      group = "github-runner";
      subUidRanges = [
        {
          count = 65536;
          startUid = 100000;
        }
      ];
    };

    groups.github-runner = { };
  };
}
