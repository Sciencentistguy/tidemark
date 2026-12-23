//! The functions declared in `CSensors.h`.

mod smc;
mod thermal;

use libc::mach_port_t;

unsafe extern "C" {
    static mach_task_self_: mach_port_t;
}

#[unsafe(export_name = "CSensorsTaskSelf")]
extern "C" fn task_self() -> mach_port_t {
    // SAFETY: the system sets this before `main`, and nothing changes it afterwards.
    unsafe { mach_task_self_ }
}
