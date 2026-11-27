const std = @import("std");
const macros = @import("macros");

const read32 = macros.read32;
const write32 = macros.write32;

fn comptimeStringUsize(comptime number: usize) @TypeOf(std.fmt.comptimePrint("{d}", .{number})) {
    return std.fmt.comptimePrint("{d}", .{number});
}

/// A U2_16 is when 16 u2 are placed consecutively.
/// The u2 have an underlying enum type: <--- T : enum(u2)
/// val0: b0, b1   |  .a = 0b00, .b = 0b01, .c = 0b10, .d= 0b.11
/// val1: b2, b3   !  .a = 0b00, .b = 0b01, .c = 0b10, .d= 0b.11
/// val2: b2, b3   !  .a = 0b00, .b = 0b01, .c = 0b10, .d= 0b.11
/// ...
pub fn U2_16(comptime T: type) type {
    comptime {
        if (@bitSizeOf(T) != 2)
            @compileError("T must be 2 bit wide");
    }

    return packed struct(u32) {
        //
        pin0: T,
        pin1: T,
        pin2: T,
        pin3: T,
        pin4: T,
        pin5: T,
        pin6: T,
        pin7: T,
        pin8: T,
        pin9: T,
        pin10: T,
        pin11: T,
        pin12: T,
        pin13: T,
        pin14: T,
        pin15: T,

        const Self = @This();

        pub fn getPin(self: *const volatile Self, comptime pin: usize) T {
            const fields = @typeInfo(Self).@"struct".fields;

            if (pin >= fields.len) {
                @compileError("Invalid GPIO pin index");
            }

            return @field(self.*, fields[pin].name);
        }

        pub fn getPinRuntime(self: *volatile Self, pin: u4) T {
            const value: u32 = @bitCast(self.*);
            return @fromBackingInt(@intCast((value >> (@as(u5, pin) * 2)) & 0b11));
        }

        pub fn setPin(self: *volatile Self, comptime pin: usize, mode: T) void {
            const fields = @typeInfo(Self).@"struct".field_names;

            if (pin >= fields.len) {
                @compileError("Invalid GPIO pin index");
            }

            @field(self.*, fields[pin]) = mode;
        }

        pub fn setPinRuntime(self: *volatile Self, pin: u4, mode: T) void {
            var value: u32 = @bitCast(self.*);

            const shift: u5 = @as(u5, pin) * 2;
            const mask: u32 = @as(u32, 0b11) << shift;

            value = (value & ~mask) |
                (@as(u32, @backingInt(mode)) << shift);

            self.* = @bitCast(value);
        }
    };
}

/// A U1_16 is when 16 u1 are placed consecutively. Followed by 16 reserved bit that you don't touch
/// The u1 have an underlying enum type:
/// val0: b0   |  .a = 0b0, .b = 0b1  <--- T : enum(u1)
/// val1: b0   |  .a = 0b0, .b = 0b1
/// val2: b0   |  .a = 0b0, .b = 0b1
/// ...
pub fn U1_16(comptime T: type) type {
    comptime {
        if (@bitSizeOf(T) != 1)
            @compileError("T must be 2 bit wide");
    }

    return packed struct(u32) {
        //
        pin0: T,
        pin1: T,
        pin2: T,
        pin3: T,
        pin4: T,
        pin5: T,
        pin6: T,
        pin7: T,
        pin8: T,
        pin9: T,
        pin10: T,
        pin11: T,
        pin12: T,
        pin13: T,
        pin14: T,
        pin15: T,
        reserved: u16 = 0,

        const Self = @This();

        pub fn getPin(self: *const volatile Self, comptime pinNumber: usize) T {
            if (pinNumber > 15) {
                @compileError("Invalid GPIO pin index");
            }

            // This is my most readable version.
            // Leaving multiple version for pedagogic. To look at later
            const pin_i_field_name = comptime "pin" ++ comptimeStringUsize(pinNumber);
            return @field(self.*, pin_i_field_name);
        }

        pub fn setPin(self: *volatile Self, comptime pin: usize, mode: T) void {
            const fields = @typeInfo(Self).@"struct".field_names;

            if (pin > 15) {
                @compileError("Invalid GPIO pin index");
            }

            @field(self.*, fields[pin]) = mode;
        }

        pub fn getPinRuntime(self: *volatile Self, pin: u4) T {
            const value: u32 = @bitCast(self.*);
            return @fromBackingInt(@intCast((value >> (@as(u5, pin) * 2)) & 0b11));
        }

        pub fn setPinRuntime(self: *volatile Self, pin: u4, mode: T) void {
            var value: u32 = @bitCast(self.*);

            const shift: u5 = @as(u5, pin) * 2;
            const mask: u32 = @as(u32, 0b11) << shift;

            value = (value & ~mask) |
                (@as(u32, @backingInt(mode)) << shift);

            self.* = @bitCast(value);
        }
    };
}

