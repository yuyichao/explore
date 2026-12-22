#!/bin/zsh
# Run benchmark.jl on one particular core of an Apple Silicon Mac (needs root):
#
#   sudo cpuctl list                      # find the CPU numbers of each cluster
#   sudo ./run_macos_pinned.sh super|perf <keep> <cpu>... [-- +channel] > out.txt
#
#   super|perf  core type, as for run_macos.sh (sets the QoS that steers the
#               thread to that cluster)
#   <keep>      the CPU to run on
#   <cpu>...    the other CPUs of the same cluster; they are taken offline for
#               the run and brought back online afterwards (also on error or ^C)
#   +channel    juliaup channel, after `--`
#
# macOS has no CPU affinity on Apple Silicon, even for root (the scheduler's
# thread-binding sysctls exist only on development kernels). This takes the
# rest of the cluster offline instead, so the QoS-steered thread can only land
# on <keep>. System threads of the same QoS can still share that core, so keep
# the machine idle. The benchmark itself runs as the user who called sudo.
set -e
cd "$(dirname "$0")"
[[ $(id -u) == 0 ]] || { echo "needs root: sudo $0 $*" >&2; exit 1; }
[[ ($1 == super || $1 == perf) && $# -ge 3 ]] || {
    echo "usage: sudo $0 super|perf <keep> <cpu>... [-- +channel]" >&2; exit 1; }
kind=$1 keep=$2
shift 2
offl=()
while (( $# )) && [[ $1 != -- ]]; do offl+=($1); shift; done
[[ $1 == -- ]] && shift
user=${SUDO_USER:?run this through sudo}
(( ${offl[(Ie)$keep]} == 0 )) || { echo "<keep> is in the offline list" >&2; exit 1; }

restored=0
restore() {
    (( restored )) && return
    restored=1
    cpuctl online $offl || echo "WARNING: cpuctl online $offl failed; check: sudo cpuctl list" >&2
}
echo "# before:" >&2
cpuctl list >&2
trap restore EXIT
trap 'restore; exit 130' INT TERM
cpuctl offline $offl
echo "# offline: $offl; running on cpu $keep" >&2
cpuctl list >&2
sudo -u "$user" -H zsh -c 'export PATH=$HOME/.juliaup/bin:$PATH; exec julia "$@"' \
    julia "$@" -O3 run_qos.jl "$kind"
