use std::{
    ffi::{CStr, c_char},
    mem::{offset_of, size_of},
    ptr::from_ref,
};

use libc::KERN_SUCCESS;
use objc2_core_foundation::CFRetained;
use objc2_io_kit::{
    IOConnectCallStructMethod, IOObjectRelease, IOServiceGetMatchingService, IOServiceMatching, IOServiceOpen,
    io_connect_t, kIOMainPortDefault,
};

use crate::task_self;

const HANDLE_EVENT: u32 = 2;
const READ_BYTES: u8 = 5;
const READ_KEY_INFO: u8 = 9;

// Padding is explicit so that no uninitialised bytes are sent to the driver.

#[repr(C)]
#[derive(Default)]
struct Version {
    major: u8,
    minor: u8,
    build: u8,
    reserved: u8,
    release: u16,
    padding: [u8; 2],
}

#[repr(C)]
#[derive(Default)]
struct PowerLimits {
    version: u16,
    length: u16,
    cpu: u32,
    gpu: u32,
    memory: u32,
}

#[repr(C)]
#[derive(Default)]
struct KeyInfo {
    data_size: u32,
    data_type: u32,
    attributes: u8,
    padding: [u8; 3],
}

#[repr(C)]
#[derive(Default)]
struct Message {
    key: u32,
    version: Version,
    power_limits: PowerLimits,
    key_info: KeyInfo,
    result: u8,
    status: u8,
    command: u8,
    padding: u8,
    data32: u32,
    bytes: [u8; 32],
}

// The layout must match the AppleSMC driver.
const _: () = {
    assert!(size_of::<Message>() == 80);
    assert!(offset_of!(Message, key) == 0);
    assert!(offset_of!(Message, version) == 4);
    assert!(offset_of!(Message, power_limits) == 12);
    assert!(offset_of!(Message, key_info.data_size) == 28);
    assert!(offset_of!(Message, key_info.data_type) == 32);
    assert!(offset_of!(Message, result) == 40);
    assert!(offset_of!(Message, status) == 41);
    assert!(offset_of!(Message, command) == 42);
    assert!(offset_of!(Message, data32) == 44);
    assert!(offset_of!(Message, bytes) == 48);
};

impl Message {
    fn send(&self, connection: io_connect_t) -> Option<Message> {
        let mut reply = Message::default();
        let mut size = size_of::<Message>();
        // SAFETY: both pointers are to live messages of the sizes given.
        let status = unsafe {
            IOConnectCallStructMethod(
                connection,
                HANDLE_EVENT,
                from_ref(self).cast(),
                size_of::<Message>(),
                (&raw mut reply).cast(),
                &raw mut size,
            )
        };
        (status == KERN_SUCCESS && reply.result == 0).then_some(reply)
    }
}

fn open() -> Option<io_connect_t> {
    // SAFETY: the name is a valid C string, and the lookup consumes the dictionary.
    let service = unsafe {
        let matching = IOServiceMatching(c"AppleSMC".as_ptr())?;
        IOServiceGetMatchingService(kIOMainPortDefault, Some(CFRetained::cast_unchecked(matching)))
    };
    if service == 0 {
        return None;
    }
    let mut connection = 0;
    // SAFETY: `connection` outlives the call.
    let status = unsafe { IOServiceOpen(service, task_self(), 0, &raw mut connection) };
    IOObjectRelease(service);
    (status == KERN_SUCCESS).then_some(connection)
}

fn read(connection: io_connect_t, key: [u8; 4]) -> Option<f64> {
    let key = u32::from_be_bytes(key);
    let info = Message { key, command: READ_KEY_INFO, ..Default::default() }.send(connection)?.key_info;
    let key_info = KeyInfo { data_size: info.data_size, ..Default::default() };
    let [a, b, c, d, ..] = Message { key, key_info, command: READ_BYTES, ..Default::default() }.send(connection)?.bytes;
    match &info.data_type.to_be_bytes() {
        b"flt " => Some(f32::from_le_bytes([a, b, c, d]).into()),
        b"ui8 " => Some(a.into()),
        _ => None,
    }
}

#[unsafe(export_name = "CSensorsSMCOpen")]
extern "C" fn smc_open() -> io_connect_t {
    open().unwrap_or(0)
}

/// # Safety
/// `key` must be a valid C string.
#[unsafe(export_name = "CSensorsSMCRead")]
unsafe extern "C" fn smc_read(connection: io_connect_t, key: *const c_char, value: &mut f64) -> bool {
    // SAFETY: guaranteed by the caller.
    let key = unsafe { CStr::from_ptr(key) };
    let reading = key.to_bytes().try_into().ok().and_then(|key| read(connection, key));
    reading.map(|reading| *value = reading).is_some()
}
