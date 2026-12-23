#include "CSensors.h"

#include <string.h>

enum { kSMCHandleEvent = 2, kSMCReadBytes = 5, kSMCReadKeyInfo = 9 };

typedef struct {
    uint8_t major, minor, build, reserved;
    uint16_t release;
} SMCVersion;

typedef struct {
    uint16_t version, length;
    uint32_t cpuLimit, gpuLimit, memoryLimit;
} SMCPowerLimits;

typedef struct {
    uint32_t dataSize, dataType;
    uint8_t attributes;
} SMCKeyInfo;

typedef struct {
    uint32_t key;
    SMCVersion version;
    SMCPowerLimits powerLimits;
    SMCKeyInfo keyInfo;
    uint8_t result, status, command;
    uint32_t data32;
    uint8_t bytes[32];
} SMCMessage;

_Static_assert(sizeof(SMCMessage) == 80, "layout must match the AppleSMC driver");

static uint32_t fourCharCode(const char *text) {
    return (uint32_t)(uint8_t)text[0] << 24 | (uint32_t)(uint8_t)text[1] << 16 |
           (uint32_t)(uint8_t)text[2] << 8 | (uint32_t)(uint8_t)text[3];
}

static bool call(io_connect_t connection, const SMCMessage *input, SMCMessage *output) {
    size_t size = sizeof(*output);
    kern_return_t status = IOConnectCallStructMethod(
        connection, kSMCHandleEvent, input, sizeof(*input), output, &size);
    return status == KERN_SUCCESS && output->result == 0;
}

io_connect_t CSensorsSMCOpen(void) {
    io_service_t service =
        IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) return 0;
    io_connect_t connection = 0;
    kern_return_t status = IOServiceOpen(service, mach_task_self(), 0, &connection);
    IOObjectRelease(service);
    return status == KERN_SUCCESS ? connection : 0;
}

bool CSensorsSMCRead(io_connect_t connection, const char *key, double *value) {
    if (strlen(key) != 4) return false;

    SMCMessage request = {.key = fourCharCode(key), .command = kSMCReadKeyInfo};
    SMCMessage info = {0};
    if (!call(connection, &request, &info)) return false;

    request.keyInfo.dataSize = info.keyInfo.dataSize;
    request.command = kSMCReadBytes;
    SMCMessage reply = {0};
    if (!call(connection, &request, &reply)) return false;

    uint32_t type = info.keyInfo.dataType;
    if (type == fourCharCode("flt ")) {
        float number;
        memcpy(&number, reply.bytes, sizeof(number));
        *value = number;
    } else if (type == fourCharCode("ui8 ")) {
        *value = reply.bytes[0];
    } else {
        return false;
    }
    return true;
}
