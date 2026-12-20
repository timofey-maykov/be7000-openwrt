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
| Clang | In-tree C modules using the 7.3.8 source and profile from 1.6.4, with an explicit compatibility warning for the mtdconcat header order |
| Beam | Layout and rollback fixtures, slot storage, APK solver, sysupgrade and ABI handling, extroot and Wi-Fi on an isolated 1.6.8 filesystem, plus setup and reclaim when present |

For a local run use `bash scripts/review/run.sh Semgrep .` or replace Semgrep
with the check name above. ShellCheck accepts a third argument for the base
commit and defaults to the first parent. Beam and Clang need native ARM64 Docker
and download checksum-verified inputs. Run untrusted revisions on disposable
runners. Never launch the inner test scripts directly on a router.

These checks do not build a release or measure radio performance.
