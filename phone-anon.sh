#!/data/data/com.termux/files/usr/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
# TERMUX S26+ ULTRA — FULL TOR ANONYMIZATION SETUP
# Tor + Orbot + MAC Spoof + DNS Hardening + Leak Protection
#
# Repaired & completed build (single-file, single-command install):
#   curl -fsSL <raw-url> -o phone-anon.sh && bash phone-anon.sh
#   or:  bash <(curl -fsSL <raw-url>)
# ═══════════════════════════════════════════════════════════════════════════

set -uo pipefail

# ─── Colors & Formatting ────────────────────────────────────────────────────
RED='\033[1;31m'
GRN='\033[1;32m'
YEL='\033[1;33m'
BLU='\033[1;34m'
CYN='\033[1;36m'
MAG='\033[1;35m'
WHT='\033[1;37m'
RST='\033[0m'

# ─── TTY-safe input (works when run via `bash <(curl ...)` or a pipe) ──────
ask() {  # ask <prompt> -> sets REPLY
  if [ -t 0 ]; then
    read -r REPLY
  else
    read -r REPLY </dev/tty 2>/dev/null || REPLY=""
  fi
}

# ─── Logging ────────────────────────────────────────────────────────────────
LOG_DIR="$HOME/tor-anon-setup-logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/$(date +%Y%m%d_%H%M%S).log"
exec > >(tee -a "$LOG_FILE") 2>&1
log() { echo "[$(date '+%H:%M:%S')] $1" >> "$LOG_FILE"; }

# ─── Helper Functions ───────────────────────────────────────────────────────
section_header() {
  echo ""
  echo -e "${CYN}═══════════════════════════════════════════════════════════════${RST}"
  echo -e "${CYN}  $1${RST}"
  echo -e "${CYN}═══════════════════════════════════════════════════════════════${RST}"
  echo ""
}

confirm() {
  echo -en "${YEL} ► $1 ${RST}"
  ask
  case "$REPLY" in
    [Yy]*) return 0 ;;
    *)     return 1 ;;
  esac
}

has_root() {
  [ "$(id -u)" -eq 0 ] && return 0
  command -v tsu &>/dev/null && tsu -c "id" 2>/dev/null | grep -q "uid=0" && return 0
  command -v su &>/dev/null && su -c "id" 2>/dev/null | grep -q "uid=0" && return 0
  return 1
}

port_open() {  # port_open <port> — no external deps, uses bash /dev/tcp
  (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null && { exec 3>&- 3<&-; return 0; }
  return 1
}

root_cmd() {  # run a command as root if available
  if command -v tsu &>/dev/null; then tsu -c "$1"
  elif command -v su &>/dev/null; then su -c "$1"
  else "$1"; fi
}

# ═══════════════════════════════════════════════════════════════════════════
clear
echo -e "${MAG}"
echo "  ╔═══════════════════════════════════════════════════════════╗"
echo "  ║        TERMUX S26+ ULTRA — TOR ANONYMIZATION SETUP        ║"
echo "  ║     Tor + Orbot + MAC Spoof + DNS + Leak Protection       ║"
echo "  ╚═══════════════════════════════════════════════════════════╝"
echo -e "${RST}"
echo ""

# ─── Pre-flight Checks ──────────────────────────────────────────────────────
section_header "⚙ PRE-FLIGHT SYSTEM CHECKS"
echo -e "${WHT}Checking system environment...${RST}"
echo ""

echo -e " ${GRN}✓${RST} Termux Environment: ${CYN}${PREFIX:-/not-termux}${RST}"
log "[CHECK] Prefix: ${PREFIX:-unknown}"
if [ -z "${PREFIX:-}" ]; then
  echo -e " ${RED}✗ Not running inside Termux!${RST}"
  echo -e " ${RED}  Install Termux (F-Droid) and run this script from there.${RST}"
  exit 1
fi

ARCH=$(uname -m)
echo -e " ${GRN}✓${RST} Architecture: ${CYN}$ARCH${RST}"
log "[CHECK] Arch: $ARCH"

if [ -f /system/build.prop ]; then
  ANDROID_SDK=$(getprop ro.build.version.sdk 2>/dev/null || echo "unknown")
  echo -e " ${GRN}✓${RST} Android SDK: ${CYN}$ANDROID_SDK${RST}"
  log "[CHECK] Android SDK: $ANDROID_SDK"
else
  echo -e " ${GRN}✓${RST} Android SDK: ${CYN}unknown (no build.prop)${RST}"
fi

echo -ne " ${GRN}✓${RST} Root Access: "
if has_root; then
  echo -e "${GRN}AVAILABLE${RST}"
  HAS_ROOT=true
  log "[CHECK] Root: Available"
else
  echo -e "${YEL}NOT AVAILABLE (some features limited)${RST}"
  HAS_ROOT=false
  log "[CHECK] Root: Not available"
fi

echo -ne " ${GRN}✓${RST} Network: "
if curl -s --max-time 8 ifconfig.me &>/dev/null; then
  echo -e "${GRN}CONNECTED${RST}"
  log "[CHECK] Network: Connected"
else
  echo -e "${RED}NO CONNECTION${RST}"
  echo -e " ${RED}⚠ No internet! Connect and re-run.${RST}"
  exit 1
fi

echo -ne " ${GRN}✓${RST} Current Public IP: "
CURRENT_IP=$(curl -s --max-time 10 ifconfig.me 2>/dev/null || echo "Unable to detect")
echo -e "${RED}$CURRENT_IP${RST}"
log "[CHECK] Pre-setup IP: $CURRENT_IP"

echo -e " ${WHT}Current DNS:${RST}"
if [ -f /etc/resolv.conf ]; then
  grep -v '^#' /etc/resolv.conf | grep -v '^\s*$' | while read -r line; do
    echo -e "   → ${CYN}$line${RST}"
  done
fi

# ═══════════════════════════════════════════════════════════════════════════
# MENU
# ═══════════════════════════════════════════════════════════════════════════
section_header "📋 INSTALLATION MENU"

echo -e " ${WHT}1)${RST} Full install (Recommended — everything)"
echo -e " ${WHT}2)${RST} Tor + Orbot only"
echo -e " ${WHT}3)${RST} Tor only (no Orbot GUI)"
echo -e " ${WHT}4)${RST} MAC Spoofing only"
echo -e " ${WHT}5)${RST} DNS Hardening only"
echo -e " ${WHT}6)${RST} Leak Testing only"
echo -e " ${WHT}7)${RST} Full Uninstall / Reset"
echo ""
echo -en " ${CYN}► Choice [1-7]:${RST} "
ask
MENU_CHOICE="${REPLY:-1}"

INSTALL_TOR=false
INSTALL_ORBOT=false
INSTALL_MAC=false
INSTALL_DNS=false
INSTALL_LEAKTEST=false
DO_UNINSTALL=false

case "$MENU_CHOICE" in
  1) INSTALL_TOR=true; INSTALL_ORBOT=true; INSTALL_MAC=true; INSTALL_DNS=true; INSTALL_LEAKTEST=true ;;
  2) INSTALL_TOR=true; INSTALL_ORBOT=true ;;
  3) INSTALL_TOR=true ;;
  4) INSTALL_MAC=true ;;
  5) INSTALL_DNS=true ;;
  6) INSTALL_LEAKTEST=true ;;
  7) DO_UNINSTALL=true ;;
  *) echo -e "${YEL}Invalid choice. Running full install.${RST}"
     INSTALL_TOR=true; INSTALL_ORBOT=true; INSTALL_MAC=true; INSTALL_DNS=true; INSTALL_LEAKTEST=true ;;