/// A U1_16_SetReset is when 16 u1 are placed consecutively for the set operation (=1), followed by 16 u1 placed consecutively for the reset operation (=0)
/// Generally, writting 0 is a noop. To do the operation, write a 1
/// However, this implementation does not care or know. set could physically reset when you write a 0.
/// In that case, there will be inversions in the higher level implementation that utilise this
/// The u1 have an underlying enum type:
/// set0: b0   |  .noop = 0b0, .set = 0b1  <--- T : enum(u1).
/// set1: b0   |  .noop = 0b0, .set = 0b1
/// ...
/// reset2: b0   |  .noop = 0b0, .reset = 0b1
/// ...
pub fn U1_16_SetReset(comptime setType: type, comptime resetType: type) type {
    comptime {
        if (@bitSizeOf(setType) != 1)
            @compileError("setType must be 1 bit wide");
        if (@bitSizeOf(resetType) != 1)
            @compileError("resetType must be 1 bit wide");
    }

    return packed struct(u32) {
        //
        set0: setType,
        set1: setType,
        set2: setType,
        set3: setType,
        set4: setType,
        set5: setType,
        set6: setType,
        set7: setType,
        set8: setType,
        set9: setType,
        set10: setType,
        set11: setType,
        set12: setType,
        set13: setType,
        set14: setType,
        set15: setType,

        reset0: resetType,
        reset1: resetType,
        reset2: resetType,
        reset3: resetType,
        reset4: resetType,
        reset5: resetType,
        reset6: resetType,
        reset7: resetType,
        reset8: resetType,
        reset9: resetType,
        reset10: resetType,
        reset11: resetType,
        reset12: resetType,
        reset13: resetType,
        reset14: resetType,
        reset15: resetType,

        const Self = @This();

        pub fn setPin(self: *volatile Self, comptime pin: usize, mode: setType) void {
            if (pin > 15) {
                @compileError("Invalid GPIO pin index");
            }

            // if mode = 0, that's a no op

            const set_i_field_name = std.fmt.comptimePrint("set{d}", .{pin});

            @field(self.*, set_i_field_name) = mode;
        }

        pub fn resetPin(self: *volatile Self, comptime pin: usize, mode: resetType) void {
            if (pin > 15) {
                @compileError("Invalid GPIO pin index");
            }
            // if mode = 0, that's a no op

            const reset_i_field_name = std.fmt.comptimePrint("reset{d}", .{pin});

            @field(self.*, reset_i_field_name) = mode;
        }

        pub fn setPinRuntime(self: *volatile Self, pin: u4, mode: setType) void {
            // if mode = 0, that's a no op
            var value: u32 = @bitCast(self.*);

            const shift: u5 = @as(u5, pin); // u4 could do it. But, reset needs u5
            const mask: u32 = @as(u32, @backingInt(mode)) << shift;

            value = (value & ~mask) |
                (@as(u32, @backingInt(mode)) << shift);

            self.* = @bitCast(value);
        }

        pub fn resetPinRuntime(self: *volatile Self, pin: u4, mode: resetType) void {
            // if mode = 0, that's a no op
            var value: u32 = @bitCast(self.*);

            const shift: u5 = @as(u5, pin + 16); // u4 could do it. But, reset needs u5
            const mask: u32 = @as(u32, @backingInt(mode)) << shift;

            value = (value & ~mask) |
                (@as(u32, @backingInt(mode)) << shift);

            self.* = @bitCast(value);
        }
    };
}

//

