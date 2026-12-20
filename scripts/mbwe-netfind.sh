#!/usr/bin/env bash
# Finds the NAS when it does not show up in the router. Two modes:
#
#   sudo scripts/mbwe-netfind.sh --listen IFACE   watch what the NAS sends on a cable
#                                                 plugged straight into this PC
#   sudo scripts/mbwe-netfind.sh --scan IFACE     ask every address on IFACE's network
#
# IFACE is the PC's Ethernet adapter, e.g. enxAABBCCDDEEFF or eth0 (list them: ip -br link).
# Uses the bundled tcpdump/arp-scan, so no internet is needed.
#
# What you will see when the NAS is healthy:
#   00:90:a9:xx:xx:xx ... BOOTP/DHCP, Request     -> it booted and wants an address
#   after ~60 s with no DHCP server: ARP for 169.254.x.x  -> its fallback address
#   then mDNS "MyBookWorld.local" with DeviceModel=WDH2NC -> web UI is up
# Then open http://169.254.x.x in a browser ON THIS PC (it gave itself 169.254.y.y too).
source "$(dirname "$0")/lib.sh"
MODE=""; IFACE=""
case "${1:-}" in --listen|--scan) MODE=$1; IFACE=${2:-} ;; -h|--help|"") sed -n '2,18p' "$0"; exit 0 ;; *) die "unknown option $1" ;; esac
[ -n "$IFACE" ] || die "give the interface name (ip -br link)"
require_linux; require_root
B="$KIT_DIR/bin/linux-x86_64"
TCPDUMP=$(command -v tcpdump || echo "$B/tcpdump"); ARPSCAN=$(command -v arp-scan || echo "$B/arp-scan")
run ip link set "$IFACE" up
echo "Link (carrier) on $IFACE: $(cat /sys/class/net/"$IFACE"/carrier 2>/dev/null || echo unknown)  (1 = cable connected to a powered device)"
ip -br addr show "$IFACE"
if [ "$MODE" = --listen ]; then
  echo "Listening. Power the NAS on now (press its power button). Ctrl+C to stop."
  echo "Packets from this PC are already filtered out. Everything shown comes from the NAS (or other devices on the cable)."
  exec "$TCPDUMP" -i "$IFACE" -e -n -l "not ether src $(cat /sys/class/net/"$IFACE"/address)"
else
  "$ARPSCAN" -I "$IFACE" --localnet
  echo "Also scanning the 169.254.0.0/16 fallback range (takes ~1 minute)..."
  "$ARPSCAN" -I "$IFACE" 169.254.0.0/16 | grep -i -E '00:90:a9|00:30:e0' || echo "no WD/NAS MAC answered in 169.254.0.0/16"
fi
