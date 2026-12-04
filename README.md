# diskmon

Watch the disk usage of a path and log a warning when it passes a threshold, as a systemd service per path.

```
$ diskmon ls
NAME  PATH  USED  WARN  EVERY  STATE
root  /      42%   85%  1h     active
var   /var   91%   80%  5m     active

$ journalctl -u diskmon@var
... diskmon[812]: 2026-12-04 16:30:00 +0700 - WARN : /var: 91% used (threshold 80%)
```

## Install

System-wide (installs to `/opt/diskmon`, available to all users as `diskmon`):

```sh
curl -fsSL https://github.com/zharfanug/diskmon/releases/latest/download/install.sh | sudo sh
```

Current user only (installs to `~/.local/diskmon`; services still need root):

```sh
curl -fsSL https://github.com/zharfanug/diskmon/releases/latest/download/install.sh | sh
```

No curl? Use `wget -qO- <url> | sh` instead.

The installer uses the bash build when bash is available and the POSIX `sh` build otherwise, and verifies the download against its published SHA-256 checksum. Services need systemd. `-x` works anywhere.

## Usage

```
diskmon add NAME [-f PATH] [-t THRESHOLD] [-i INTERVAL]
diskmon ls
diskmon rm NAME
diskmon -x [-f PATH] [-t THRESHOLD] [-i INTERVAL]
```

| Command | Description |
|---|---|
| `add NAME` | Create (or replace) and start service `diskmon@NAME` (root) |
| `ls` | List services with current usage and state |
| `rm NAME` | Stop and remove service `diskmon@NAME` (root) |
| `-x` | Run the check loop in the foreground (Ctrl-C to stop). It's exactly what a service runs, so it also works as a dry run |

| Setting | Description |
|---|---|
| `-f PATH` | Path to check (default `/`) |
| `-t THRESHOLD` | Warn at this usage percent, 1–100 (default `85`) |
| `-i INTERVAL` | How often: a number with an optional `s`, `m`, `h` or `d` (default `1h`; a plain number means seconds) |

| Option | Description |
|---|---|
| `-U` | Update to the latest release, and restart running diskmon services on the new version |
| `-v`, `--version` | Show version |
| `-h`, `--help` | Show help |

`NAME` may contain letters, digits, `_` and `-`.

### Examples

```sh
diskmon -x -f /var -t 80 -i 5s        # try it in the foreground first
sudo diskmon add var -f /var -t 80 -i 5m
sudo diskmon add root                 # / at 85%, hourly
diskmon ls
journalctl -u diskmon@var -f          # follow its log
sudo diskmon rm var
```

Every check is logged. Checks at or above the threshold are logged as `WARN`, so you can filter for them, e.g. `journalctl -u 'diskmon@*' | grep WARN`. Services are enabled, so they start again after a reboot.

## Update

```sh
sudo diskmon -U   # system-wide install
diskmon -U        # current-user install
```

Running services are restarted on the new version automatically (when updated as root).

## Uninstall

```sh
sudo diskmon rm NAME                          # for each service, see: diskmon ls
sudo rm -rf /opt/diskmon /usr/local/bin/diskmon   # system-wide
rm -rf ~/.local/diskmon                       # current user
```

## License

[GPL-3.0-or-later](LICENSE)
