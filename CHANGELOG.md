# Changelog

## v1.0.0 - 2026-12-04

First release as a standalone tool (previously part of linux-helper).

### Added
- Install with one command: system-wide to `/opt/diskmon` (linked as `/usr/local/bin/diskmon`) or per user to `~/.local/diskmon`.
- Bash and POSIX `sh` builds; the installer picks one and verifies its SHA-256 checksum.
- `-U` to update; running diskmon services are restarted on the new version.
- `ls` shows current usage and each service's state.

### Changed
- Commands are now `add NAME`, `ls` and `rm NAME` (were `-a`, `-l` and `-rm`). `-x` and its options are unchanged.
- Logs go to the journal only (`journalctl -u diskmon@NAME`); no more `/var/log/diskmon/NAME.log`, which grew without limit.
- Stopping `-x` or a service takes effect immediately, instead of after the current interval.
- Running `diskmon` without arguments shows help (used to list services; use `diskmon ls`).

### Compatibility
- Services created by the previous diskmon keep running, and `ls`/`rm` manage them.
