# Az NHC Docker #

## OverView ##

Azure NHC runs in Docker containers with either the Nvidia or AMD runtime
enabled. Container dependencies vary by image and are independent of the host
operating system.

There are two ways of running Az NHC, with the provided run script and also as a stand alone container.

The container can be used on Nvidia or AMD GPU as well as CPU based SKUs. The [run script](../run-health-checks.sh) automaticly addresses the differences. If launching the container manually refer to the [Alternative Method Instructions](#alternative-method-instructions) section for guidance.

## Prerequisites ##

- Docker installed
- Sudo access to run the container

## Obtaining the Docker Image ##

The docker image is available publicly and can be pulled down the following ways:

- Using the [pull script](./pull-image-mcr.sh). ```sudo ./pull-image-mcr.sh cuda```
- Directly calling the the docker pull command: ```sudo docker pull mcr.microsoft.com/aznhc/aznhc-nv:latest``` or ```docker pull mcr.microsoft.com/aznhc/aznhc-rocm:latest```

Notes:

- To view the latest Nvidia/CUDA image current software versions take a look at [versions.json](./versions.json) (tool versions, sha256 checksums and download URLs used by the [CUDA Dockerfile](./azure-nvrt-nhc.dockerfile)) and the Dockerfile's base image
- To view the latest AMD/ROCm image current software versions take a look at the [ROCm Dockerfile](./azure-rocm-nhc.dockerfile)

#### Updating pinned versions (Nvidia/CUDA image) ####

1. Edit `version` (and `git_hash` for perftest) in [versions.json](./versions.json). Renovate opens these PRs automatically for tracked tools.
2. Refresh checksums: `python dockerfile/versions.py refresh` (use `--check` to verify only).
3. Regenerate the Component Governance manifest: `python dockerfile/versions.py cgmanifest` (use `--check` to verify only).

The Docker build fails if a downloaded file does not match its pinned sha256.


### aarch64 / Grace (GB200, GB300, ...) SKUs ###

Grace-based Nvidia SKUs use a separate arm64-native image, tagged `mcr.microsoft.com/aznhc/aznhc-nv:aarch64`. It is built from the [aarch64 CUDA Dockerfile](./azure-nvrt-nhc-aarch64.dockerfile) using Ubuntu 24.04, CUDA 13, and DOCA-Host packages. STREAM is not currently included in this image.

- `run-health-checks.sh` auto-selects this image whenever it detects `uname -m == aarch64`, so no extra flags are needed on Grace hosts.
- Pull it explicitly with: ```sudo ./pull-image-mcr.sh cuda-arm```
- Build it locally with: ```sudo ./build_image.sh cuda-arm``` (must be run on an aarch64 host with Docker's arm64 default platform)
- GPUDirect RDMA (`check_ib_bw_gdr`) requires the `nvidia_peermem` kernel module to be loaded on the **host** (`sudo modprobe nvidia-peermem`). If it isn't loaded, GDR IB tests fail with `Couldn't allocate MR with error=14`, which can look like a hardware fault but is a missing host module.

## Run Modes ##

### Prefered Method: Run Script ###

The run script provides additional features that allow for customizations and extension of tests. See the [run script](../run-health-checks.sh) help menu for more details. This method is recommended above the others because it allows for dynamic customizations  of conf files and provides an output log file by default.

#### Prefered Method Instructions ####

These instructions will launch NHC with default settings. Additional customizations can be provided via arguments.

1. Clone the latest release of Az NHC (Azurehpc Health Checks)
2. Check if you have the docker image: ```sudo docker image ls```
3. If not, pull it down see [Obtaining the Docker Image](#obtaining-the-docker-image)
4. Now you can run NHC: ```sudo ./run-health-checks.sh```
5. Depending on the SKU, the default health checks can usually take up to 5 minutes to run. Time out is set to 500 seconds but can be changed via argument.
6. By default the output log path will be ```/path to current directory/health.log```. This can be changed via argument.

### Alternative Method: Manual Docker Launch ###

This method should be used when no customizations are needed. Care must be used to mount the syslog/message log or XID and IB Link flap tests will be skipped.

#### Alternative Method Instructions ####

1. Check if you have the docker image: ```sudo docker image ls```
2. If not, pull it down see [Obtaining the Docker Image](#obtaining-the-docker-image)
3. Locate your syslog or message log. Usually located in /var/log/ directory
4. See the following examples of how to launch manually:
   - With output and syslog provided:

   ```bash
    NVIDIA_RT="--runtime=nvidia" # only for GPU SKUs, Omit for non-gpu
    DOCK_IMG_NAME="mcr.microsoft.com/aznhc/aznhc-nv"
    # Host-side paths. AZ_NHC_ROOT only exists *inside* the container
    # (set by the dockerfile ENV) — on the host you must use real paths.
    NHC_DIR=$(pwd)                                   # repo root on the host
    OUTPUT_PATH=$NHC_DIR/aznhc.log                   # log file on the host
    kernel_log=/var/log/syslog
    touch "$OUTPUT_PATH"

    # The container's working dir is /azure-nhc — that's where mounts must land.
    DOCKER_RUN_ARGS="--name=aznhc --net=host --rm ${NVIDIA_RT} --cap-add SYS_ADMIN --cap-add=CAP_SYS_NICE --privileged --shm-size=8g \
        -v $OUTPUT_PATH:/azure-nhc/output/aznhc.log \
        -v ${kernel_log}:/azure-nhc/syslog \
        -v $NHC_DIR/customTests:/azure-nhc/customTests"
    sudo docker run ${DOCKER_RUN_ARGS}  "${DOCK_IMG_NAME}" bash -c "/azure-nhc/aznhc-entrypoint.sh"
   ```

   - With minimum mounted volumes:

   ```bash
    # This example would skip XID and IB link flap tests as the syslog is not mounted
    # This example also does not mount an output file. This means results will be printed to STDOUT.
    NVIDIA_RT="--runtime=nvidia" # only for GPU SKUs, omit for non-gpu
    DOCK_IMG_NAME="mcr.microsoft.com/aznhc/aznhc-nv"
    DOCKER_RUN_ARGS="--name=aznhc --net=host --rm ${NVIDIA_RT} --cap-add SYS_ADMIN --cap-add=CAP_SYS_NICE --privileged --shm-size=8g"
    sudo docker run ${DOCKER_RUN_ARGS}  "${DOCK_IMG_NAME}" bash -c "/azure-nhc/aznhc-entrypoint.sh"
   ```
