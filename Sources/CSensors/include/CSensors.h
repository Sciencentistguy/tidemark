#pragma once

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <mach/mach.h>
#include <stdbool.h>

CF_ASSUME_NONNULL_BEGIN

/// Swift 6 rejects the mutable global behind `mach_task_self()`.
static inline mach_port_t CSensorsTaskSelf(void) { return mach_task_self(); }

/// Returns 0 when the SMC cannot be opened.
io_connect_t CSensorsSMCOpen(void);
/// `key` must be a four-character SMC key such as "PSTR".
bool CSensorsSMCRead(io_connect_t connection, const char *key, double *value);

CFTypeRef _Nullable CSensorsThermalClientCreate(void) CF_RETURNS_RETAINED;
CFArrayRef _Nullable CSensorsThermalClientCopySensors(CFTypeRef client) CF_RETURNS_RETAINED;
CFStringRef _Nullable CSensorsCopyName(CFTypeRef sensor) CF_RETURNS_RETAINED;
bool CSensorsReadTemperature(CFTypeRef sensor, double *celsius);

CF_ASSUME_NONNULL_END
