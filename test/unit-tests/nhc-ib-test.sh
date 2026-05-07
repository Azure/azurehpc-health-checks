#!/usr/bin/env bats

# Source nhc-test-common.sh first: it provides the AZ_NHC_ROOT fallback
# needed when running on the host with only NHC_DIR set.
source ${AZ_NHC_ROOT:-$NHC_DIR}/test/unit-tests/nhc-test-common.sh
source $AZ_NHC_ROOT/customTests/azure_common.nhc

azure_ib_link_flapping_test=( "azure_ib_link_flapping.nhc" "azure_gdr_detect.nhc" "azure_nccl_allreduce_ib_loopback.nhc" )
 
for check in "${azure_ib_link_flapping_test[@]}" ; do
    source $AZ_NHC_ROOT/customTests/$check
done

#Invalid File Input
@test "Check Invalid File Input" {
    fakeFile="filedoesnotexist"
    run check_ib_link_flapping 1 1 "$fakeFile"

    echo $output
    # Check that the file does not exist
    [[ "$output" == *"Warning - log file filedoesnotexist not found, skipping"* ]]
    # Check that the check is not ran
    [[ "$output" == *"IB Link flapping test skipped."* ]]
}

# Valid File with no link flaps
@test "Check Valid File Input" {
    filePath="$AZ_NHC_ROOT/test/data/1dev_6flap_syslog"
    lookback=24
    threshold=1
    run check_ib_link_flapping $lookback $threshold "$filePath"
    
    echo $output

    [[ "$output" == *"Checking log files: "*"$filePath"* ]]
    [[ "$output" == *"No IB devices exceeded link flap threshold ($threshold) in the last $lookback hours"* ]]
}  

@test "Check IB Device Count - 1 Device 6 Flaps" {
    filePath="$AZ_NHC_ROOT/test/data/1dev_6flap_syslog"
    lookback=24
    threshold=1

    now=$(date -d "2025-08-18 00:00:00" +%s)
    start_time=$((now - (lookback * 3600)))

    echo $now 
    echo $start_time

    get_linkflap_count "$filePath" "$start_time" "$now"

    echo "Awk file inputs " $awk_file_counts
    
    # Check 6 were detected for ib6
    [[ "$awk_file_counts" == *"6 ib6"* ]]
}

@test "Check IB Device Count - 1 Device 6 Flaps Small Lookback" {
    filePath="$AZ_NHC_ROOT/test/data/1dev_6flap_syslog"
    lookback=1
    threshold=1

    now=$(date -d "2025-08-19 00:00:00" +%s)
    start_time=$((now - (lookback * 3600)))

    echo $now 
    echo $start_time

    get_linkflap_count "$filePath" "$start_time" "$now"

    echo "Awk file inputs " $awk_file_counts

    # Check that no link flaps were detected
    [[ -z "$awk_file_counts" ]]
}

@test "Check IB Device Count - 0 Flaps Standard Lookback" {
    filePath="$AZ_NHC_ROOT/test/data/1dev_6flap_syslog"
    lookback=24
    threshold=1

    now=$(date -d "2025-08-19 00:00:00" +%s)
    start_time=$((now - (lookback * 3600)))

    echo $now 
    echo $start_time

    get_linkflap_count "$filePath" "$start_time" "$now"

    echo "Awk file inputs " $awk_file_counts

    # Check that no link flaps were detected
    [[ -z "$awk_file_counts" ]]
}

@test "detect_gdr_mode: defaults to dmabuf when memory_peers has no NVIDIA client and module is absent" {
    local tmp_dir
    tmp_dir=$(mktemp -d)
    mkdir -p "$tmp_dir/memory_peers"
    printf 'mlx5_ib 491520 0 - Live 0x0\n' > "$tmp_dir/modules"

    run env \
        __GDR_PROC_MODULES="$tmp_dir/modules" \
        __GDR_MEMORY_PEERS_DIR="$tmp_dir/memory_peers" \
        bash -c "source '$AZ_NHC_ROOT/customTests/azure_gdr_detect.nhc' && detect_gdr_mode"
    [ "$status" -eq 0 ]
    [ "$output" = "dmabuf" ]

    mkdir -p "$tmp_dir/memory_peers/amdgpu"
    run env \
        __GDR_PROC_MODULES="$tmp_dir/modules" \
        __GDR_MEMORY_PEERS_DIR="$tmp_dir/memory_peers" \
        bash -c "source '$AZ_NHC_ROOT/customTests/azure_gdr_detect.nhc' && detect_gdr_mode"
    rm -rf "$tmp_dir"

    [ "$status" -eq 0 ]
    [ "$output" = "dmabuf" ]
}

@test "check_nccl_allreduce_ib_loopback: preserves GDR_MODE and GPU count when TOPOFILE is empty" {
    local tmp_dir
    tmp_dir=$(mktemp -d)
    local args_file="$tmp_dir/mpirun_args"
    : > "$tmp_dir/modules"

    run env \
        __GDR_PROC_MODULES="$tmp_dir/modules" \
        __GDR_MEMORY_PEERS_DIR="$tmp_dir/nonexistent" \
        AZ_NHC_ROOT="$AZ_NHC_ROOT" \
        ARGS_FILE="$args_file" \
        bash -c '
            source "$AZ_NHC_ROOT/test/unit-tests/nhc-test-common.sh"
            source "$AZ_NHC_ROOT/customTests/azure_nccl_allreduce_ib_loopback.nhc"
            check_all_reduce_dependencies() { return 0; }
            nvidia-smi() { printf "GPU 0\nGPU 1\nGPU 2\nGPU 3\n"; }
            mpirun() {
                printf "%s\n" "$*" > "$ARGS_FILE"
                echo "# Avg bus bandwidth    : 52.5"
                return 0
            }
            check_nccl_allreduce_ib_loopback 48.0 1 16G
        '
    local captured=""
    if [[ -f "$args_file" ]]; then
        captured=$(<"$args_file")
    fi
    rm -rf "$tmp_dir"

    [ "$status" -eq 0 ]
    [[ "$output" == *"GDR mode: dmabuf"* ]]
    [[ "$captured" == *"-np 4 --map-by ppr:4:node"* ]]
    [[ "$captured" == *"-x NCCL_TOPO_FILE= "* ]]
    [[ "$captured" == *"-x NCCL_DMABUF_ENABLE=1"* ]]
}

