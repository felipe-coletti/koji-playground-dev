#!/bin/sh
# Compiles or runs the program of one run of the playground, in its directory (which holds main.kj),
# with limits: of time, of memory, of the size of what it writes and of the processes it makes, and
# without network. What the step writes goes to files of the directory, which the server reads (the
# limit of the size of files caps them).
#
#     sandbox/run.sh compile <directory>    kojic build main.kj -o main: compile.out
#     sandbox/run.sh run <directory>        ./main: stdout and stderr
#     sandbox/run.sh check .                whether the sandbox can work here
#
# Its exit code is that of the step: 124 (or 137) when the time ran out, 153 (SIGXFSZ) when it
# wrote too much. When the sandbox itself cannot work, it says why on its own stderr (what the step
# writes never goes there) and exits with 2.
#
# The variable KOJIC names the compiler (kojic, on the PATH, by default), RUN_SECONDS the time a
# program may run (10 by default), and NETWORK who keeps programs off the network: `sandbox` (the
# default), with a user namespace of its own, which it then must be able to make, or `host`, when
# the host gives the machine no network out.
#
# These limits keep one run from taking the machine; the isolation of runs from the machine and
# from each other is the host's (a container per run, without credentials).
set -u

if [ $# -ne 2 ]; then
    echo "usage: $0 compile|run <directory>" >&2
    exit 2
fi

step=$1
directory=$2
cd "$directory" || exit 2

# Without network: in a namespace of its own, or on a machine that has none.
isolated=''

case ${NETWORK:-sandbox} in
sandbox)
    if ! unshare --map-root-user --net true 2> /dev/null; then
        echo "$0: this machine does not let the sandbox make a user namespace, to run programs without network; let it (in Docker, a seccomp profile that allows unshare), or give the machine no network out and set NETWORK=host (PLAYGROUND_NETWORK, to the server)" >&2
        exit 2
    fi

    isolated='unshare --map-root-user --net'
    ;;
host) ;;
*)
    echo "$0: NETWORK is sandbox or host, not $NETWORK" >&2
    exit 2
    ;;
esac

megabytes() {
    echo $(($1 * 1024 * 1024))
}

case $step in
check)
    exit 0
    ;;
compile)
    # The compiler needs more memory than most programs, the time to compile a long one, and room
    # for the executable it writes.
    exec $isolated timeout --kill-after=1 20 \
        prlimit --as="$(megabytes 2048)" --fsize="$(megabytes 64)" --nproc=256 \
        "${KOJIC:-kojic}" build main.kj -o main > compile.out 2>&1
    ;;
run)
    # Two threads for its tasks, whatever the processors of the machine.
    exec env -i PATH=/usr/bin:/bin HOME="$PWD" LANG=C.UTF-8 KOJI_THREADS=2 \
        $isolated timeout --kill-after=1 "${RUN_SECONDS:-10}" \
        prlimit --as="$(megabytes 512)" --fsize="$(megabytes 1)" --nproc=256 --core=0 \
        ./main < /dev/null > stdout 2> stderr
    ;;
*)
    echo "$0: the step is compile or run, not $step" >&2
    exit 2
    ;;
esac