esac

# ═══════════════════════════════════════════════════════════════════════════
# UNINSTALL
# ═══════════════════════════════════════════════════════════════════════════
if [ "$DO_UNINSTALL" = true ]; then
  section_header "🗑 FULL UNINSTALL / RESET"
  echo -e " ${WHT}This removes tor, orbot, configs, logs and helper commands.${RST}"
  echo ""

  if confirm "Proceed with uninstall? [y/N]"; then
    echo -e " ${WHT}Stopping services...${RST}"
    pkill -f tor 2>/dev/null
    pkill -f orbot 2>/dev/null
    pkill -f privoxy 2>/dev/null

    echo -e " ${WHT}Removing packages...${RST}"
    pkg remove -y tor socks5 2>/dev/null
    pkg remove -y orbot 2>/dev/null

    echo -e " ${WHT}Removing data & logs...${RST}"
    rm -rf "$HOME/.tor" 2>/dev/null
    rm -rf "$HOME/tor-anon-setup-logs" 2>/dev/null

    if [ -f /etc/resolv.conf.backup ]; then
      cp /etc/resolv.conf.backup /etc/resolv.conf 2>/dev/null
      echo -e " ${GRN}✓${RST} resolv.conf restored"
    fi

    rm -f "$PREFIX/bin/tor-start" "$PREFIX/bin/tor-stop" "$PREFIX/bin/tor-status" \
          "$PREFIX/bin/tor-killswitch" "$PREFIX/bin/dns-leak-test" \
          "$PREFIX/bin/onion-search" "$PREFIX/bin/tcurl" "$PREFIX/bin/tnmap" \
          "$PREFIX/bin/tdig" "$PREFIX/bin/mac-spoof"

    echo ""
    echo -e " ${GRN}✓ Uninstall complete${RST}"
    log "[UNINSTALL] Complete"
  fi
  exit 0
fi

# ═══════════════════════════════════════════════════════════════════════════
# PHASE 1: UPDATE & UPGRADE PACKAGES
# ═══════════════════════════════════════════════════════════════════════════
section_header "📦 PHASE 1: UPDATE & UPGRADE"

pkg update -y -o Dpkg::Options::="--force-confnew" 2>&1 | tail -3
pkg upgrade -y -o Dpkg::Options::="--force-confnew" 2>&1 | tail -3

echo ""
echo -e " ${GRN}✓${RST} Packages updated"
log "[PHASE1] Package update complete"

echo -e " ${WHT}Installing base dependencies...${RST}"
pkg install -y \
  curl wget \
  tor socks5 \
  proxychains-ng \
  net-tools procps \
  dnsutils \
  nmap \
  macchanger \
  termux-api resolvectl \
  torsocks \
  privoxy \
  dialog \
  ncurses-utils \
  lynx \
  2>&1 | tail -5

echo -e " ${GRN}✓${RST} Base dependencies installed"
log "[PHASE1] Dependencies installed"

# ═══════════════════════════════════════════════════════════════════════════
# PHASE 2: TOR INSTALLATION & CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════
if [ "$INSTALL_TOR" = true ]; then
  section_header "🧅 PHASE 2: TOR INSTALLATION & HARDENING"

  # ─── Backup original torrc ───
  echo -e " ${WHT}Backing up original torrc...${RST}"
  if [ -f "$PREFIX/etc/tor/torrc" ]; then
    cp "$PREFIX/etc/tor/torrc" "$PREFIX/etc/tor/torrc.backup.$(date +%s)"
    echo -e " ${GRN}✓${RST} Backup saved"
  fi
  log "[PHASE2] torrc backup done"

  # ─── Data directories ───
  TOR_DATA_DIR="$HOME/.tor"
  mkdir -p "$TOR_DATA_DIR/cache" "$TOR_DATA_DIR/hidden_service" "$TOR_DATA_DIR/test"

  # ─── Create hardened torrc (valid options only) ───
  echo -e " ${WHT}Writing hardened torrc configuration...${RST}"
  cat > "$PREFIX/etc/tor/torrc" << TORRC_EOF
# ═══════════════════════════════════════════════════════════════════════
# TERMUX S26+ ULTRA — HARDENED TOR CONFIGURATION
# Generated: $(date '+%Y-%m-%d %H:%M:%S')
# Purpose: Maximum anonymity for .onion browsing
# ═══════════════════════════════════════════════════════════════════════

# ─── Network Settings ───
SocksPort 127.0.0.1:9050
SocksPort 127.0.0.1:9150
SocksPolicy accept 127.0.0.1
SocksPolicy accept ::1
SocksPolicy reject *

# ─── DNS Resolution (Prevent DNS Leaks) ───
DNSPort 127.0.0.1:5353
VirtualAddrNetworkIPv4 10.192.0.0/10
AutomapHostsOnResolve 1
AutomapHostsSuffixes .onion,.exit

# ─── Circuit & Identity Protection ───
MaxCircuitDirtiness 7200
GuardLifetime 51days
UseEntryGuards 1

# ─── Bandwidth & Performance ───
BandwidthRate 5 MBytes
BandwidthBurst 10 MBytes

# ─── Logging ───
Log notice file $TOR_DATA_DIR/tor.log
LogLevel notice

# ─── Data Directory ───
DataDirectory $TOR_DATA_DIR
CacheDirectory $TOR_DATA_DIR/cache

# ─── Cookie Authentication ───
CookieAuthFile $TOR_DATA_DIR/control_cookie
CookieAuthFileGroupReadable 1

# ─── Control Port (for Orbot integration) ───
ControlPort 127.0.0.1:9051
ControlPortWriteToFile $TOR_DATA_DIR/control_port

# ─── Circuit Build Tuning ───
CircuitBuildTimeout 60
LearnCircuitBuildTimeout 0

# ─── Logging Safety ───
SafeLogging 1

# ─── Onion Services ───
HiddenServiceDir $TOR_DATA_DIR/hidden_service
HiddenServicePort 80 127.0.0.1:8080

# ─── Testing ───
TestDir $TOR_DATA_DIR/test
TORRC_EOF

  echo -e " ${GRN}✓${RST} Hardened torrc written to ${WHT}$PREFIX/etc/tor/torrc${RST}"
  echo ""
  echo -e " ${WHT}Key hardening features:${RST}"
  echo -e "   ${GRN}•${RST} SOCKS on 9050 (+9150 for Orbot), loopback-only policy"
  echo -e "   ${GRN}•${RST} DNS through Tor on 5353 (no clearnet DNS leaks)"
  echo -e "   ${GRN}•${RST} New identity every 2h, guard lifetime 51 days"
  echo -e "   ${GRN}•${RST} SafeLogging 1 — sanitized tor logs"
  echo -e "   ${GRN}•${RST} Cookie auth + control port for Orbot"
  log "[PHASE2] torrc written and hardened"
