#!/bin/bash
# run_local.sh -- run the same CP8D flow on a workstation (W0: RHEL 9 + podman, or any docker host)
# usage (from the repo root):  bash flow/run_local.sh [tag] ["stages"]
#   bash flow/run_local.sh l1
#   bash flow/run_local.sh l2 "route sta gds drc lvs"     # resume (needs runs/l2 from an earlier run)
# Outputs: runs/<tag>/{console.log,logs,reports,results}
# Needs SCL_KIT = host path of a SCL_0.8-um-PDK clone (or SCL's download folder holding SCL_CP8D_PDK_v1/):
#   SCL_KIT=~/SCL_0.8-um-PDK bash flow/run_local.sh l1
# Do NOT source cadence.bash / sclenv in this shell: env.sh derives PDK_ROOT from SCL_KIT itself.
set -o pipefail
cd "$(dirname "$0")/.."
TAG=${1:-local}
STAGES=${2:-"synth fp pdn place cts route sta gds drc lvs frame"}
IMG=ghcr.io/the-openroad-project/openlane:ff5509f65b17bfa4068d5336495ab1718987ff69-amd64
ENG=$(command -v podman || command -v docker) || { echo "need podman or docker"; exit 1; }
[ -d "$SCL_KIT/SCL_CP8D_PDK_v1" ] || { echo "set SCL_KIT to a SCL_0.8-um-PDK clone"; exit 1; }
mkdir -p runs/$TAG
VOL="$PWD:/work"; KV="$SCL_KIT:/kit:ro"
[[ $ENG == *podman ]] && { VOL="$PWD:/work:Z"; KV="$SCL_KIT:/kit:ro,z"; }   # SELinux relabel on RHEL
USR="-u $(id -u):$(id -g)"; [[ $ENG == *podman ]] && USR="--userns=keep-id"
$ENG run --rm $USR -v "$VOL" -v "$KV" -e SCL_KIT=/kit -w /work -e STAGES="$STAGES" -e RUN_DIR=/work/runs/$TAG \
  ${EXTRA_ENV:+$(for kv in $EXTRA_ENV; do printf -- '-e %s ' "$kv"; done)} \
  $IMG bash flow/run_flow.sh 2>&1 | tee runs/$TAG/console.log
