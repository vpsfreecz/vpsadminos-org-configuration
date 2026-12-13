# Porting the vpsadminos.org configuration

## Select the target inputs

Read the target release in both manuals, including the migration notes for
the services and packages used here. If the port needs changes to the OS,
container profile, or ISO build upstream, follow the vpsAdminOS guide there.
[NixOS release notes](https://nixos.org/manual/nixos/stable/release-notes) ·
[Nixpkgs release notes](https://nixos.org/manual/nixpkgs/stable/release-notes) ·
[vpsAdminOS porting guide](https://github.com/vpsfreecz/vpsadminos/blob/staging/PORTING.md)

Start in a clean feature worktree and enter the pinned Confctl shell.

```shell
nix develop
confctl inputs channel ls
```

`nixos-stable` maps the `nixpkgs` role to the root `nixpkgs` input and its
`nixos-<release>` branch. `os-staging` maps the `vpsadminos` role to the root
`vpsadminos` input on `staging`. Its `nixpkgs` follows the root `nixpkgs`,
so changing the root also changes the Nixpkgs used by that OS input. Check
the affected machine's channel list and any overrides. When reading the
lock, resolve the input names through the root node's `inputs` mapping.
[Input declarations](flake.nix) · [Lock](flake.lock)

To refresh an input within its configured branch, run the applicable channel
command. Run the OS update only when the port needs a different OS revision.

```shell
confctl inputs channel update --forward-only --commit --no-changelog nixos-stable nixpkgs
confctl inputs channel update --forward-only --commit os-staging vpsadminos
```

To move to a new NixOS release branch, edit `inputs.nixpkgs.url` in `flake.nix`
and regenerate the lock through the root input command. The channel command
evaluates the flake against the old lock before it updates anything.

```shell
confctl inputs update nixpkgs
```

Review and commit the release branch declaration and generated lock together.
Check the locked revisions and the follow. Confirm that the lock diff is
limited to the intended input graph. Use the repository's normal Overcommit
hooks.

## Port and verify the affected systems

Follow the affected host configurations under `cluster/` through their
imports. Update renamed and removed options, check changed defaults, and
adapt local modules, configurations and package overrides to the target
APIs. Preserve `system.stateVersion` during the input update. For an OS pin
change, check the container profile and the affected ISO or documentation
builds as well as their NixOS services.
[Container profile](profiles/ct.nix) · [ISO configuration](cluster/org.vpsadminos/int.iso/config.nix) ·
[Documentation configuration](cluster/org.vpsadminos/int.www/config.nix)

Confirm the exact Confctl selector before evaluating or building. For a proxy
change, use the proxy's system derivation and the normal Confctl build.

```shell
confctl ls org.vpsadminos/proxy
nix eval --raw .#confctl --apply \
  'c: c.toplevel.${c.machineKeys."org.vpsadminos/proxy"}.drvPath'
confctl build org.vpsadminos/proxy
```

Select the actual affected hosts. For example, use `org.vpsadminos/int.cache`
for `nix-serve` changes, and use an affected runner for changes to the shared
runner configuration. Read the evaluation output and build logs even on
success. Resolve port-related warnings and rerun the affected checks.
[Cache configuration](cluster/org.vpsadminos/int.cache/config.nix) ·
[Runner checks](configs/gh-runner/README.md)

Smoke-test startup and the affected service path with the candidate. For a
cache or proxy change, check that Nginx accepts the generated configuration
and that a client can fetch cache metadata for a known store path through the
proxy. For an ISO publication change, check that the served latest ISO and
checksum refer to the same image. Use a disposable target where practical.
[Proxy configuration](cluster/org.vpsadminos/proxy/config.nix) ·
[ISO publication](cluster/org.vpsadminos/int.iso/config.nix)

## Deployment and rollback

Plan activation separately from the build. Confctl `deploy ... dry-activate`
is a target operation that can build and copy a closure. For an approved
rollout, keep the previous working generation and check whether any service
changes its persisted state before relying on rollback. Use a small first
batch and confirm startup and service behavior before continuing. Drain an
affected runner before activation or rollback.
[Runner operations](configs/gh-runner/README.md)
