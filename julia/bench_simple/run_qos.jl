# julia -O3 run_qos.jl super|perf
#
# Runs benchmark.jl with the main thread's QoS set so that macOS schedules it on
# one core type of an Apple Silicon Mac (see run_macos.sh). Prints the Julia
# version and the clock (measured with a dependent `add` chain, 1 cycle per add)
# before and after the benchmark to stderr, to check where it ran.

const QOS = Dict("super" => 0x21,  # QOS_CLASS_USER_INTERACTIVE: P-cores ("Super" on M5)
                 "perf" => 0x09)   # QOS_CLASS_BACKGROUND: E-cores ("Performance" on M5)

# n * 100 dependent adds in inline asm
addchain(n::Int) = Base.llvmcall("""
    %s = call {i64, i64} asm sideeffect "1:\\0A.rept 100\\0Aadd \$0, \$0, #1\\0A.endr\\0Asubs \$1, \$1, #1\\0Ab.ne 1b", "=r,=r,0,1"(i64 0, i64 %0)
    %r = extractvalue {i64, i64} %s, 0
    ret i64 %r
    """, Int, Tuple{Int}, n)

function ghz()
    addchain(1000)
    best = typemax(UInt64)
    for _ in 1:20
        t0 = time_ns()
        addchain(100_000)
        best = min(best, time_ns() - t0)
    end
    return 1e7 / best
end

length(ARGS) == 1 && haskey(QOS, ARGS[1]) || error("usage: julia run_qos.jl super|perf")
qos = QOS[ARGS[1]]
if Sys.isapple()
    r = ccall(:pthread_set_qos_class_self_np, Cint, (Cuint, Cint), qos, 0)
    r == 0 || error("pthread_set_qos_class_self_np failed: $r")
else
    @warn "not macOS: QoS not set (use taskset on Linux)"
end
# The new QoS takes effect when the thread is next scheduled: block briefly so it
# is placed again on wakeup, then run long enough for the clock to ramp up.
sleep(0.2)
foreach(_ -> ghz(), 1:20)
println(stderr, "# Julia ", VERSION, " (", Sys.CPU_NAME, "), ", ARGS[1], " (QoS ", repr(qos),
        "), clock before: ", round(ghz(), digits=2), " GHz")
include(joinpath(@__DIR__, "benchmark.jl"))
println(stderr, "# clock after: ", round(ghz(), digits=2), " GHz")
