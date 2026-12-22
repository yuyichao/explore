#!/bin/zsh
# Run benchmark.jl on one core type of an Apple Silicon Mac:
#
#   ./run_macos.sh super|perf [+channel] > benchmark-<name>.txt
#
#   super     P-cores ("Super" on M5)
#   perf      E-cores ("Performance" on M5), at their full clock
#   +channel  juliaup channel, e.g. +1.13 (default: juliaup's default)
#
# macOS has no CPU affinity on Apple Silicon (ignored even for root, and CPUs
# can't be taken offline), so the core type is chosen through the scheduler:
#
#   super  user-interactive QoS, which runs on the P-cores.
#   perf   only background QoS is placed on the E-cores while P-cores are free,
#          and it also holds their clock low (1.3-2.6 GHz on the M5). So instead,
#          one spinner per P-core keeps the P-cores busy, and the benchmark
#          runs at utility QoS, which then goes to the E-cores at full clock
#          (4.38 GHz on the M5). The spinners are stopped on exit.
#
# run_qos.jl prints the CPU number and the clock before and after the benchmark
# to stderr, to check where it ran. Keep the machine otherwise idle (including
# any VM).
set -e
cd "$(dirname "$0")"
case $1 in
    super) qos=user-interactive ;;
    perf) qos=utility ;;
    *) echo "usage: $0 super|perf [+channel]" >&2; exit 1 ;;
esac
shift
export PATH=$HOME/.juliaup/bin:$PATH
spinners=()
stop_spinners() { (( ${#spinners} )) && kill $spinners 2>/dev/null; spinners=() }
trap stop_spinners EXIT
trap 'stop_spinners; exit 130' INT TERM
if [[ $qos == utility ]]; then
    np=$(sysctl -n hw.perflevel0.logicalcpu)  # perflevel0: the fastest core type
    for i in {1..$np}; do
        yes > /dev/null &
        spinners+=($!)
    done
    echo "# $np spinners on the P-cores: $spinners" >&2
    sleep 1
fi
julia "$@" -O3 run_qos.jl $qos
