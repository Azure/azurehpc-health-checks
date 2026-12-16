import argparse
import sys

try:
    import pynvml as nvml
except ModuleNotFoundError as error:
    if error.name != "pynvml":
        raise
    sys.exit("NVLink check requires nvidia-ml-py (pynvml)")


def read_link_states(index):
    device = nvml.nvmlDeviceGetHandleByIndex(index)
    field, = nvml.nvmlDeviceGetFieldValues(device, [nvml.NVML_FI_DEV_NVLINK_LINK_COUNT])
    if field.nvmlReturn == nvml.NVML_ERROR_NOT_SUPPORTED:
        return None
    if field.nvmlReturn != nvml.NVML_SUCCESS:
        raise nvml.NVMLError(field.nvmlReturn)

    return [
        nvml.nvmlDeviceGetNvLinkState(device, link)
        for link in range(field.value.uiVal)
    ]


def check_links(minimum):
    gpu_count = nvml.nvmlDeviceGetCount()
    if gpu_count == 0:
        print("NVML found no NVIDIA GPUs", file=sys.stderr)
        return 2

    messages = []
    for index in range(gpu_count):
        try:
            states = read_link_states(index)
        except nvml.NVMLError as error:
            print(f"GPU {index}: NVML query failed: {error}", file=sys.stderr)
            return 2

        if states is None:
            if minimum:
                print(f"GPU {index}: NVLink status is not supported by NVML", file=sys.stderr)
                return 2
            continue
        if not states and not minimum:
            continue

        inactive = [
            str(link) for link, state in enumerate(states)
            if state == nvml.NVML_FEATURE_DISABLED
        ]
        active = len(states) - len(inactive)
        required = len(states) if minimum is None else max(1, minimum)
        message = f"GPU {index} has {active}/{len(states)} active NVLinks (expected at least {required})"
        if inactive:
            message += f"; inactive links: {', '.join(inactive)}"
        if active < required:
            print(message)
            return 3  # Confirmed link failure, mapped to NHC2016 by the NHC wrapper.
        messages.append(message)

    for message in messages:
        print(message)
    return 0


def main():
    parser = argparse.ArgumentParser(description="Check NVIDIA GPU NVLink state using NVML")
    parser.add_argument(
        "minimum", nargs="?", type=int, help="minimum active links per GPU (default: all)"
    )
    args = parser.parse_args()
    if args.minimum is not None and args.minimum < 0:
        parser.error("minimum must not be negative")

    try:
        nvml.nvmlInit()
        try:
            return check_links(args.minimum)
        finally:
            nvml.nvmlShutdown()
    except nvml.NVMLError as error:
        print(f"NVML query failed: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
