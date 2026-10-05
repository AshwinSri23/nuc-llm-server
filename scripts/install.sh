#!/usr/bin/env bash
# One-command install/update of the server on this machine: sets up Ansible in .venv, then runs the playbook locally.
# Usage: scripts/install.sh [site.yml|uninstall.yml]   (default site.yml; extra args are passed to ansible-playbook)
set -euo pipefail
cd "$(dirname "$0")/.."
[ -x .venv/bin/ansible-playbook ] || { python3 -m venv .venv && .venv/bin/pip install -q -r requirements.txt; }
cd ansible
PLAYBOOK=${1:-site.yml}; shift || true
BECOME=(); sudo -n true 2>/dev/null || BECOME=(--ask-become-pass)
exec ../.venv/bin/ansible-playbook -i inventory/local.yml "${BECOME[@]}" "$PLAYBOOK" "$@"