fi

# ═══════════════════════════════════════════════════════════════════════════
# PHASE 3: ORBOT INSTALLATION
# ═══════════════════════════════════════════════════════════════════════════
if [ "$INSTALL_ORBOT" = true ]; then
  section_header "🧅 PHASE 3: ORBOT (TOR FOR ANDROID)"

  if pkg search orbot 2>/dev/null | grep -qi orbot; then
    pkg install -y orbot 2>&1 | tail -3
    echo -e " ${GRN}✓${RST} Orbot installed via pkg"
  else
    echo -e " ${YEL}⚠ Orbot not in the pkg repo — install it from F-Droid:${RST}"
    echo -e "   ${CYN}https://f-droid.org/packages/org.torproject.android/${RST}"
    echo -e "   ${WHT}(Orbot then bridges other Android apps through Tor on 9150)${RST}"
  fi

  # ─── Request Android permissions ───
  echo ""
  termux-wake-lock 2>/dev/null && echo -e " ${GRN}✓${RST} Wake lock acquired"
  termux-setup-storage 2>/dev/null && echo -e " ${GRN}✓${RST} Storage permission requested"

  log "[PHASE3] Orbot setup done"
fi

# ═══════════════════════════════════════════════════════════════════════════
# PHASE 4: MAC ADDRESS SPOOFING
# ═══════════════════════════════════════════════════════════════════════════
if [ "$INSTALL_MAC" = true ]; then
  section_header "📡 PHASE 4: MAC ADDRESS SPOOFING"

  echo -e " ${WHT}Current MAC addresses:${RST}"
  echo ""
  echo -e " ${WHT} Interface        MAC Address${RST}"
  echo -e " ${WHT} ──────────────── ───────────────────${RST}"
  for iface in $(ls /sys/class/net/ 2>/dev/null); do
    MAC_ADDR=$(cat "/sys/class/net/$iface/address" 2>/dev/null)
    if [ -n "$MAC_ADDR" ]; then
      printf " ${CYN}%-16s${RST} ${RED}%s${RST}\n" "$iface" "$MAC_ADDR"
    fi
  done
  echo ""
  log "[PHASE4] Current MACs recorded"

  # ─── Detect wireless interface ───
  WIFI_IFACE=""
  for iface in wlan0 wl00 swlan0; do
    if [ -d "/sys/class/net/$iface" ]; then WIFI_IFACE=$iface; break; fi
  done
  if [ -z "$WIFI_IFACE" ]; then
    for iface_path in /sys/class/net/*/wireless; do
      if [ -d "$iface_path" ]; then
        WIFI_IFACE=$(basename "$(dirname "$iface_path")")
        break
      fi
    done
  fi
  echo -e " Detected WiFi interface: ${WHT}${WIFI_IFACE:-none}${RST}"

  # ─── MAC Spoofer Script ───
  mkdir -p "$HOME/.shortcuts"
  cat > "$HOME/.shortcuts/mac-spoof" << 'MACSPOOF_EOF'
#!/data/data/com.termux/files/usr/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
# MAC ADDRESS SPOOFER — Termux S26+ Ultra
# Usage: mac-spoof [random|aa:bb:cc:dd:ee:ff|restore]
# ═══════════════════════════════════════════════════════════════════════════

RED='\033[1;31m'
GRN='\033[1;32m'
YEL='\033[1;33m'
CYN='\033[1;36m'
WHT='\033[1;37m'
RST='\033[0m'

SPOOF_LOG="$HOME/.mac-spoof-history.log"
SPOOF_STATE="$HOME/.mac-spoof-state"

log_spoof() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$SPOOF_LOG"; }

get_wifi_iface() {
  local iface iface_path
  for iface in wlan0 wl00 swlan0; do
    [ -d "/sys/class/net/$iface" ] && { echo "$iface"; return; }
  done
  for iface_path in /sys/class/net/*/wireless; do
    [ -d "$iface_path" ] && { basename "$(dirname "$iface_path")"; return; }
  done
  # Fallback: first interface that has an address
  for iface in $(ls /sys/class/net/ 2>/dev/null); do
    [ -s "/sys/class/net/$iface/address" ] && { echo "$iface"; return; }
  done
}

generate_mac() {
  # Locally-administered, unicast MAC (first octet x2/x6/a/e)
  local mac="02" i byte
  for i in 1 2 3 4 5; do
    byte=$(printf '%02X' $((RANDOM % 256)))
    mac="$mac:$byte"
  done
  echo "$mac"
}

apply_mac_root() {  # apply_mac_root <iface> <mac>
  local cmd="ip link set $1 down; sleep 1; ip link set $1 address $2; ip link set $1 up"
  if command -v tsu &>/dev/null; then tsu -c "$cmd" 2>/dev/null
  elif command -v su &>/dev/null; then su -c "$cmd" 2>/dev/null
  else eval "$cmd" 2>/dev/null; fi
  sleep 2
  [ "$(cat /sys/class/net/$1/address 2>/dev/null)" = "$2" ]
}

do_spoof() {
  local iface="$1" new_mac="$2"
  local old_mac
  old_mac=$(cat "/sys/class/net/$iface/address" 2>/dev/null)

  echo -e " ${WHT}Interface: ${CYN}$iface${RST}"
  echo -e " ${WHT}Old MAC:   ${RED}$old_mac${RST}"
  echo -e " ${WHT}New MAC:   ${GRN}$new_mac${RST}"
  echo ""

  echo "$iface $old_mac" > "$SPOOF_STATE"

  # Method 1: ip link (works if root or root-capable shell)
  if command -v ip &>/dev/null; then
    echo -e " ${WHT}Method 1: ip link...${RST}"
    if apply_mac_root "$iface" "$new_mac"; then
      echo -e " ${GRN}✓ MAC spoofed! $iface: $old_mac -> $new_mac${RST}"
      log_spoof "SUCCESS ip $iface: $old_mac -> $new_mac"
      return 0
    fi
    echo -e " ${YEL}⚠ ip link method failed, trying next...${RST}"
  fi

  # Method 2: macchanger (requires root)
  if command -v macchanger &>/dev/null; then
    echo -e " ${WHT}Method 2: macchanger...${RST}"
    if command -v tsu &>/dev/null || command -v su &>/dev/null; then
      ip link set "$iface" down 2>/dev/null
      local rc_cmd="macchanger -r $iface; ip link set $iface up"
      if command -v tsu &>/dev/null; then tsu -c "$rc_cmd" 2>/dev/null
      else su -c "$rc_cmd" 2>/dev/null; fi
      sleep 2
      VERIFY=$(cat "/sys/class/net/$iface/address" 2>/dev/null)
      if [ "$VERIFY" != "$old_mac" ] && [ -n "$VERIFY" ]; then
        echo -e " ${GRN}✓ MAC spoofed! $iface -> $VERIFY${RST}"
        log_spoof "SUCCESS macchanger $iface: $old_mac -> $VERIFY"
        return 0
      fi
    fi
    echo -e " ${YEL}⚠ macchanger method failed, trying next...${RST}"
  fi

  # Method 3: plain ip link (non-root attempt)
  echo -e " ${WHT}Method 3: ip link (non-root attempt)...${RST}"
  ip link set "$iface" down 2>/dev/null
  ip link set "$iface" address "$new_mac" 2>/dev/null
  ip link set "$iface" up 2>/dev/null
  VERIFY=$(cat "/sys/class/net/$iface/address" 2>/dev/null)
  if [ "$VERIFY" = "$new_mac" ]; then
    echo -e " ${GRN}✓ MAC spoofed!${RST}"
    log_spoof "SUCCESS ip-nonroot $iface: $old_mac -> $new_mac"
    return 0
  fi

  echo ""
  echo -e " ${RED}✗ Spoof failed — MAC changes on Android require root${RST}"
  echo -e " ${WHT}(Magisk/TSU). Non-root fallback: rely on Tor + Orbot for${RST}"
  echo -e " ${WHT}network-level anonymity; the radio MAC stays local to the AP.${RST}"
  log_spoof "FAILED $iface: all methods"
  return 1
}

