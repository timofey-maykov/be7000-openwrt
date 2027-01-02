# Firmware review

Open or update a pull request against main or a release branch. CodeRabbit provides
advice. The human owner still decides whether to merge. GitHub may require a
maintainer to approve workflows from a first-time fork contributor.

To retest an existing pull request, choose Actions → Firmware review → Run workflow
on main and enter the PR number. This tests GitHub's merge ref with controls from
main. Check the two parent hashes in the job log before relying on results.
A manual run appears in Actions separately from the PR checks. A conflicting
or closed PR may have no merge ref. Request a fresh CodeRabbit review with
`@coderabbitai full review` in the PR conversation.

| Check | Coverage |
| --- | --- |
| ShellCheck | Changed Bash and shell files, including extensionless services, warning level and above |
| actionlint | Actions workflows, allowing the existing concurrency queue syntax and legacy lint exceptions in run.sh |
| Semgrep | Local rules for package installation, downloaded scripts, broad cleanup, kernel C and LuCI, excluding test fixtures |
| Clang | Linux 7.3.10 with the Slim kernel preparation steps and config, actual C modules, ath12k DBR and MHI regression tests |
| Beam | Latest stable release (pinned 1.6.11 and 1.6.12 during rollout), including the APK solver, storage, rollback, extroot, Wi-Fi and rejection of the legacy 1.6.8 kernel |

Beam downloads the latest universal image and verifies its pinned SHA-256,
release version and module tree. Update these pins in beam.sh when promoting
a release. A changed image fails verification before extraction. Only the
upgrade compatibility check reads the 1.6.8 release and module metadata.

The published 1.6.4 source archive is the starting point for Clang.
The shared kernel preparation script applies the verified Linux increments
and firmware patches before analysis. Update the increments and kernel
version check with the firmware recipe when moving to another kernel.

For a local run use `bash scripts/review/run.sh Semgrep .` or replace Semgrep
with the check name above. ShellCheck accepts a third argument for the base
commit and defaults to the first parent. Beam and Clang need native ARM64 Docker
and download checksum-verified inputs. Run untrusted revisions on disposable
runners. Never launch the inner test scripts directly on a router.

These checks do not build a release or measure radio performance.

Beam Review can dispatch this workflow on main for an open, non-draft PR.
The app must supply both expected commit IDs. The workflow verifies the
current main commit, the PR head and both parents of the fetched merge.
A stale request fails before any candidate scripts run. The token for
checking PR metadata is limited to the revision job. Test jobs have
read-only contents access and use controls from the pinned main commit.
A conflict needs a human rebase. An isolated userspace check on the PR
files alone cannot certify a merge. Only the maintainer merges changes.