pub fn U4_8(comptime T: type) type {
    comptime {
        if (@bitSizeOf(T) != 4)
            @compileError("T must be 4 bit wide");
    }

    return packed struct(u32) {
        //
        pin0: T,
        pin1: T,
        pin2: T,
        pin3: T,
        pin4: T,
        pin5: T,
        pin6: T,
        pin7: T,

        const Self = @This();

        pub fn getPin(self: *const volatile Self, comptime pin: usize) T {
            const fields = @typeInfo(Self).@"struct".field_names;

            if (pin >= fields.len) {
                @compileError("Invalid GPIO pin index");
            }

            return @field(self.*, fields[pin]);
        }

        pub fn getPinRuntime(self: *volatile Self, pin: u3) T {
            const value: u32 = @bitCast(self.*);
            return @fromBackingInt(@intCast((value >> (@as(u5, pin) * 4)) & 0b1111));
        }

        pub fn setPin(self: *volatile Self, comptime pin: usize, mode: T) void {
            const fields = @typeInfo(Self).@"struct".field_names;

            if (pin >= fields.len) {
                @compileError("Invalid GPIO pin index");
            }

            @field(self.*, fields[pin]) = mode;
        }

        pub fn setPinRuntime(self: *volatile Self, pin: u3, mode: T) void {
            var value: u32 = @bitCast(self.*);

            const shift: u5 = @as(u5, pin) * 4;
            const mask: u32 = @as(u32, 0b1111) << shift;

            value = (value & ~mask) |
                (@as(u32, @backingInt(mode)) << shift);

            self.* = @bitCast(value);
        }
    };
}

// ============================================================================
// GPIO MMIO
// ============================================================================

const GPIO_MMIO_ADDRESS_BASE: u32 = 0x4002_0000;
const GPIO_MMIO_LETTER_DIFF: u32 = 0x400;

const GPIO_MMIO_A_BASE: u32 = GPIO_MMIO_ADDRESS_BASE;
const GPIO_MMIO_B_BASE: u32 = GPIO_MMIO_A_BASE + 1 * GPIO_MMIO_LETTER_DIFF;
const GPIO_MMIO_C_BASE: u32 = GPIO_MMIO_A_BASE + 2 * GPIO_MMIO_LETTER_DIFF;
const GPIO_MMIO_D_BASE: u32 = GPIO_MMIO_A_BASE + 3 * GPIO_MMIO_LETTER_DIFF;
const GPIO_MMIO_E_BASE: u32 = GPIO_MMIO_A_BASE + 4 * GPIO_MMIO_LETTER_DIFF;
const GPIO_MMIO_F_BASE: u32 = GPIO_MMIO_A_BASE + 5 * GPIO_MMIO_LETTER_DIFF;
const GPIO_MMIO_G_BASE: u32 = GPIO_MMIO_A_BASE + 6 * GPIO_MMIO_LETTER_DIFF;

// ============================================================================
// GPIO PORT MODE
// ============================================================================

pub const GpioPortMode = enum(u2) {
    input = 0b00,
    output = 0b01,
    alternate_function = 0b10,
    analog = 0b11,
};

const GpioPortModeRegister = U2_16(GpioPortMode);

comptime {
    if (@sizeOf(GpioPortModeRegister) != 4)
        @compileError("GpioPortModeRegister must be 4 bytes");
}

// ============================================================================
// GPIO PORT OUTPUT TYPE
// ============================================================================

const GpioPortOutputType = enum(u1) {
    push_pull = 0b0,
    open_drain = 0b1,
};

const GpioPortOutputTypeRegister = U1_16(GpioPortOutputType);
comptime {
    if (@sizeOf(GpioPortOutputTypeRegister) != 4)
        @compileError("GpioPortOutputTypeRegister must be 4 bytes");
}

// ============================================================================
// GPIO PORT OUTPUT SPEED
// ============================================================================

pub const GpioPortOutputSpeed = enum(u2) {
    low = 0b00,
    medium = 0b01,
    fast = 0b10,
    high = 0b11,
};

const GpioPortOutputSpeedRegister = U2_16(GpioPortOutputSpeed);
comptime {
    if (@sizeOf(GpioPortOutputSpeedRegister) != 4)
        @compileError("GpioPortOutputSpeedRegister must be 4 bytes");
}

// ============================================================================
// GPIO PORT PULL MODE
// ============================================================================

pub const GpioPortPullMode = enum(u2) {
    none = 0b00,
    up = 0b01,
    down = 0b10,
};