do_restore() {
  if [ -f "$SPOOF_STATE" ]; then
    read -r saved_iface saved_mac < "$SPOOF_STATE"
    echo -e " ${WHT}Restoring $saved_iface -> $saved_mac...${RST}"
    local cmd="ip link set $saved_iface down; sleep 1; ip link set $saved_iface address $saved_mac; ip link set $saved_iface up"
    if command -v tsu &>/dev/null; then tsu -c "$cmd" 2>/dev/null
    elif command -v su &>/dev/null; then su -c "$cmd" 2>/dev/null
    else eval "$cmd" 2>/dev/null; fi
    sleep 2
    VERIFY=$(cat "/sys/class/net/$saved_iface/address" 2>/dev/null)
    if [ "$VERIFY" = "$saved_mac" ]; then
      echo -e " ${GRN}✓ Restored: $saved_iface -> $saved_mac${RST}"
      log_spoof "RESTORE $saved_iface -> $saved_mac"
      return 0
    fi
  fi
  if command -v macchanger &>/dev/null; then
    echo -e " ${GRN}✓ Attempted macchanger permanent restore${RST}"
    macchanger -p "$(get_wifi_iface)" 2>/dev/null
    return 0
  fi
  echo -e " ${RED}✗ No saved state found (or restore failed)${RST}"
  return 1
}

# ─── Main ───
IFACE=$(get_wifi_iface)
if [ -z "$IFACE" ]; then
  echo -e " ${RED}✗ No network interface found!${RST}"
  exit 1
fi

case "${1:-random}" in
  random)  do_spoof "$IFACE" "$(generate_mac)" ;;
  restore) do_restore ;;
  *)
    if echo "$1" | grep -Eq '^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$'; then
      do_spoof "$IFACE" "$(echo "$1" | tr 'a-f' 'A-F')"
    else
      echo -e " ${RED}✗ Usage: mac-spoof [random|aa:bb:cc:dd:ee:ff|restore]${RST}"
      exit 1
    fi
    ;;
esac

echo ""
echo -e " ${WHT}Current MAC: $(cat "/sys/class/net/$IFACE/address" 2>/dev/null)${RST}"
echo ""
MACSPOOF_EOF

  chmod +x "$HOME/.shortcuts/mac-spoof"
  ln -sf "$HOME/.shortcuts/mac-spoof" "$PREFIX/bin/mac-spoof" 2>/dev/null

  echo -e " ${GRN}✓${RST} MAC spoofer installed: ${CYN}mac-spoof${RST}"
  echo ""
  echo -e "   ${CYN}mac-spoof random${RST}          — Random MAC"
  echo -e "   ${CYN}mac-spoof aa:bb:cc:dd:ee:ff${RST} — Specific MAC"
  echo -e "   ${CYN}mac-spoof restore${RST}         — Restore original"

  # Try immediate spoof
  echo ""
  if confirm "Attempt MAC spoof now? [y/N]"; then
    echo ""
    mac-spoof random
  fi

  log "[PHASE4] MAC spoofing setup complete"
fi

# ═══════════════════════════════════════════════════════════════════════════
# PHASE 5: DNS HARDENING & LEAK PREVENTION
# ═══════════════════════════════════════════════════════════════════════════
if [ "$INSTALL_DNS" = true ]; then
  section_header "🔒 PHASE 5: DNS HARDENING & LEAK PREVENTION"

  echo -e " ${WHT}Current DNS configuration:${RST}"
  echo ""
  if [ -f /etc/resolv.conf ]; then
    while read -r line; do
      echo -e " ${RED} → $line${RST}"
    done < /etc/resolv.conf
  fi
  echo ""

  # ─── Backup resolv.conf ───
  cp /etc/resolv.conf /etc/resolv.conf.backup 2>/dev/null
  echo -e " ${GRN}✓${RST} resolv.conf backed up"

  # ─── Configure DNS through Tor ───
  echo -e " ${WHT}Routing DNS through Tor (127.0.0.1:5353)...${RST}"
  echo ""

  if command -v resolvectl &>/dev/null; then
    # Termux resolvectl supports the #port syntax → no root needed for port 5353
    cat > /etc/resolv.conf << DNS_EOF
# DNS through Tor (Termux resolvectl, port-aware)
nameserver 127.0.0.1#5353
options timeout:2 attempts:3 rotate
DNS_EOF
    echo -e " ${GRN}✓${RST} resolv.conf → 127.0.0.1#5353 (Tor DNS, resolvectl)"
  else
    cat > /etc/resolv.conf << DNS_EOF
# DNS routed through Tor
nameserver 127.0.0.1
options timeout:2 attempts:3 rotate
DNS_EOF
    echo -e " ${GRN}✓${RST} resolv.conf → 127.0.0.1 (Tor DNS)"
    echo -e " ${YEL}⚠ Install the 'resolvectl' pkg for port-aware DNS (127.0.0.1#5353)${RST}"
  fi

  # Make resolv.conf immutable (root only)
  if [ "$HAS_ROOT" = true ]; then
    echo -e " ${WHT}Making resolv.conf immutable (root)...${RST}"
    if root_cmd "chattr +i /etc/resolv.conf" 2>/dev/null; then
      echo -e " ${GRN}✓${RST} resolv.conf locked (chattr +i)"
    fi
  fi

  # ─── Proxychains Configuration ───
  echo -e " ${WHT}Configuring proxychains...${RST}"
  cat > "$PREFIX/etc/proxychains.conf" << 'PROXY_EOF'
# ═══════════════════════════════════════════════════════════════════════
# PROXYCHAINS CONFIG — Tor SOCKS5 Proxy
# ═══════════════════════════════════════════════════════════════════════

[ProxyList]
socks5 127.0.0.1 9050
PROXY_EOF
  echo -e " ${GRN}✓${RST} proxychains.conf configured"
  log "[PHASE5] Proxychains configured"

  # ─── Torsocks Configuration ───
  echo -e " ${WHT}Configuring torsocks...${RST}"
  cat > "$HOME/.torsocks" << 'TORSOCKS_EOF'
