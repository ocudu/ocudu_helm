#!/bin/bash

# SPDX-FileCopyrightText: Copyright (C) 2021-2026 Software Radio Systems Limited
# SPDX-License-Identifier: BSD-3-Clause-Open-MPI

set -e

UPPER_LIMIT=${PTP4L_OFFSET_LIMIT:-25}
LOWER_LIMIT=-${UPPER_LIMIT}
DELAY_LIMIT=${PTP4L_MEAN_PATH_DELAY_LIMIT:-0}
POLL_INTERVAL=2
STATUS_INTERVAL=60
HEALTH_FILE=/tmp/ptp4l-healthy
ALIVE_FILE=/tmp/ptp4l-alive
ALIVE_MAX_MISSES=3

stop_process() {
  local pid="${1:-}"
  [[ -n "$pid" ]] || return 0
  kill -TERM "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
}

cleanup() {
  local rc="${1:-0}"
  trap - SIGTERM SIGINT
  stop_process "${ptp4l_pid:-}"
  stop_process "${monitor_pid:-}"
  rm -f "$HEALTH_FILE" "$ALIVE_FILE"
  exit "$rc"
}

trap 'echo "Received SIGTERM, stopping ptp4l..."; cleanup 0' SIGTERM SIGINT

log() {
  echo "ptp4l monitor: $*"
}

# field <pmc reply> <name>: first value of a field, i.e. the first port
field() {
  grep -oP "^\s+$2\s+\K\S+" <<< "$1" | head -1
}

# compare <value> <operator> <limit>: decimal comparison
compare() {
  [[ -n "$1" ]] && (( $(echo "$1 $2 $3" | bc -l) ))
}

# log_change <name> <previous> <current>
log_change() {
  [[ -n "$2" && -n "$3" && "$2" != "$3" ]] || return 0
  log "$1 $2 -> $3"
}

# log_increase <name> <previous> <current>
log_increase() {
  [[ "$2" =~ ^[0-9]+$ && "$3" =~ ^[0-9]+$ ]] && (( $3 > $2 )) || return 0
  log "$1 +$(($3 - $2)) (total $3)"
}

declare -A SURPLUS_ACTIVE=() SURPLUS_TOTAL=([Sync]=0 [Follow_Up]=0 [Announce]=0)

# count_surplus <name> <previous> <current> <seconds> <log interval>
# ptp4l drops Sync and Follow_Up from any source other than its parent without
# logging them. Its receive counters include them, and also messages it ignores
# for other reasons, such as another PTP domain. When more messages arrive than
# the configured interval allows, the surplus is added to SURPLUS_TOTAL; its
# start and end are logged.
count_surplus() {
  local expected received limit surplus
  [[ "$2" =~ ^[0-9]+$ && "$3" =~ ^[0-9]+$ && "$5" =~ ^-?[0-9]+$ ]] || return 0
  compare "$4" '>' 0 || return 0
  received=$(($3 - $2))
  expected=$(echo "$4 * 2^(0 - ($5))" | bc -l)
  limit=$(echo "$expected * 1.125 + 2" | bc -l)
  if compare "$received" '>' "$limit"; then
    printf -v surplus '%.0f' "$(echo "$received - $expected" | bc -l)"
    SURPLUS_TOTAL[$1]=$((SURPLUS_TOTAL[$1] + surplus))
    [[ "${SURPLUS_ACTIVE[$1]:-0}" == 1 ]] && return 0
    SURPLUS_ACTIVE[$1]=1
    log "$1 messages above the configured rate: $received in" \
      "$(printf '%.1f' "$4") s, $(printf '%.0f' "$expected") expected"
  elif [[ "${SURPLUS_ACTIVE[$1]:-0}" == 1 ]]; then
    SURPLUS_ACTIVE[$1]=0
    log "$1 messages back to the configured rate (surplus total ${SURPLUS_TOTAL[$1]})"
  fi
}

# end_surplus <reason>: closes the open surplus episodes when counting stops
end_surplus() {
  local name
  for name in Sync Follow_Up Announce; do
    [[ "${SURPLUS_ACTIVE[$name]:-0}" == 1 ]] || continue
    SURPLUS_ACTIVE[$name]=0
    log "$name surplus no longer counted: $1 (surplus total ${SURPLUS_TOTAL[$name]})"
  done
}

