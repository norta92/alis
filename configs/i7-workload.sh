#!/usr/bin/env bash
# Run as a regular user on the target PC.
set -eu
available=$(awk '/^MemAvailable:/ {print int($2/2097152)}' /proc/meminfo)
jobs=$(nproc)
(( jobs <= 12 )) || jobs=12
(( jobs <= available )) || jobs=$available
(( jobs >= 1 )) || jobs=1

case "${1:-}" in
    build)
        shift
        # Limit concurrency to this invocation, including nested CMake builds.
        export CMAKE_BUILD_PARALLEL_LEVEL="$jobs"
        export CMAKE_C_COMPILER_LAUNCHER=ccache CMAKE_CXX_COMPILER_LAUNCHER=ccache
        export CCACHE_MAXSIZE=4G
        echo "Parallel jobs: $jobs"
        case "${1:-}" in
            make|ninja) exec "$1" -j"$jobs" "${@:2}" ;;
            cmake) exec "$@" ;;
            *) echo "Expected make, ninja or cmake" >&2; exit 2 ;;
        esac
        ;;
    bench)
        [[ -f ${2:-} ]] || { echo "Provide a GGUF file" >&2; exit 2; }
        exec "${LLAMA_BENCH:-llama-bench}" -m "$2" -ngl 0 -t 4,8,12,16 -p 512 -n 128 -r 3
        ;;
    *) echo "Usage: bash $0 build make|ninja|cmake ... or bench model.gguf" >&2; exit 2 ;;
esac
