# GitHub runner job cleanup

The runners serve both vpsAdmin and vpsAdminOS. Each listener accepts one
job with `--once`. When the listener exits, systemd signals the processes in
its service cgroup and gives them 30 seconds to exit before sending SIGKILL.
This covers detached test-runner workers, QEMU guests and virtiofsd helpers,
including when GitHub skips a canceled workflow's cleanup steps. The Nix
daemon runs in its own service.

Before starting another listener, the service checks its cgroup for surviving
processes. If a process is stuck, the journal names its PID and cgroup and the
service retries after five seconds. Inspect the service with
`journalctl -u github-runner-runner.service`.

Once the cgroup is clear, the service checks the filesystem containing
`/nix/store`. At 60% usage or higher it runs `nix-collect-garbage` once before
connecting to GitHub. Below 60% it leaves cached paths available for reuse.
Checking at each start gives the collector time to run even when jobs queue
up back to back.

The journal shows usage before and after collection. If the check or
collection fails, systemd retries startup after five seconds. If usage
stays at or above 60% after a successful collection, the runner logs a
warning and starts. Check GC roots and retained test data on that host.
A single job can still exhaust the available space.

The NixOS runner module cleans its work directory at each service start.
The shared test-state actions use `/ci` inside the service. This bind mount
keeps QEMU socket paths short and stores files in
`/var/cache/github-runner-test-state` on the host. Unpublished test
evidence survives jobs and restarts there. After recovering evidence from an
interrupted job, an operator can remove that run's directory. The runner
keeps its registration and labels, and the Nix store is shared between jobs.

## Deployment and rollback

Drain one host at a time. Recover any needed evidence from the old
service's private `/tmp` before the first activation. Before switching or
rolling back, prevent the next listener from starting. For example,
use a temporary runtime drop-in
for `github-runner-runner.service` with `Restart=no`, an empty
`RestartForceExitStatus=` and a `ConditionPathExists=!` check on a drain
marker. Reload systemd and verify the overrides. Let the current `--once`
listener finish normally. An idle listener can still accept work before
a worker appears. Only stop it if new dispatch is blocked and no request
has been acknowledged or acquired. Otherwise wait for its normal exit.

Verify that the unit is inactive with no pending restart or remaining
processes. Stop the old GC timer if present and wait for any collection
to finish. Keep the start condition in place through activation. Check
the running system and system profile before removing the temporary
override and marker. Reload systemd, start the runner and verify the GC
decision and reconnection in the journal. If reverting to a generation
with a timer, verify that it is active again.

Run `bash configs/gh-runner/test.bash` to check the threshold and error paths
and `bash configs/gh-runner/test-job-cleanup.bash` from the checkout to exercise
the handoff using a local systemd user manager and cgroup v2. When upgrading
the runner package, check that its listener still supports `run --once` with
a persistent registration.