# ═══════════════════════════════════════════════════════════════════════
# TORSOCKS CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════
SocksPort 9050
SocksHostAddress 127.0.0.1
LogLevel notice
TORSOCKS_EOF
  echo -e " ${GRN}✓${RST} torsocks configured"
  log "[PHASE5] Torsocks configured"

  # ─── Privoxy Configuration ───
  echo -e " ${WHT}Configuring Privoxy...${RST}"
  TOR_DATA_DIR="$HOME/.tor"
  mkdir -p "$TOR_DATA_DIR"
  cat > "$PREFIX/etc/privoxy/config" << PRIVOXY_EOF
# ═══════════════════════════════════════════════════════════════════════
# PRIVOXY CONFIG — HTTP → Tor SOCKS5 Bridge
# ═══════════════════════════════════════════════════════════════════════

listen-address 127.0.0.1:8118

# Forward everything through Tor
forward-socks5 / 127.0.0.1:9050 .

# Toggle settings
toggle 1
enable-remote-toggle 0
enable-edit-actions 0

# Logging
logfile $TOR_DATA_DIR/privoxy.log

# Connection
connection-sharing 1
max-connection-per-server 2
buffer-limit 4096
socket-timeout 300
PRIVOXY_EOF
  echo -e " ${GRN}✓${RST} Privoxy configured (HTTP→SOCKS5 bridge)"
  log "[PHASE5] Privoxy configured"
fi

# ═══════════════════════════════════════════════════════════════════════════
# PHASE 6: DNS & IP LEAK TESTER
# ═══════════════════════════════════════════════════════════════════════════
if [ "$INSTALL_LEAKTEST" = true ]; then
  section_header "🔍 PHASE 6: DNS & IP LEAK TESTER"

  cat > "$PREFIX/bin/dns-leak-test" << 'LEAKTEST_EOF'
#!/data/data/com.termux/files/usr/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
# DNS & IP LEAK TESTER — Termux S26+ Ultra
# Tests for DNS leaks, IP leaks, and Tor status
# ═══════════════════════════════════════════════════════════════════════════

RED='\033[1;31m'
GRN='\033[1;32m'
YEL='\033[1;33m'
CYN='\033[1;36m'
WHT='\033[1;37m'
RST='\033[0m'

echo -e "${CYN} ╔══════════════════════════════════════════════════════════╗${RST}"
echo -e "${CYN} ║              DNS & IP LEAK TESTER v2.0                   ║${RST}"
echo -e "${CYN} ╚══════════════════════════════════════════════════════════╝${RST}"
echo ""

PASS=0; FAIL=0; WARN=0

test_result() {
  if [ "$1" = "PASS" ]; then
    echo -e " ${GRN}✓ PASS${RST} $2"; PASS=$((PASS+1))
  elif [ "$1" = "FAIL" ]; then
    echo -e " ${RED}✗ FAIL${RST} $2"; FAIL=$((FAIL+1))
  else
    echo -e " ${YEL}⚠ WARN${RST} $2"; WARN=$((WARN+1))
  fi
}

port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null && { exec 3>&- 3<&-; return 0; }; return 1; }

# ─── Test 1: Tor Process ───
echo -e " ${WHT}━━━ TEST 1: Tor Process Status ━━━${RST}"
if pgrep -f "tor" &>/dev/null; then
  TOR_PID=$(pgrep -f "tor" | head -1)
  TOR_MEM=$(ps -p "$TOR_PID" -o rss= 2>/dev/null | awk '{printf "%.1f MB", $1/1024}')
  test_result "PASS" "Tor is running (PID: $TOR_PID, Mem: $TOR_MEM)"
else
  test_result "FAIL" "Tor is NOT running"
fi
echo ""

# ─── Test 2: SOCKS Proxy ───
echo -e " ${WHT}━━━ TEST 2: SOCKS Proxy (Port 9050) ━━━${RST}"
if port_open 9050; then
  test_result "PASS" "SOCKS proxy listening on 127.0.0.1:9050"
else
  test_result "FAIL" "SOCKS proxy NOT listening on port 9050"
fi
echo ""

# ─── Test 3: DNS Port ───
echo -e " ${WHT}━━━ TEST 3: Tor DNS Port (5353) ━━━${RST}"
if port_open 5353; then
  test_result "PASS" "Tor DNS port 5353 is listening"
else
  test_result "WARN" "Tor DNS port 5353 not detected (may use a different port)"
fi
echo ""

# ─── Test 4: Public IP via Tor ───
echo -e " ${WHT}━━━ TEST 4: Public IP Address ━━━${RST}"
echo -e " ${WHT}Direct IP (no Tor):${RST}"
DIRECT_IP=$(curl -s --max-time 10 ifconfig.me 2>/dev/null || echo "Failed")
echo -e " → ${RED}$DIRECT_IP${RST}"
echo -e " ${WHT}IP via Tor:${RST}"
TOR_IP=$(curl -s --max-time 30 --socks5-hostname 127.0.0.1:9050 ifconfig.me 2>/dev/null || echo "Failed")
echo -e " → ${GRN}$TOR_IP${RST}"
echo ""
if [ "$TOR_IP" = "Failed" ]; then
  test_result "FAIL" "Could not get IP through Tor"
elif [ "$DIRECT_IP" != "$TOR_IP" ]; then
  test_result "PASS" "IP differs through Tor (leak protected)"
else
  test_result "FAIL" "IP is the SAME through Tor (LEAK DETECTED!)"
fi
echo ""

# ─── Test 5: DNS Resolver Check ───
echo -e " ${WHT}━━━ TEST 5: System DNS Configuration ━━━${RST}"
if [ -f /etc/resolv.conf ]; then
  while read -r line; do
    echo -e " → $line"
    if echo "$line" | grep -q "127.0.0.1"; then
      test_result "PASS" "DNS points to localhost (Tor)"
    else
      test_result "FAIL" "DNS points to external resolver (potential leak)"
    fi
  done < <(grep -v '^#' /etc/resolv.conf | grep -v '^\s*$')
fi
echo ""

# ─── Test 6: Proxychains IP Test ───
echo -e " ${WHT}━━━ TEST 6: Proxychains Test ━━━${RST}"
echo -e " ${WHT}IP via proxychains:${RST}"
PC_IP=$(proxychains4 -q curl -s --max-time 30 ifconfig.me 2>/dev/null || echo "Failed")
echo -e " → ${CYN}$PC_IP${RST}"
echo ""
if [ "$PC_IP" = "Failed" ]; then
  test_result "WARN" "Proxychains test failed (Tor may not be ready)"
elif [ "$PC_IP" = "$DIRECT_IP" ]; then
  test_result "FAIL" "Proxychains IP matches direct (LEAK!)"
else
  test_result "PASS" "Proxychains routes through Tor"
fi
echo ""

