#!/usr/bin/env bash
# l33t-motd installer
#   sudo ./install.sh              install / upgrade
#   sudo ./install.sh --uninstall  remove and restore the stock Ubuntu MOTD
#   sudo ./install.sh --no-deps    install without apt-get (banner falls back to plain text if figlet is missing)
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
MOTD_D=/etc/update-motd.d
LIB_D=/usr/local/lib/l33t-motd
STATE_D=/var/lib/l33t-motd
CONF=/etc/l33t-motd.conf

# Stock modules that l33t-motd replaces. Anything NOT listed here keeps running,
# so one-off notices (e.g. 93-cve-cloud-init, 95-hwe-eol, 98-fsck-at-reboot,
# 92-unattended-upgrades, 85-fwupd) still show up between our sections and footer.
REPLACED=(
  00-header
  10-help-text
  50-landscape-sysinfo
  50-motd-news
  88-esm-announce
  90-updates-available
  91-contract-ua-esm-status
  91-release-upgrade
  98-reboot-required
)

[ "$(id -u)" -eq 0 ] || { echo "run as root (sudo $0)"; exit 1; }

# Both directions work from the REPLACED list, so running install or uninstall
# any number of times converges on the same state.
# dpkg-statoverride (not chmod) keeps the -x bit off across package upgrades;
# a plain chmod is undone the next time base-files / update-notifier update.
disable_stock() {
  mkdir -p "$STATE_D"
  for m in "${REPLACED[@]}"; do
    f="$MOTD_D/$m"
    [ -e "$f" ] || continue
    cur=$(dpkg-statoverride --list "$f" 2>/dev/null || true)
    if [ -z "$cur" ]; then
      dpkg-statoverride --update --add root root 0644 "$f"
      echo "  [-] disabled $m"
    elif [ "$cur" = "root root 644 $f" ] || [ "$cur" = "root root 0644 $f" ]; then
      echo "  [=] $m already disabled"
    else
      echo "  [!] $m has a foreign statoverride ($cur); leaving it alone"
    fi
  done
  # stop motd-news from fetching ads/news on a timer
  if [ -f /etc/default/motd-news ] && grep -q '^ENABLED=1' /etc/default/motd-news; then
    sed -i 's/^ENABLED=1/ENABLED=0/' /etc/default/motd-news
    touch "$STATE_D/motd-news-was-enabled"
  fi
}

restore_stock() {
  for m in "${REPLACED[@]}"; do
    f="$MOTD_D/$m"
    cur=$(dpkg-statoverride --list "$f" 2>/dev/null || true)
    # only remove overrides that look like ours
    if [ "$cur" = "root root 644 $f" ] || [ "$cur" = "root root 0644 $f" ]; then
      dpkg-statoverride --remove "$f" >/dev/null
      [ -e "$f" ] && chmod 0755 "$f"
      echo "  [+] restored $m"
    fi
  done
  if [ -f "$STATE_D/motd-news-was-enabled" ] && [ -f /etc/default/motd-news ]; then
    sed -i 's/^ENABLED=0/ENABLED=1/' /etc/default/motd-news
  fi
}

if [ "${1:-}" = "--uninstall" ]; then
  echo ">> removing l33t-motd"
  rm -f "$MOTD_D"/*-l33t-* /usr/local/bin/l33t-motd
  rm -rf "$LIB_D"
  restore_stock
  rm -rf "$STATE_D"
  echo "  [i] left $CONF in place (delete it yourself if you want)"
  echo ">> done. stock MOTD restored."
  exit 0
fi

echo ">> installing l33t-motd"
if [ "${1:-}" != "--no-deps" ] && ! command -v figlet >/dev/null; then
  echo "  [*] installing figlet"
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq figlet >/dev/null || echo "  [!] figlet install failed; banner will be plain text"
fi

install -d -m 0755 "$LIB_D"
install -m 0644 "$SRC/lib/l33t-motd/lib.sh" "$LIB_D/lib.sh"
for m in "$SRC"/update-motd.d/*-l33t-*; do
  install -m 0755 "$m" "$MOTD_D/$(basename "$m")"
  echo "  [+] $(basename "$m")"
done
install -m 0755 "$SRC/bin/l33t-motd" /usr/local/bin/l33t-motd
if [ ! -f "$CONF" ]; then
  install -m 0644 "$SRC/l33t-motd.conf" "$CONF"
  echo "  [+] $CONF"
else
  echo "  [=] kept existing $CONF"
fi

disable_stock

echo ">> done. preview with:  sudo l33t-motd"
