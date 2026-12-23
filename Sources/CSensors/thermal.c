#include "CSensors.h"

// Private IOKit interface: the only unprivileged source of Apple silicon temperatures.
typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;

extern IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef);
extern int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef, CFDictionaryRef);
extern CFArrayRef IOHIDEventSystemClientCopyServices(IOHIDEventSystemClientRef);
extern IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef, int64_t, int32_t, int64_t);
extern CFTypeRef IOHIDServiceClientCopyProperty(IOHIDServiceClientRef, CFStringRef);
extern double IOHIDEventGetFloatValue(IOHIDEventRef, int32_t);

enum {
    kAppleVendorUsagePage = 0xff00,
    kTemperatureSensorUsage = 5,
    kTemperatureEventType = 15,
    kTemperatureField = kTemperatureEventType << 16,
};

CFTypeRef CSensorsThermalClientCreate(void) {
    IOHIDEventSystemClientRef client = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
    if (!client) return NULL;

    int page = kAppleVendorUsagePage, usage = kTemperatureSensorUsage;
    CFNumberRef pageNumber = CFNumberCreate(NULL, kCFNumberIntType, &page);
    CFNumberRef usageNumber = CFNumberCreate(NULL, kCFNumberIntType, &usage);
    const void *keys[] = {CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage")};
    const void *values[] = {pageNumber, usageNumber};
    CFDictionaryRef matching = CFDictionaryCreate(
        NULL, keys, values, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    IOHIDEventSystemClientSetMatching(client, matching);
    CFRelease(matching);
    CFRelease(usageNumber);
    CFRelease(pageNumber);
    return client;
}

CFArrayRef CSensorsThermalClientCopySensors(CFTypeRef client) {
    return IOHIDEventSystemClientCopyServices((IOHIDEventSystemClientRef)(uintptr_t)client);
}

CFStringRef CSensorsCopyName(CFTypeRef sensor) {
    CFTypeRef name =
        IOHIDServiceClientCopyProperty((IOHIDServiceClientRef)(uintptr_t)sensor, CFSTR("Product"));
    if (name && CFGetTypeID(name) != CFStringGetTypeID()) {
        CFRelease(name);
        return NULL;
    }
    return name;
}

bool CSensorsReadTemperature(CFTypeRef sensor, double *celsius) {
    IOHIDEventRef event = IOHIDServiceClientCopyEvent(
        (IOHIDServiceClientRef)(uintptr_t)sensor, kTemperatureEventType, 0, 0);
    if (!event) return false;
    *celsius = IOHIDEventGetFloatValue(event, kTemperatureField);
    CFRelease(event);
    return true;
}