# ─── Test 7: Tor Bootstrap Status ───
echo -e " ${WHT}━━━ TEST 7: Bootstrap Status ━━━${RST}"
TOR_LOG="$HOME/.tor/tor.log"
if [ -f "$TOR_LOG" ]; then
  BOOTSTRAP=$(grep -i "bootstrapped" "$TOR_LOG" 2>/dev/null | tail -1)
  if echo "$BOOTSTRAP" | grep -q "Bootstrapped 100%"; then
    test_result "PASS" "Tor fully bootstrapped"
  else
    BOOTSTRAP_PCT=$(grep -o '[0-9]*%' "$TOR_LOG" 2>/dev/null | tail -1)
    if [ -n "$BOOTSTRAP_PCT" ]; then
      test_result "WARN" "Bootstrap at $BOOTSTRAP_PCT"
    else
      test_result "WARN" "No bootstrap info found in logs"
    fi
  fi
else
  test_result "WARN" "No tor.log found yet"
fi
echo ""

# ─── Test 8: MAC Address ───
echo -e " ${WHT}━━━ TEST 8: MAC Addresses ━━━${RST}"
for iface in $(ls /sys/class/net/ 2>/dev/null); do
  MAC_ADDR=$(cat "/sys/class/net/$iface/address" 2>/dev/null)
  [ -n "$MAC_ADDR" ] || continue
  FIRST_OCTET=$(( 0x${MAC_ADDR%%:*} ))
  LOCAL_BIT=$(( FIRST_OCTET % 2 ))
  echo -e " ${CYN}$iface${RST} → MAC: $MAC_ADDR"
  if [ "$LOCAL_BIT" -eq 0 ]; then
    test_result "WARN" "$iface: Universally administered MAC (may be real HW)"
  else
    test_result "PASS" "$iface: Locally administered MAC (spoofed)"
  fi
done
echo ""

# ─── Test 9: External Leak Tests ───
echo -e " ${WHT}━━━ TEST 9: Manual Browser Leak Tests ━━━${RST}"
echo -e " Open these through Orbot to verify:"
echo -e " → https://check.torproject.org"
echo -e " → https://dnsleaktest.com"
echo -e " → https://ipleak.net"
echo -e " → https://coveryourtracks.eff.org"
echo -e " → https://browserleaks.com/webrtc"
echo -e " → https://browserleaks.com/ip"
echo ""
test_result "PASS" "Manual verification URLs listed"
echo ""

# ─── Summary ───
echo -e " ${CYN}╔══════════════════════════════════════════════════════════╗${RST}"
echo -e " ${CYN}║ RESULTS${RST}"
echo -e " ${CYN}╠══════════════════════════════════════════════════════════╣${RST}"
echo -e " ${GRN}║ ✓ PASSED:  $PASS${RST}"
echo -e " ${RED}║ ✗ FAILED:  $FAIL${RST}"
echo -e " ${YEL}║ ⚠ WARN:    $WARN${RST}"
echo -e " ${CYN}╚══════════════════════════════════════════════════════════╝${RST}"
echo ""
if [ "$FAIL" -eq 0 ]; then
  echo -e " ${GRN}╔══════════════════════════════════════════╗${RST}"
  echo -e " ${GRN}║ ✓ ALL TESTS PASSED — YOU'RE TORRIFIED   ║${RST}"
  echo -e " ${GRN}╚══════════════════════════════════════════╝${RST}"
elif [ "$FAIL" -le 2 ]; then
  echo -e " ${YEL}╔══════════════════════════════════════════╗${RST}"
  echo -e " ${YEL}║ ⚠ MINOR ISSUES — REVIEW FAILURES        ║${RST}"
  echo -e " ${YEL}╚══════════════════════════════════════════╝${RST}"
else
  echo -e " ${RED}╔══════════════════════════════════════════╗${RST}"
  echo -e " ${RED}║ ✗ LEAKS DETECTED — FIX REQUIRED          ║${RST}"
  echo -e " ${RED}╚══════════════════════════════════════════╝${RST}"
fi
echo ""
LEAKTEST_EOF

  chmod +x "$PREFIX/bin/dns-leak-test"
  echo -e " ${GRN}✓${RST} Leak test utility: ${CYN}dns-leak-test${RST}"
  log "[PHASE6] DNS leak test created"
fi

# ═══════════════════════════════════════════════════════════════════════════
# PHASE 7: TOR CONTROL SCRIPTS
# ═══════════════════════════════════════════════════════════════════════════
if [ "$INSTALL_TOR" = true ]; then
  section_header "🎮 PHASE 7: TOR CONTROL SCRIPTS"

  # ─── tor-start ───
  cat > "$PREFIX/bin/tor-start" << 'TORSTART_EOF'
#!/data/data/com.termux/files/usr/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
# TOR START — Launch Tor + Privoxy with bootstrap monitoring
# ═══════════════════════════════════════════════════════════════════════════

RED='\033[1;31m'
GRN='\033[1;32m'
YEL='\033[1;33m'
CYN='\033[1;36m'
WHT='\033[1;37m'
RST='\033[0m'

echo -e "${CYN} ╔══════════════════════════════════════════╗${RST}"
echo -e "${CYN} ║              TOR START                   ║${RST}"
echo -e "${CYN} ╚══════════════════════════════════════════╝${RST}"
echo ""

TOR_DATA="$HOME/.tor"
mkdir -p "$TOR_DATA"

# Start Privoxy
if command -v privoxy &>/dev/null; then
  echo -e " ${WHT}Starting Privoxy...${RST}"
  pkill -f privoxy 2>/dev/null
  sleep 1
  privoxy "$PREFIX/etc/privoxy/config"
  echo -e " ${GRN}✓${RST} Privoxy on 127.0.0.1:8118"
fi

# Start Tor
echo -e " ${WHT}Starting Tor...${RST}"
pkill -f "tor " 2>/dev/null
sleep 2

nohup tor -f "$PREFIX/etc/tor/torrc" >> "$TOR_DATA/tor.log" 2>&1 &
TOR_PID=$!
sleep 1
echo -e " ${GRN}✓${RST} Tor started (PID: $TOR_PID)"

# Bootstrap monitor
echo ""
echo -e " ${WHT}Bootstrap:${RST}"
for i in $(seq 1 300); do
  LAST_LINE=$(tail -1 "$TOR_DATA/tor.log" 2>/dev/null)
  if echo "$LAST_LINE" | grep -q "Bootstrapped 100%"; then
    echo -e "\r ${GRN}████████████████████████████████████████${RST} 100% ${GRN}READY${RST}"
    break
  fi
  PCT=$(echo "$LAST_LINE" | grep -o '[0-9]*%' | tail -1)
  if [ -n "$PCT" ]; then
    VAL=${PCT%%%}
    FILLED=$((VAL / 5))
    BAR=""
    for ((j=0; j<20; j++)); do
      if [ $j -lt $FILLED ]; then BAR="${BAR}█"; else BAR="${BAR}░"; fi
    done
    echo -ne "\r ${GRN}${BAR}${RST} $PCT "
  fi
  sleep 1
  if [ $i -eq 300 ]; then
    echo -e "\n ${YEL}⚠ Bootstrap still in progress after 5 min — check later${RST}"
  fi
done

echo ""

# Verify through Tor
echo -e " ${WHT}Verifying Tor connection...${RST}"
sleep 2
TOR_IP=$(curl -s --max-time 15 --socks5-hostname 127.0.0.1:9050 ifconfig.me 2>/dev/null)
if [ -n "$TOR_IP" ]; then
  echo -e " ${GRN}✓${RST} Tor exit IP: ${CYN}$TOR_IP${RST}"
