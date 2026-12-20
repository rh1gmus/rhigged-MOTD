# rhigged-MOTD

Dynamic, themed MOTD for Ubuntu servers (installs as `l33t-motd`). It replaces the
stock `update-motd.d` modules and renders live system state on every login (~0.3s).

![matrix theme](docs/motd-matrix.png)

<details><summary>cyber and amber themes</summary>

![cyber and amber themes](docs/motd-themes-cyber-amber.png)

</details>

Tested on Ubuntu 24.04 LTS. Needs bash, iproute2 and coreutils; figlet is optional.

## Install

```bash
git clone https://github.com/rh1gmus/rhigged-MOTD.git && cd rhigged-MOTD
sudo ./install.sh          # installs figlet if missing; --no-deps to skip
sudo l33t-motd             # preview without logging out
```

Uninstall (restores the stock Ubuntu MOTD exactly):

```bash
sudo ./install.sh --uninstall
```

## Sections

| Module | Shows |
|---|---|
| `10-l33t-banner` | figlet hostname with a gradient, OS, kernel, arch, platform (DO/AWS/GCP/VM), uptime, optional role tag |
| `20-l33t-sysinfo` | CPU, load (as a % of cores), memory, swap, real filesystems, process count plus zombies with parent PID, logged-in users |
| `30-l33t-net` | global IPv4/IPv6 per interface tagged pub/lan, default gateway, listening TCP ports (yellow = exposed, dim = localhost only) |
| `40-l33t-services` | failed systemd units, Docker up/total plus down or unhealthy containers, fail2ban bans per jail, sshd failed-auth count over 24h |
| `50-l33t-updates` | pending and security updates, locked ESM fixes, new LTS release, reboot-required (with how long and which packages), last apt sync |
| `99-l33t-footer` | random one-liner and sign-off |

Docker, fail2ban and journal queries are wrapped in `timeout` so a hung daemon can't stall logins.
Update counts come from the same caches the stock scripts read, so apt is never run at login.

## What gets disabled

Disabled through `dpkg-statoverride` (so package upgrades don't re-enable them):
`00-header 10-help-text 50-landscape-sysinfo 50-motd-news 88-esm-announce
90-updates-available 91-contract-ua-esm-status 91-release-upgrade 98-reboot-required`.
`motd-news` fetching is also turned off.

Everything else keeps running, so one-off notices such as `93-cve-cloud-init`, `95-hwe-eol`,
`98-fsck-at-reboot`, `92-unattended-upgrades` and `85-fwupd` still show up between the
patch section and the footer.

`Last login:` comes from sshd (`PrintLastLog`), not the MOTD, so it is unchanged.

## Configure

Edit `/etc/l33t-motd.conf`, then run `sudo l33t-motd` to preview:

- `L33T_THEME`: `matrix` `cyber` `amber` `ice` `blood`
- `L33T_FONT`: figlet font (`slant`, `small`, `standard`, `big`, `smslant` ...); set `L33T_BANNER_ENGINE=toilet` for toilet fonts like `future` and `pagga`
- `L33T_ROLE`: tag under the banner, e.g. `"dev // graylog sandbox"`
- `L33T_WARN_PCT` / `L33T_CRIT_PCT`: thresholds for yellow and red bars
- `L33T_SHOW_PORTS`, `L33T_MAX_PORTS`, `L33T_MAX_DISKS`, `L33T_DISK_EXCLUDE_TYPES`
- `/etc/l33t-motd.quotes`: one quote per line, replaces the built-in footer quotes

One-off previews: `l33t-motd --theme cyber`, or `l33t-motd --themes` to see the banner in every theme.

## Fleet rollout

The installer is idempotent, so it is safe to push with Ansible, a loop over SSH, or cloud-init:

```bash
for h in dev01 dev02; do ssh $h 'git clone -q https://github.com/rh1gmus/rhigged-MOTD.git /tmp/rhigged-MOTD && sudo /tmp/rhigged-MOTD/install.sh'; done
```

Set a per-host `L33T_ROLE` or theme in `/etc/l33t-motd.conf`. Reinstalls leave an existing config alone.

## License

MIT. See [LICENSE](LICENSE).
