#!/bin/zsh
# Run benchmark.jl on one core type of an Apple Silicon Mac:
#
#   ./run_macos.sh super|perf [+channel] > benchmark-<name>.txt
#
#   super     P-cores ("Super" on M5): user-interactive QoS
#   perf      E-cores ("Performance" on M5): background QoS
#   +channel  juliaup channel, e.g. +1.13 (default: juliaup's default)
#
# macOS can't pin a thread to a particular core: the affinity API
# (THREAD_AFFINITY_POLICY) is ignored on Apple Silicon, and the scheduler
# places threads by QoS. So run_qos.jl sets the main thread's QoS (only the
# main thread does any work) and prints the clock before and after the
# benchmark to stderr, to check which core type it ran on. Keep the machine
# otherwise idle (including any VM).
set -e
cd "$(dirname "$0")"
[[ $1 == super || $1 == perf ]] || { echo "usage: $0 super|perf [+channel]" >&2; exit 1; }
kind=$1
shift
export PATH=$HOME/.juliaup/bin:$PATH
exec julia "$@" -O3 run_qos.jl "$kind"
