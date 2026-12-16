import os
from types import SimpleNamespace

NVML_FI_DEV_NVLINK_LINK_COUNT = 91
NVML_SUCCESS = 0
NVML_ERROR_NOT_SUPPORTED = 3
NVML_FEATURE_DISABLED = 0


class NVMLError(Exception):
    pass


def nvmlInit():
    pass


def nvmlShutdown():
    pass


def nvmlDeviceGetCount():
    return len(os.environ["NVLINK_TEST_STATES"].split(","))


def nvmlDeviceGetHandleByIndex(index):
    return os.environ["NVLINK_TEST_STATES"].split(",")[index]


def nvmlDeviceGetFieldValues(device, fields):
    if device == "unsupported":
        return [SimpleNamespace(nvmlReturn=NVML_ERROR_NOT_SUPPORTED)]
    return [SimpleNamespace(nvmlReturn=NVML_SUCCESS, value=SimpleNamespace(uiVal=len(device)))]


def nvmlDeviceGetNvLinkState(device, index):
    if device[index] == "x":
        raise NVMLError("Permission denied")
    return int(device[index])
