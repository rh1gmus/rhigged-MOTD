#!/usr/bin/env bash
# l33t-motd :: shared library
# Sourced by every /etc/update-motd.d/*-l33t-* module. Not executable on its own.
# shellcheck disable=SC2034  # vars are consumed by the modules that source this

# pam_motd runs us with a near-empty environment; pin a UTF-8 locale so string
# widths, box-drawing glyphs and numfmt decimals behave the same everywhere.
export LC_ALL=C.UTF-8
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

# ---------------------------------------------------------------- defaults --
L33T_THEME="matrix"          # matrix | cyber | amber | ice | blood
L33T_BANNER_ENGINE="figlet"  # figlet | toilet | none
L33T_FONT="slant"            # figlet: slant, small, standard, big, shadow ...
                             # toilet: future, pagga, smblock, mono9 ...
L33T_BANNER_TEXT=""          # empty = short hostname
L33T_ROLE=""                 # optional role tag shown in the status strip, e.g. "dev // graylog"
L33T_WIDTH=66                # width of section rules
L33T_BAR_WIDTH=22            # width of usage bars
L33T_WARN_PCT=70             # bar turns yellow at this %
L33T_CRIT_PCT=90             # bar turns red at this %
L33T_SHOW_PORTS=1            # list listening TCP ports in the net section
L33T_MAX_PORTS=12
L33T_MAX_DISKS=6
L33T_DISK_EXCLUDE_TYPES="tmpfs devtmpfs squashfs overlay efivarfs ramfs fuse.snapfuse nsfs"
L33T_SHOW_QUOTE=1
L33T_QUOTES_FILE="/etc/l33t-motd.quotes"   # optional, one quote per line
L33T_TIMEOUT=2               # seconds allowed for docker / fail2ban queries

L33T_CONF="${L33T_CONF:-/etc/l33t-motd.conf}"
# shellcheck source=/dev/null
[ -r "$L33T_CONF" ] && . "$L33T_CONF"
[ -n "${L33T_THEME_OVERRIDE:-}" ] && L33T_THEME="$L33T_THEME_OVERRIDE"

# ------------------------------------------------------------------ colour --
fg() { printf '\033[38;5;%sm' "$1"; }
C_RST=$'\033[0m'
C_B=$'\033[1m'

case "$L33T_THEME" in
  cyber) L33T_GRAD=(201 165 129 93 63 51); ACC=51;  ACC2=201; DIMC=60  ;;
  amber) L33T_GRAD=(220 214 208 202 166 130); ACC=214; ACC2=172; DIMC=94 ;;
  ice)   L33T_GRAD=(195 159 123 87 45 39 33); ACC=45; ACC2=159; DIMC=67 ;;
  blood) L33T_GRAD=(224 210 203 196 160 124 88); ACC=203; ACC2=160; DIMC=95 ;;
  *)     L33T_GRAD=(156 120 84 48 41 35 29); ACC=46; ACC2=34; DIMC=65 ;;
esac

C_ACC=$(fg "$ACC")
C_ACC2=$(fg "$ACC2")
C_DIM=$(fg 244)
C_FAINT=$(fg "$DIMC")
C_TXT=$(fg 252)
C_OK=$(fg 46)
C_WARN=$(fg 220)
C_CRIT=$(fg 196)

# ----------------------------------------------------------------- helpers --
have() { command -v "$1" >/dev/null 2>&1; }

# visible length of a string that may contain ANSI colour codes
vlen() { local s; s=$(printf '%s' "$1" | sed 's/\x1b\[[0-9;]*m//g'); printf '%d' "${#s}"; }

# pad STRING WIDTH  (ANSI-aware left-justify)
pad() { local n; n=$(( $2 - $(vlen "$1") )); (( n < 1 )) && n=1; printf '%s%*s' "$1" "$n" ''; }

# repeat CHAR N
rep() { local s; printf -v s '%*s' "$2" ''; printf '%s' "${s// /$1}"; }

# l33tify decorative text (never use on real data)
leet() { printf '%s' "$1" | sed 'y/aAeEiIoO/44331100/'; }

# section HEXNUM TITLE  ->   ▌ 0x02 :: SYS.CORE ───────────────
section() {
  local num="$1" title="$2" head fill
  head=" ▌ 0x${num} :: ${title} "
  fill=$(( L33T_WIDTH - ${#head} )); (( fill < 3 )) && fill=3
  printf '\n%s ▌%s %s0x%s%s %s::%s %s%s%s %s%s%s\n' \
    "$C_ACC$C_B" "$C_RST" "$C_FAINT" "$num" "$C_RST" "$C_DIM" "$C_RST" \
    "$C_ACC$C_B" "$title" "$C_RST" "$C_FAINT" "$(rep '─' "$fill")" "$C_RST"
}

# kv LABEL VALUE...
kv() {
  local label="$1"; shift
  printf '   %s%-9s%s %s\n' "$C_DIM" "$label" "$C_RST" "$*"
}

# colour for a percentage
pct_color() {
  local p=${1%.*}
  if   (( p >= L33T_CRIT_PCT )); then printf '%s' "$C_CRIT"
  elif (( p >= L33T_WARN_PCT )); then printf '%s' "$C_WARN"
  else printf '%s' "$C_ACC"; fi
}

# bar PCT [WIDTH]  ->  ▕██████░░░░░░░░▏
bar() {
  local p=${1%.*} w=${2:-$L33T_BAR_WIDTH} f e c
  (( p < 0 )) && p=0; (( p > 100 )) && p=100
  f=$(( (p * w + 50) / 100 )); e=$(( w - f ))
  c=$(pct_color "$p")
  printf '%s▕%s%s%s%s%s▏%s' "$C_FAINT" "$c" "$(rep '█' "$f")" "$C_FAINT" "$(rep '░' "$e")" "$C_FAINT" "$C_RST"
}

# pctfmt PCT -> coloured, right-aligned "61.9%"
pctfmt() { printf '%s%5s%%%s' "$(pct_color "$1")" "$1" "$C_RST"; }

# human BYTES
human() { numfmt --to=iec --suffix=B --format='%.1f' "$1" 2>/dev/null || printf '%sB' "$1"; }

# ago SECONDS -> 3d 4h / 5h 12m / 7m
ago() {
  local s=$1 d h m
  d=$(( s / 86400 )); h=$(( s % 86400 / 3600 )); m=$(( s % 3600 / 60 ))
  if   (( d > 0 )); then printf '%dd %dh' "$d" "$h"
  elif (( h > 0 )); then printf '%dh %dm' "$h" "$m"
  else printf '%dm' "$m"; fi
}

# status tags
tag_ok()   { printf '%s[ %s ]%s' "$C_OK"   "${1:-0K}" "$C_RST"; }
tag_warn() { printf '%s[ %s ]%s' "$C_WARN" "${1:-W4RN}" "$C_RST"; }
tag_crit() { printf '%s%s[ %s ]%s' "$C_CRIT" "$C_B" "${1:-CR1T}" "$C_RST"; }