# ALIVE_FILE: ptp4l answers management requests (liveness).
# HEALTH_FILE: ptp4l is synchronized within the offset and path delay limits
# (startup and readiness).
# Port state, parent, grandmaster, receipt timeouts, message surplus and
# health changes are logged when they happen, with a status line every
# STATUS_INTERVAL seconds. With several interfaces the first port is reported.
monitor() {
  local misses=0 healthy=0 next_status=0
  local reply state offset delay parent gm class announce sync reason
  local now seconds log_sync log_announce rx_sync rx_fup rx_announce
  local prev_state="" prev_parent="" prev_gm="" prev_class=""
  local prev_announce="" prev_sync="" prev_now=""
  local prev_rx_sync="" prev_rx_fup="" prev_rx_announce=""
  while true; do
    reply=$(pmc -u -b 0 -f /etc/config/linuxptp.cfg 'GET PORT_DATA_SET' \
      'GET CURRENT_DATA_SET' 'GET PARENT_DATA_SET' 'GET PORT_SERVICE_STATS_NP' \
      'GET PORT_STATS_NP' 2>/dev/null) || true
    # Uptime is monotonic; the wall clock is stepped by phc2sys
    read -r now _ < /proc/uptime
    state=$(field "$reply" portState)
    offset=$(field "$reply" offsetFromMaster)
    delay=$(field "$reply" meanPathDelay)
    parent=$(field "$reply" parentPortIdentity)
    gm=$(field "$reply" grandmasterIdentity)
    class=$(field "$reply" 'gm\.ClockClass')
    announce=$(field "$reply" announce_timeout)
    sync=$(field "$reply" sync_timeout)
    log_sync=$(field "$reply" logSyncInterval)
    log_announce=$(field "$reply" logAnnounceInterval)
    rx_sync=$(field "$reply" rx_Sync)
    rx_fup=$(field "$reply" rx_Follow_Up)
    rx_announce=$(field "$reply" rx_Announce)

    if [[ -n "$state" ]]; then
      (( misses < ALIVE_MAX_MISSES )) || log "ptp4l answers management requests again"
      misses=0
      touch "$ALIVE_FILE"
    else
      misses=$((misses + 1))
      if (( misses == ALIVE_MAX_MISSES )); then
        log "no management reply from ptp4l in $misses polls"
      fi
      (( misses < ALIVE_MAX_MISSES )) || rm -f "$ALIVE_FILE"
    fi

    # The announce timer also expires while no master is known, so only
    # timeouts of a synchronizing port are events.
    if [[ "$prev_state" == SLAVE || "$prev_state" == UNCALIBRATED ]]; then
      log_increase "announce timeouts" "$prev_announce" "$announce"
      log_increase "sync timeouts" "$prev_sync" "$sync"
    fi
    # Only one master sends to a synchronizing port, at the configured rate.
    if [[ ( "$prev_state" == SLAVE || "$prev_state" == UNCALIBRATED ) &&
          ( "$state" == SLAVE || "$state" == UNCALIBRATED ) &&
          "$parent" == "$prev_parent" && -n "$prev_now" ]]; then
      seconds=$(echo "$now - $prev_now" | bc -l)
      count_surplus Sync "$prev_rx_sync" "$rx_sync" "$seconds" "$log_sync"
      count_surplus Follow_Up "$prev_rx_fup" "$rx_fup" "$seconds" "$log_sync"
      count_surplus Announce "$prev_rx_announce" "$rx_announce" "$seconds" "$log_announce"
    # A single missed reply only restarts the comparison
    elif [[ -n "$state" && "$state" != SLAVE && "$state" != UNCALIBRATED ]]; then
      end_surplus "port state $state"
    elif [[ -n "$parent" && "$parent" != "$prev_parent" ]]; then
      end_surplus "parent changed"
    elif (( misses >= ALIVE_MAX_MISSES )); then
      end_surplus "no management reply"
    fi
    log_change "port state" "$prev_state" "$state"
    log_change "parent" "$prev_parent" "$parent"
    log_change "grandmaster" "$prev_gm" "$gm"
    log_change "grandmaster clock class" "$prev_class" "$class"

    if [[ -z "$state" ]]; then
      reason="no management reply"
    elif [[ "$state" != SLAVE ]]; then
      reason="port state $state"
    elif [[ -z "$offset" ]]; then
      reason="no offset"
    elif ! compare "$offset" '<=' "$UPPER_LIMIT" || ! compare "$offset" '>=' "$LOWER_LIMIT"; then
      reason="offset $offset ns outside +/-$UPPER_LIMIT ns"
    elif compare "$DELAY_LIMIT" '>' 0 && ! compare "$delay" '<=' "$DELAY_LIMIT"; then
      reason="path delay $delay ns above $DELAY_LIMIT ns"
    else
      reason=""
    fi

    if [[ -z "$reason" ]]; then
      (( healthy )) || log "healthy: offset $offset ns"
      healthy=1
      touch "$HEALTH_FILE"
    else
      (( ! healthy )) || log "unhealthy: $reason"
      healthy=0
      rm -f "$HEALTH_FILE"
    fi

    prev_state=${state:-$prev_state}
    prev_parent=${parent:-$prev_parent}
    prev_gm=${gm:-$prev_gm}
    prev_class=${class:-$prev_class}
    prev_announce=${announce:-$prev_announce}
    prev_sync=${sync:-$prev_sync}
    # Counters are compared only between two consecutive replies
    if [[ -n "$state" ]]; then
      prev_now=$now
      prev_rx_sync=$rx_sync
      prev_rx_fup=$rx_fup
      prev_rx_announce=$rx_announce
    else
      prev_now=""
    fi

    if [[ -n "$prev_state" ]] && (( SECONDS >= next_status )); then
      if [[ -n "$state" ]]; then
        log "status $state offset ${offset:--} ns path delay ${delay:--} ns" \
          "parent ${parent:--} grandmaster ${gm:--} class ${class:--}" \
          "announce timeouts ${announce:--} sync timeouts ${sync:--}" \
          "surplus Sync ${SURPLUS_TOTAL[Sync]} Follow_Up ${SURPLUS_TOTAL[Follow_Up]}" \
          "Announce ${SURPLUS_TOTAL[Announce]}"
      else
        log "status no management reply"
      fi
      next_status=$((SECONDS + STATUS_INTERVAL))
    fi

    sleep "$POLL_INTERVAL"
  done
}

monitor &
monitor_pid=$!

ptp4l "$@" &
ptp4l_pid=$!

set +e
wait "$ptp4l_pid"
ptp4l_rc=$?
set -e

cleanup "$ptp4l_rc"
