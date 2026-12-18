const GPIO_MMIO_A_BASE: u32 = 0x4002_0000;
const std = @import("std");

pub const GpioPortMode = enum(u2) {
    input = 0b00,
    output = 0b01,
    alternate_function = 0b10,
    analog = 0b11,
};

const GpioPortModeRegister = packed struct(u32) {
    pin: [16]GpioPortMode,
    // pin: [2]u16,
    // pin: [16]u2,
    // pin: u32,

    // All give the same error message
};

const S = packed struct(u64) {
    a: @Vector(20, u3),
    q: u4,
};

// const GpioPortModeRegister = struct {
//     pin: [16]GpioPortMode,
// };

const gpioAMode: *volatile GpioPortModeRegister = @ptrFromInt(GPIO_MMIO_A_BASE);

pub fn gpioPortAModeSetup(pin: u8, mode: GpioPortMode) void {
    // gpioAMode.pin[pin] = mode;
    _ = pin;
    _ = mode;
}

pub fn main() noreturn {
    std.debug.print("Size:      {}\n", .{@sizeOf(GpioPortModeRegister)});
    std.debug.print("Alignment: {}\n", .{@alignOf(GpioPortModeRegister)});
    std.debug.print(
        "pin offset: {}\n",
        .{@offsetOf(GpioPortModeRegister, "pin")},
    );

    const x: S = {};
    _ = x;

    gpioPortAModeSetup(5, .output);

    while (true) {}
}