const GpioPortPullModeRegister = U2_16(GpioPortPullMode);
comptime {
    if (@sizeOf(GpioPortPullModeRegister) != 4)
        @compileError("GpioPortPullModeRegister must be 4 bytes");
}

// ============================================================================
// GPIO PORT INPUT DATA
// ============================================================================

pub const GpioValue = enum(u1) {
    low = 0b0,
    high = 0b1,

    pub fn opposite(self: @This()) @This() {
        return if (self == .low) .high else .low;
    }
};

const GpioPortInputDataRegister = U1_16(GpioValue);
comptime {
    if (@sizeOf(GpioPortInputDataRegister) != 4)
        @compileError("GpioPortInputDataRegister must be 4 bytes");
}

// ============================================================================
// GPIO PORT OUTPUT DATA
// ============================================================================

const GpioPortOutputDataRegister = U1_16(GpioValue);
comptime {
    if (@sizeOf(GpioPortOutputDataRegister) != 4)
        @compileError("GpioPortOutputDataRegister must be 4 bytes");
}

// ============================================================================
// GPIO PORT BIT SET / RESET
// ============================================================================

const GpioPortBitSet = enum(u1) {
    no_action = 0b0,
    set = 0b1,
};

const GpioPortBitReset = enum(u1) {
    no_action = 0b0,
    reset = 0b1,
};

const GpioPortBitSetResetRegister = U1_16_SetReset(GpioPortBitSet, GpioPortBitReset);
comptime {
    if (@sizeOf(GpioPortBitSetResetRegister) != 4)
        @compileError("GpioPortBitSetResetRegister must be 4 bytes");
}

// ============================================================================
// GPIO Alternate Function
// ============================================================================

const GpioAlternateFunction = enum(u4) {
    AF0 = 0b0000,
    AF1 = 0b0001,
    AF2 = 0b0010,
    AF3 = 0b0011,
    AF4 = 0b0100,
    AF5 = 0b0101,
    AF6 = 0b0110,
    AF7 = 0b0111,
    AF8 = 0b1000,
    AF9 = 0b1001,
    AF10 = 0b1010,
    AF11 = 0b1011,
    AF12 = 0b1100,
    AF13 = 0b1101,
    AF14 = 0b1110,
    AF15 = 0b1111,
};

const GpioAlternateFunctionLow = packed struct(u32) {
    l0: GpioAlternateFunction,
    l1: GpioAlternateFunction,
    l2: GpioAlternateFunction,
    l3: GpioAlternateFunction,
    l4: GpioAlternateFunction,
    l5: GpioAlternateFunction,
    l6: GpioAlternateFunction,
    l7: GpioAlternateFunction,

    const Self = @This();
    pub fn getPinRuntime(self: *const volatile Self, pin: usize) GpioAlternateFunction {
        return macros.readField(self, @intCast(pin));
    }

    pub fn setPinRuntime(self: *volatile Self, pin: usize, alternate_function: GpioAlternateFunction) void {
        macros.writeField(self, @intCast(pin), alternate_function);
    }
};

const GpioAlternateFunctionHigh = packed struct(u32) {
    h8: GpioAlternateFunction,
    h9: GpioAlternateFunction,
    h10: GpioAlternateFunction,
    h11: GpioAlternateFunction,
    h12: GpioAlternateFunction,
    h13: GpioAlternateFunction,
    h14: GpioAlternateFunction,
    h15: GpioAlternateFunction,
};

test "GpioAlternateFunctionLow - write individual pins" {
    var register: GpioAlternateFunctionLow = @bitCast(@as(u32, 0x00000000));
    const ptr: *volatile GpioAlternateFunctionLow = &register;

    ptr.setPinRuntime(0, .AF1); // 1, 0x1
    ptr.setPinRuntime(3, .AF5); // 0x5
    ptr.setPinRuntime(7, .AF15); // 0xf

    try std.testing.expectEqual(@as(u32, 0xF000_5001), @as(u32, @bitCast(register)));
}

test "GpioAlternateFunctionLow - writing a pin preserves neighbours" {
    var register: GpioAlternateFunctionLow = @bitCast(@as(u32, 0x12345678));
    const ptr: *volatile GpioAlternateFunctionLow = &register;

    ptr.setPinRuntime(2, .AF0);

    try std.testing.expectEqual(@as(u32, 0x12345078), @as(u32, @bitCast(register)));
}