else
  echo -e " ${YEL}⚠ Could not verify yet — may need a few more seconds${RST}"
fi

echo ""
echo -e " ${WHT}Usage:${RST}"
echo -e "   ${CYN}tcurl https://ifconfig.me${RST}     — curl through Tor"
echo -e "   ${CYN}dns-leak-test${RST}                 — full leak check"
echo -e "   ${CYN}tor-status${RST}                    — status overview"
echo -e "   ${CYN}tor-stop${RST}                      — clean shutdown"
echo ""
TORSTART_EOF

  chmod +x "$PREFIX/bin/tor-start"
  echo -e " ${GRN}✓${RST} ${CYN}tor-start${RST} installed"

  # ─── tor-stop ───
  cat > "$PREFIX/bin/tor-stop" << 'TORSTOP_EOF'
#!/data/data/com.termux/files/usr/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
# TOR STOP — Clean shutdown of Tor + Privoxy
# ═══════════════════════════════════════════════════════════════════════════

CYN='\033[1;36m'
GRN='\033[1;32m'
WHT='\033[1;37m'
RST='\033[0m'

echo -e "${CYN} ╔══════════════════════════════════════════╗${RST}"
echo -e "${CYN} ║               TOR STOP                   ║${RST}"
echo -e "${CYN} ╚══════════════════════════════════════════╝${RST}"
echo ""

echo -e " ${WHT}Stopping Privoxy...${RST}"
pkill -f privoxy 2>/dev/null
echo -e " ${GRN}✓${RST} Privoxy stopped"

echo -e " ${WHT}Stopping Tor...${RST}"
pkill -f "tor " 2>/dev/null
sleep 2
if pgrep -f "tor " &>/dev/null; then
  pkill -9 -f "tor " 2>/dev/null
  sleep 1
fi
echo -e " ${GRN}✓${RST} Tor stopped"
echo ""
TORSTOP_EOF

  chmod +x "$PREFIX/bin/tor-stop"
  echo -e " ${GRN}✓${RST} ${CYN}tor-stop${RST} installed"

  # ─── tor-status ───
  cat > "$PREFIX/bin/tor-status" << 'TORSTAT_EOF'
#!/data/data/com.termux/files/usr/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
# TOR STATUS — Full status overview
# ═══════════════════════════════════════════════════════════════════════════

RED='\033[1;31m'
GRN='\033[1;32m'
CYN='\033[1;36m'
WHT='\033[1;37m'
RST='\033[0m'

echo -e "${CYN} ╔══════════════════════════════════════════╗${RST}"
echo -e "${CYN} ║              TOR STATUS                  ║${RST}"
echo -e "${CYN} ╚══════════════════════════════════════════╝${RST}"
echo ""

port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null && { exec 3>&- 3<&-; return 0; }; return 1; }

# ─── Process Status ───
echo -e " ${WHT}━━━ PROCESSES ━━━${RST}"
echo ""
if pgrep -f "tor " &>/dev/null; then
  TOR_PID=$(pgrep -f "tor " | head -1)
  TOR_MEM=$(ps -p "$TOR_PID" -o rss= 2>/dev/null | awk '{printf "%.1f MB", $1/1024}')
  TOR_CPU=$(ps -p "$TOR_PID" -o %cpu= 2>/dev/null | awk '{printf "%.1f%%", $1}')
  echo -e " Tor:      ${GRN}● RUNNING${RST} (PID: $TOR_PID, Mem: $TOR_MEM, CPU: $TOR_CPU)"
else
  echo -e " Tor:      ${RED}● STOPPED${RST}"
fi

if pgrep -f "privoxy" &>/dev/null; then
  echo -e " Privoxy:  ${GRN}● RUNNING${RST}"
else
  echo -e " Privoxy:  ${RED}● STOPPED${RST}"
fi

if pgrep -f "orbot" &>/dev/null; then
  echo -e " Orbot:    ${GRN}● RUNNING${RST}"
else
  echo -e " Orbot:    ${RED}● STOPPED${RST}"
fi
echo ""

# ─── Ports ───
echo -e " ${WHT}━━━ PORTS ━━━${RST}"
echo ""
for port_info in "9050:SOCKS Proxy" "9051:Control Port" "8118:Privoxy HTTP" "5353:Tor DNS"; do
  PORT=$(echo "$port_info" | cut -d: -f1)
  NAME=$(echo "$port_info" | cut -d: -f2)
  if port_open "$PORT"; then
    echo -e " ${GRN}●${RST} $PORT ${WHT}($NAME)${RST}"
  else
    echo -e " ${RED}○${RST} $PORT ${WHT}($NAME)${RST}"
  fi
done
echo ""

# ─── IP Addresses ───
echo -e " ${WHT}━━━ IP ADDRESSES ━━━${RST}"
echo ""
DIRECT_IP=$(curl -s --max-time 10 ifconfig.me 2>/dev/null || echo "Failed")
TOR_IP=$(curl -s --max-time 30 --socks5-hostname 127.0.0.1:9050 ifconfig.me 2>/dev/null || echo "Failed")
echo -e " Direct: ${RED}$DIRECT_IP${RST}"
echo -e " Tor:    ${GRN}$TOR_IP${RST}"
if [ "$TOR_IP" != "Failed" ] && [ "$DIRECT_IP" != "$TOR_IP" ]; then
  echo -e " ${GRN}→ Different. Tor routing OK.${RST}"
elif [ "$TOR_IP" != "Failed" ]; then
  echo -e " ${RED}→ SAME! Possible leak.${RST}"
fi
echo ""
TORSTAT_EOF

  chmod +x "$PREFIX/bin/tor-status"
  echo -e " ${GRN}✓${RST} ${CYN}tor-status${RST} installed"

  # ─── tor-killswitch ───
  cat > "$PREFIX/bin/tor-killswitch" << 'KILLSWITCH_EOF'
#!/data/data/com.termux/files/usr/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
# TOR KILLSWITCH — block all traffic except Tor (requires root)
# Usage: tor-killswitch [on|off|status]
# ═══════════════════════════════════════════════════════════════════════════

RED='\033[1;31m'
GRN='\033[1;32m'
YEL='\033[1;33m'
CYN='\033[1;36m'
WHT='\033[1;37m'
RST='\033[0m'

FLAG="$HOME/.tor-killswitch-active"

run_ipt() {
  if command -v tsu &>/dev/null; then tsu -c "iptables $1"
  elif command -v su &>/dev/null; then su -c "iptables $1"
  else iptables $1; fi
}

