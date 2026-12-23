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

void CSensorsEnumerateTemperatures(CFTypeRef client, void (^handler)(const char *, double)) {
    CFArrayRef services =
        IOHIDEventSystemClientCopyServices((IOHIDEventSystemClientRef)(uintptr_t)client);
    if (!services) return;

    for (CFIndex index = 0; index < CFArrayGetCount(services); index++) {
        IOHIDServiceClientRef service =
            (IOHIDServiceClientRef)(uintptr_t)CFArrayGetValueAtIndex(services, index);
        CFTypeRef name = IOHIDServiceClientCopyProperty(service, CFSTR("Product"));
        IOHIDEventRef event = IOHIDServiceClientCopyEvent(service, kTemperatureEventType, 0, 0);
        char buffer[128];
        if (name && event && CFGetTypeID(name) == CFStringGetTypeID() &&
            CFStringGetCString(name, buffer, sizeof(buffer), kCFStringEncodingUTF8)) {
            handler(buffer, IOHIDEventGetFloatValue(event, kTemperatureField));
        }
        if (event) CFRelease(event);
        if (name) CFRelease(name);
    }
    CFRelease(services);
}