test "GpioAlternateFunctionLow - overwrite existing values" {
    var register: GpioAlternateFunctionLow = @bitCast(@as(u32, 0xFFFFFFFF));
    const ptr: *volatile GpioAlternateFunctionLow = &register;

    ptr.setPinRuntime(4, .AF3);

    try std.testing.expectEqual(@as(u32, 0xFFF3FFFF), @as(u32, @bitCast(register)));
    try std.testing.expectEqual(GpioAlternateFunction.AF3, ptr.getPinRuntime(4));
}

test "GpioAlternateFunctionLow - read individual pins" {
    var register: GpioAlternateFunctionLow = @bitCast(@as(u32, 0xF0005001));
    const ptr: *const volatile GpioAlternateFunctionLow = &register;

    try std.testing.expectEqual(GpioAlternateFunction.AF1, ptr.getPinRuntime(0));
    try std.testing.expectEqual(GpioAlternateFunction.AF5, ptr.getPinRuntime(3));
    try std.testing.expectEqual(GpioAlternateFunction.AF15, ptr.getPinRuntime(7));
}

test "GpioAlternateFunctionLow - read all pins" {
    var register: GpioAlternateFunctionLow = @bitCast(@as(u32, 0x76543210));
    const ptr: *const volatile GpioAlternateFunctionLow = &register;

    const expected = [_]GpioAlternateFunction{
        .AF0, .AF1, .AF2, .AF3,
        .AF4, .AF5, .AF6, .AF7,
    };

    for (expected, 0..) |value, pin| {
        try std.testing.expectEqual(value, ptr.getPinRuntime(pin));
    }
}

test "GpioAlternateFunctionLow - read after write" {
    var register: GpioAlternateFunctionLow = @bitCast(@as(u32, 0x12345678));
    const ptr: *volatile GpioAlternateFunctionLow = &register;

    ptr.setPinRuntime(2, .AF15);
    ptr.setPinRuntime(5, .AF0);

    try std.testing.expectEqual(GpioAlternateFunction.AF15, ptr.getPinRuntime(2));
    try std.testing.expectEqual(GpioAlternateFunction.AF0, ptr.getPinRuntime(5));
}

const GpioAlternateFunctionRegister = U4_8(GpioAlternateFunction);

// ============================================================================
// GPIO REGISTER BLOCK
// ============================================================================

const GpioXRegister = extern struct {
    mode: GpioPortModeRegister, // 0x00
    output_type: GpioPortOutputTypeRegister, // 0x04
    output_speed: GpioPortOutputSpeedRegister, // 0x08
    pull_mode: GpioPortPullModeRegister, // 0x0C
    input_data: GpioPortInputDataRegister, // 0x10
    output_data: GpioPortOutputDataRegister, // 0x14
    bit_set_reset: GpioPortBitSetResetRegister, // 0x18

    lckr: u32, // 0x1C
    alternate_functions: [2]GpioAlternateFunctionRegister, // 0x20, 0x24
};

comptime {
    if (@sizeOf(GpioXRegister) != 0x28)
        @compileError("GpioXRegister must be 0x28 bytes");
}

// ============================================================================
// GPIO PORT LETTER
// ============================================================================

pub const GpioPortLetter = enum(u8) {
    a = 0,
    b = 1,
    c = 2,
    d = 3,
    e = 4,
    f = 5,
    g = 6,
    h = 7,
};

// ============================================================================
// PRIVATE GPIO PORT POINTERS
// ============================================================================

const gpio_c = struct {
    const a: *volatile GpioXRegister =
        @ptrFromInt(GPIO_MMIO_A_BASE);

    const b: *volatile GpioXRegister =
        @ptrFromInt(GPIO_MMIO_B_BASE);

    const c: *volatile GpioXRegister =
        @ptrFromInt(GPIO_MMIO_C_BASE);

    const d: *volatile GpioXRegister =
        @ptrFromInt(GPIO_MMIO_D_BASE);

    const e: *volatile GpioXRegister =
        @ptrFromInt(GPIO_MMIO_E_BASE);

    const f: *volatile GpioXRegister =
        @ptrFromInt(GPIO_MMIO_F_BASE);

    const g: *volatile GpioXRegister =
        @ptrFromInt(GPIO_MMIO_G_BASE);
};

