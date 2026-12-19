//! rustc test adapter for the std::os::linux calls used by net.rt on Linux x86-64.
//! Does not participate in the Rattle build.
use std::arch::asm;

unsafe fn syscall(n: isize, a: usize, b: usize, c: usize, d: usize, e: usize) -> isize {
    let result;
    unsafe {
        asm!("syscall", inlateout("rax") n => result, in("rdi") a as usize,
             in("rsi") b, in("rdx") c, in("r10") d, in("r8") e, in("r9") 0usize,
             out("rcx") _, out("r11") _, options(nostack));
    }
    result
}

pub fn socket(f: u32, t: u32, p: u32) -> isize {
    unsafe { syscall(41, f as usize, t as usize, p as usize, 0, 0) }
}

pub fn bind(fd: u32, addr: Option<&[u8]>, len: u32) -> isize {
    let a = addr.unwrap();
    assert_eq!(a.len(), len as usize);
    unsafe { syscall(49, fd as usize, a.as_ptr() as usize, a.len(), 0, 0) }
}

pub fn connect(fd: u32, addr: Option<&[u8]>, len: u32) -> isize {
    let a = addr.unwrap();
    assert_eq!(a.len(), len as usize);
    unsafe { syscall(42, fd as usize, a.as_ptr() as usize, a.len(), 0, 0) }
}

pub fn listen(fd: u32, backlog: u32) -> isize {
    unsafe { syscall(50, fd as usize, backlog as usize, 0, 0, 0) }
}

pub fn setsockopt_reuseaddr(fd: u32, level: u32, opt: u32, value: Option<&[u8]>, len: u32) -> isize {
    let a = value.unwrap();
    assert_eq!(a.len(), len as usize);
    unsafe { syscall(54, fd as usize, level as usize, opt as usize, a.as_ptr() as usize, a.len()) }
}

pub fn accept4_no_address(fd: u32, _: usize, _: usize, flags: u32) -> isize {
    unsafe { syscall(288, fd as usize, 0, 0, flags as usize, 0) }
}

pub fn read(fd: u32, b: &mut [u8]) -> isize {
    unsafe { syscall(0, fd as usize, b.as_mut_ptr() as usize, b.len(), 0, 0) }
}

pub fn sendto(fd: u32, b: &[u8], flags: u32, _: Option<&[u8]>, _: u32) -> isize {
    unsafe { syscall(44, fd as usize, b.as_ptr() as usize, b.len(), flags as usize, 0) }
}

pub fn poll(b: &mut [u8], count: u32, ms: u32) -> isize {
    assert_eq!(b.len(), count as usize * 8);
    unsafe { syscall(7, b.as_mut_ptr() as usize, count as usize, ms as usize, 0, 0) }
}