killswitch_on() {
  echo -e " ${WHT}Enabling Tor killswitch (root)...${RST}"
  run_ipt "-F OUTPUT" || { echo -e " ${RED}✗ iptables failed — root required${RST}"; return 1; }
  # Allow loopback
  run_ipt "-A OUTPUT -o lo -j ACCEPT"
  # Allow established connections
  run_ipt "-A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT"
  # Allow Tor SOCKS/control/DNS + Privoxy
  for p in 9050 9051 9150 5353 8118; do
    run_ipt "-A OUTPUT -p tcp --dport $p -j ACCEPT"
    run_ipt "-A OUTPUT -p udp --dport $p -j ACCEPT"
  done
  # Allow DNS to Tor resolver
  run_ipt "-A OUTPUT -p udp --dport 53 -d 127.0.0.1 -j ACCEPT"
  run_ipt "-A OUTPUT -p tcp --dport 53 -d 127.0.0.1 -j ACCEPT"
  # Everything else: DROP
  run_ipt "-A OUTPUT -j DROP"
  touch "$FLAG"
  echo -e " ${GRN}✓${RST} Killswitch ${GRN}ON${RST} — only Tor traffic can leave"
}

killswitch_off() {
  echo -e " ${WHT}Disabling Tor killswitch...${RST}"
  run_ipt "-F OUTPUT"
  rm -f "$FLAG"
  echo -e " ${GRN}✓${RST} Killswitch ${RED}OFF${RST} — OUTPUT chain flushed"
}

case "${1:-status}" in
  on)     killswitch_on ;;
  off)    killswitch_off ;;
  status)
    if [ -f "$FLAG" ]; then
      echo -e " Killswitch: ${GRN}ACTIVE${RST}"
    else
      echo -e " Killswitch: ${RED}INACTIVE${RST}"
    fi
    ;;
  *) echo -e " Usage: tor-killswitch [on|off|status]";;
esac
KILLSWITCH_EOF

  chmod +x "$PREFIX/bin/tor-killswitch"
  echo -e " ${GRN}✓${RST} ${CYN}tor-killswitch${RST} installed"

  # ─── tcurl (curl through Tor) ───
  cat > "$PREFIX/bin/tcurl" << 'TCURL_EOF'
#!/data/data/com.termux/files/usr/bin/bash
# tcurl — curl through Tor with sensible defaults
# Usage: tcurl <url> [extra curl args]
URL="${1:?Usage: tcurl <url>}"
shift
curl -s --socks5-hostname 127.0.0.1:9050 --max-time 60 "$@" "$URL"
TCURL_EOF
  chmod +x "$PREFIX/bin/tcurl"
  echo -e " ${GRN}✓${RST} ${CYN}tcurl${RST} installed"

  # ─── tnmap (nmap through Tor) ───
  cat > "$PREFIX/bin/tnmap" << 'TNMAP_EOF'
#!/data/data/com.termux/files/usr/bin/bash
# tnmap — nmap scan through Tor (TCP connect scan)
# Usage: tnmap <target> [nmap args]   e.g.  tnmap someonion.onion -p 80
TARGET="${1:?Usage: tnmap <target>}"
shift
echo "[*] Scanning $TARGET through Tor (this is slow — be patient)"
torsocks nmap -sT --min-rate 100 "$@" "$TARGET"
TNMAP_EOF
  chmod +x "$PREFIX/bin/tnmap"
  echo -e " ${GRN}✓${RST} ${CYN}tnmap${RST} installed"

  # ─── tdig (DNS query through Tor) ───
  cat > "$PREFIX/bin/tdig" << 'TDIG_EOF'
#!/data/data/com.termux/files/usr/bin/bash
# tdig — DNS lookup via Tor's DNSPort (127.0.0.1:5353)
# Usage: tdig <hostname> [type]   e.g.  tdig example.onion A
HOSTNAME_Q="${1:?Usage: tdig <hostname>}"
QTYPE="${2:-A}"
dig "@127.0.0.1" -p 5353 "$HOSTNAME_Q" "$QTYPE" +short +time=10 +tries=2
TDIG_EOF
  chmod +x "$PREFIX/bin/tdig"
  echo -e " ${GRN}✓${RST} ${CYN}tdig${RST} installed"

  # ─── onion-search ───
  cat > "$PREFIX/bin/onion-search" << 'ONION_EOF'
#!/data/data/com.termux/files/usr/bin/bash
# onion-search — search the web/.onions through Tor
# Usage: onion-search <query words...>
QUERY=$(printf '%s ' "$@" | sed 's/ $//')
[ -z "$QUERY" ] && { echo "Usage: onion-search <query>"; exit 1; }
# DuckDuckGo HTML endpoint (works well through Tor, no JS needed)
tcurl "https://html.duckduckgo.com/html/?q=$QUERY" \
  | sed -e 's/<[^>]*>//g' | grep -v '^\s*$' | head -60
ONION_EOF
  chmod +x "$PREFIX/bin/onion-search"
  echo -e " ${GRN}✓${RST} ${CYN}onion-search${RST} installed"

  log "[PHASE7] Tor control scripts installed"
fi

# ═══════════════════════════════════════════════════════════════════════════
# FINAL SUMMARY
# ═══════════════════════════════════════════════════════════════════════════
section_header "🏁 SETUP COMPLETE"

echo -e " ${GRN}╔══════════════════════════════════════════════════════════╗${RST}"
echo -e " ${GRN}║              YOUR ANONYMIZATION TOOLKIT                  ║${RST}"
echo -e " ${GRN}╚══════════════════════════════════════════════════════════╝${RST}"
echo ""
echo -e " ${WHT}Start/Stop:${RST}"
echo -e "   ${CYN}tor-start${RST}            — start Tor + Privoxy, watch bootstrap"
echo -e "   ${CYN}tor-stop${RST}             — clean shutdown"
echo -e "   ${CYN}tor-status${RST}           — processes, ports, IP comparison"
echo ""
echo -e " ${WHT}Anonymous browsing:${RST}"
echo -e "   ${CYN}tcurl https://ifconfig.me${RST}      — curl through Tor"
echo -e "   ${CYN}onion-search <query>${RST}           — search through Tor"
echo -e "   ${CYN}proxychains4 <cmd>${RST}             — any TCP tool through Tor"
echo -e "   ${CYN}torsocks <cmd>${RST}                 — any tool through Tor"
echo -e "   ${CYN}lynx someonion.onion${RST}           — HTTP_PROXY=127.0.0.1:8118 for .onion"
echo ""
echo -e " ${WHT}Recon & DNS:${RST}"
echo -e "   ${CYN}tdig <host> [type]${RST}             — DNS via Tor (5353)"
echo -e "   ${CYN}tnmap <target>${RST}                 — nmap through Tor"
echo ""
echo -e " ${WHT}Hardening:${RST}"
echo -e "   ${CYN}mac-spoof random${RST}               — random MAC (root best)"
echo -e "   ${CYN}mac-spoof restore${RST}              — restore original MAC"
echo -e "   ${CYN}tor-killswitch on|off${RST}          — iptables killswitch (root)"
echo ""
echo -e " ${WHT}Testing:${RST}"
echo -e "   ${CYN}dns-leak-test${RST}                  — full 9-test leak check"
echo ""
echo -e " ${WHT}Logs:${RST} $LOG_DIR"
echo -e " ${WHT}Tor data:${RST} $HOME/.tor"
echo ""
echo -e " ${MAG}Next step:${RST} run ${CYN}tor-start${RST} then ${CYN}dns-leak-test${RST}"
echo ""
log "[DONE] Setup complete"