// ============================================================================
// PRIVATE GPIO PORT ARRAY
// ============================================================================
const gpio_struct = struct {
    pub const a: *volatile GpioXRegister = @ptrFromInt(GPIO_MMIO_A_BASE);
    pub const b: *volatile GpioXRegister = @ptrFromInt(GPIO_MMIO_B_BASE);
    pub const c: *volatile GpioXRegister = @ptrFromInt(GPIO_MMIO_C_BASE);
    pub const d: *volatile GpioXRegister = @ptrFromInt(GPIO_MMIO_D_BASE);
    pub const e: *volatile GpioXRegister = @ptrFromInt(GPIO_MMIO_E_BASE);
    pub const f: *volatile GpioXRegister = @ptrFromInt(GPIO_MMIO_F_BASE);
    pub const g: *volatile GpioXRegister = @ptrFromInt(GPIO_MMIO_G_BASE);
};

const gpio: [7]*volatile GpioXRegister = .{
    @ptrFromInt(GPIO_MMIO_A_BASE),
    @ptrFromInt(GPIO_MMIO_B_BASE),
    @ptrFromInt(GPIO_MMIO_C_BASE),
    @ptrFromInt(GPIO_MMIO_D_BASE),
    @ptrFromInt(GPIO_MMIO_E_BASE),
    @ptrFromInt(GPIO_MMIO_F_BASE),
    @ptrFromInt(GPIO_MMIO_G_BASE),
};

// The gpio registers can be accessed be 8 bits, 16 bits or 32 bits RW!

// ============================================================================
// PUBLIC GPIO API
// ============================================================================
pub fn gpioPortModeSetup(port: GpioPortLetter, comptime pin: u8, mode: GpioPortMode) void {
    gpio[@backingInt(port)].mode.setPin(pin, mode);
}

pub fn gpioOutputTypeSetup(port: GpioPortLetter, comptime pin: u8, output_type: GpioPortOutputType) void {
    gpio[@backingInt(port)].output_type.setPin(pin, output_type);
}

pub fn gpioPullModeSetup(port: GpioPortLetter, comptime pin: u8, pull_mode: GpioPortPullMode) void {
    gpio[@backingInt(port)].pull_mode.setPin(pin, pull_mode);
}

pub fn gpioOutputSpeedSetup(port: GpioPortLetter, comptime pin: u8, output_speed: GpioPortOutputSpeed) void {
    gpio[@backingInt(port)].output_speed.setPin(pin, output_speed);
}

pub fn gpioWrite(port: GpioPortLetter, comptime pin: u8, level: GpioValue) void {
    switch (level) {
        .high => gpio[@backingInt(port)].bit_set_reset.setPin(pin, .set),
        .low => gpio[@backingInt(port)].bit_set_reset.resetPin(pin, .reset),
    }
}

pub fn gpioWriteRuntime(port: GpioPortLetter, pin: u8, level: GpioValue) void {
    switch (level) {
        .high => gpio[@backingInt(port)].bit_set_reset.setPinRuntime(pin, .set),
        .low => gpio[@backingInt(port)].bit_set_reset.resetPinRuntime(pin, .reset),
    }
}

pub fn gpioRead(port: GpioPortLetter, comptime pin: u8) GpioValue {
    return gpio[@backingInt(port)].input_data.getPin(pin);
}

pub fn gpioAlternateFunctionSetup(port: GpioPortLetter, comptime pin: u8, alternate_function: GpioAlternateFunction) void {
    //
    comptime if (pin > 16) {
        @compileError("Pin must not be > 16!\n");
    };

    if (port == .f or port == .g) {
        // Error. These don't exist on my machine
        return;
    }

    const high_not_low: u1 = @intFromBool(pin >= 8);
    const pinIdx = pin % 8;

    gpio[@backingInt(port)].alternate_functions[high_not_low].setPin(pinIdx, alternate_function);
}

// ============================================================================
// LD2
// ============================================================================

pub fn setLD2(level: GpioValue) void {
    // change the state of the second LED
    gpioWrite(.a, 5, level);
}

pub const GpioLetter = enum(u8) {
    GPIOA = 0,
    GPIOB, // 1
    GPIOC, // 2
    GPIOD, // 3
    GPIOE, // 4

    GPIOF, // 5 they are reserved
    GPIOG, // 6

    GPIOH, // 7
};
