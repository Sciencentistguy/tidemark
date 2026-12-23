use std::ptr::NonNull;

use objc2_core_foundation::{CFAllocator, CFArray, CFDictionary, CFNumber, CFRetained, CFString, CFType};
use objc2_io_kit::{IOHIDEventSystemClient, IOHIDServiceClient};

const APPLE_VENDOR_USAGE_PAGE: i32 = 0xff00;
const TEMPERATURE_SENSOR_USAGE: i32 = 5;
const TEMPERATURE_EVENT_TYPE: i32 = 15;
const TEMPERATURE_FIELD: i32 = TEMPERATURE_EVENT_TYPE << 16;

// Private IOKit interface: the only unprivileged source of Apple silicon temperatures.
unsafe extern "C" {
    fn IOHIDEventSystemClientCreate(allocator: Option<&CFAllocator>) -> Option<NonNull<IOHIDEventSystemClient>>;
    fn IOHIDEventSystemClientSetMatching(client: &IOHIDEventSystemClient, matching: &CFDictionary) -> i32;
    fn IOHIDServiceClientCopyEvent(
        service: &IOHIDServiceClient,
        event_type: i64,
        options: i32,
        timestamp: i64,
    ) -> Option<NonNull<CFType>>;
    fn IOHIDEventGetFloatValue(event: &CFType, field: i32) -> f64;
}

type Owned<T> = Option<NonNull<T>>;

#[unsafe(export_name = "CSensorsThermalClientCreate")]
extern "C" fn thermal_client_create() -> Owned<IOHIDEventSystemClient> {
    // SAFETY: the function returns a new reference, or null.
    let client = unsafe { IOHIDEventSystemClientCreate(None).map(|client| CFRetained::from_raw(client)) }?;
    let matching = CFDictionary::from_slices(
        &[&*CFString::from_static_str("PrimaryUsagePage"), &*CFString::from_static_str("PrimaryUsage")],
        &[&*CFNumber::new_i32(APPLE_VENDOR_USAGE_PAGE), &*CFNumber::new_i32(TEMPERATURE_SENSOR_USAGE)],
    );
    // SAFETY: the dictionary holds the types that the matching keys expect.
    unsafe { IOHIDEventSystemClientSetMatching(&client, matching.as_opaque()) };
    Some(CFRetained::into_raw(client))
}

#[unsafe(export_name = "CSensorsThermalClientCopySensors")]
extern "C" fn thermal_client_copy_sensors(client: &IOHIDEventSystemClient) -> Owned<CFArray> {
    client.services().map(CFRetained::into_raw)
}

#[unsafe(export_name = "CSensorsCopyName")]
extern "C" fn copy_name(sensor: &IOHIDServiceClient) -> Owned<CFString> {
    let name = sensor.property(&CFString::from_static_str("Product"))?;
    name.downcast().ok().map(CFRetained::into_raw)
}

#[unsafe(export_name = "CSensorsReadTemperature")]
extern "C" fn read_temperature(sensor: &IOHIDServiceClient, celsius: &mut f64) -> bool {
    // SAFETY: the function returns a new reference, or null.
    let event = unsafe {
        IOHIDServiceClientCopyEvent(sensor, TEMPERATURE_EVENT_TYPE.into(), 0, 0)
            .map(|event| CFRetained::from_raw(event))
    };
    // SAFETY: the event is a temperature event, which has this field.
    event.map(|event| *celsius = unsafe { IOHIDEventGetFloatValue(&event, TEMPERATURE_FIELD) }).is_some()
}
