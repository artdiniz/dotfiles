#!/bin/sh
set -eu

PATH="/usr/sbin:/sbin:/usr/bin:/bin"
export PATH

TAG="com.artdiniz.vmnet-mullvad-sync"
SUBNET="192.168.64.0/24"
ANCHOR="com.apple.internet-sharing"

log() {
	printf '%s [%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$TAG" "$1"
	logger -t "$TAG" -- "$1" 2>/dev/null || true
}

# Wait briefly so routing and DNS settle after network state changes.
sleep 2

if ! sysctl -w net.inet.ip.forwarding=1 >/dev/null; then
	log "ERROR: failed to enable net.inet.ip.forwarding" >&2
	exit 1
fi

ACTIVE_IF="$(route -n get 1.1.1.1 2>/dev/null | awk '/interface: /{print $2; exit}')"
if [ -z "$ACTIVE_IF" ]; then
	log "WARN: no active route to 1.1.1.1; skipping pf NAT update"
	exit 0
fi

RULE="nat on $ACTIVE_IF from $SUBNET to any -> ($ACTIVE_IF)"
if PF_OUT="$(printf '%s\n' "$RULE" | pfctl -a "$ANCHOR" -f - 2>&1)"; then
	log "Loaded pf NAT rule into $ANCHOR: $RULE"
else
	log "ERROR: pfctl failed for $ANCHOR ($RULE): $PF_OUT" >&2
	exit 1
fi
