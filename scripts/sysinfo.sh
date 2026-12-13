#!/usr/bin/env bash
# sysinfo.sh: report the host environment.
#
# Written in portable POSIX shell syntax; run by bash so that
# `set -o pipefail` is honoured on every distro (dash's /bin/sh may not).
set -euo pipefail

section() {
  printf '\n== %s ==\n' "$1"
}

section "User"
printf 'User:          %s\n' "$(id -un)"
printf 'Effective UID: %s\n' "$(id -u)"

section "Host"
printf 'Hostname:       %s\n' "$(hostname)"
printf 'Kernel release: %s\n' "$(uname -r)"

section "Date (ISO-8601)"
date -u '+%Y-%m-%dT%H:%M:%SZ'

section "Disk usage"
df -h /

section "Memory usage"
if command -v free >/dev/null 2>&1; then
  free -h
else
  # Fallback for systems without procps (e.g. minimal containers).
  grep -E '^(MemTotal|MemFree|MemAvailable):' /proc/meminfo
fi

section "Docker daemon"
if ! command -v docker >/dev/null 2>&1; then
  echo "docker: not installed"
elif docker info >/dev/null 2>&1; then
  printf 'docker: running (server %s)\n' "$(docker info --format '{{.ServerVersion}}')"
else
  echo "docker: installed but daemon not reachable"
fi
