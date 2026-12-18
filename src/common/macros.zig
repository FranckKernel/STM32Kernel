const std = @import("std");
const builtin = @import("builtin");

const std_options = @import("std_options");

var activation_flag: u32 = 0;
pub inline fn activateModuleMacros() void {
    const ptr: *volatile u32 = &activation_flag;
    ptr.* = 1;
}
// Readme:
// In zig, the read and write macros are kinda useless
//

// =========================== Bitfields array macros

const build_options = @import("build_options");
const checkVolatility: bool = build_options.checkVolatility;

fn MMIOFieldType(comptime Pointer: type) type {
    const pointer_info = @typeInfo(Pointer);

    if (pointer_info != .pointer) {
        @compileError(std.fmt.comptimePrint(
            "Expected a pointer to a packed register, got '{s}'",
            .{@typeName(Pointer)},
        ));
    }

    if (checkVolatility and !pointer_info.pointer.attrs.@"volatile") {
        @compileLog(std.fmt.comptimePrint(
            "WARNING: Expected a volatile pointer, got '{s}'",
            .{@typeName(Pointer)},
        ));
    }

    const Register = pointer_info.pointer.child;
    const struct_info = @typeInfo(Register).@"struct";

    const fields = struct_info.field_types;
    const FieldsType = fields[0];

    inline for (fields[1..], 1..) |field_type, i| {
        if (field_type != FieldsType) {
            @compileError(std.fmt.comptimePrint(
                "Register field {d} has type '{s}', expected '{s}' (matching the first field)",
                .{
                    i,
                    @typeName(field_type),
                    @typeName(FieldsType),
                },
            ));
        }
    }

    return FieldsType;
}

/// We have a packed struct(u32) of enum(uN)
/// We want to access the i^th field. Read and write to it.
/// So we have an array of enum inside a packed struct
/// const E = enum(uN) {
///     a = 0b00...00
///     b = 0b00...01
///     c = 0b00...10
/// };
/// const X = packed struct(u32) {
///     f0 : E,
///     f1 : E,
///     ...
/// }
///
/// readField(address: *const volatile X, idx: u5) E;
///
/// Example:
///
/// var register: X = @bitCast(@as(u32, 0x00002000));
/// const address: *const volatile X = &register;
///
/// const value = readField(address, 3);
///
/// // value == E.C
/// // Field f3 occupies bits 12–15, containing 0b0010.
pub fn readField(address: anytype, idx: u5) MMIOFieldType(@TypeOf(address)) {
    const T = MMIOFieldType(@TypeOf(address));

    const Register = @typeInfo(@TypeOf(address)).pointer.child;
    const Backing = @typeInfo(Register).@"struct".backing_integer.?;

    const width: u5 = @bitSizeOf(T);
    const shift: u5 = idx * width;
    const mask: Backing = (@as(Backing, 1) << width) - 1;

    const current: Backing = @bitCast(address.*);
    const raw = (current >> shift) & mask;

    return @fromBackingInt(@intCast(raw));
}

/// We have a packed struct(u32) of enum(uN)
/// We want to access the i^th field. Read and write to it.
/// So we have an array of enum inside a packed struct
/// const E = enum(uN) {
///     a = 0b00...
/// };
/// const X = packed struct(u32) {
///     f0 : E,
///     f1 : E,
///     ...
/// }
/// writeField(address : *volatile X, idx: u5, value: E) void;
/// Example:
///
/// var register: X = @bitCast(@as(u32, 0x00000000));
/// const address: *volatile X = &register;
///
/// writeField(address, 3, .C);
///
/// // Result: register now contains 0x00002000
/// // Field f3 occupies bits 12–15, so its value is 0b0010.
pub fn writeField(address: anytype, idx: u5, value: MMIOFieldType(@TypeOf(address))) void {
    const T = MMIOFieldType(@TypeOf(address));

    const Register = @typeInfo(@TypeOf(address)).pointer.child;
    const Backing = @typeInfo(Register).@"struct".backing_integer.?;

    const width: u5 = @bitSizeOf(T);
    const shift: u5 = idx * width;

    const mask: Backing = ((@as(Backing, 1) << width) - 1) << shift;
    const raw: Backing = @backingInt(value);

    const current: Backing = @bitCast(address.*);
    const updated = (current & ~mask) | ((raw << shift) & mask);

    address.* = @bitCast(updated);
}

// ======================================= Adding fake arrays to zig ==============
pub fn fakeArray(comptime T: type, comptime count: usize) type {
    if (count == 0) {
        @compileError("fakeArray requires at least one element");
    }

    var field_names: [count][]const u8 = undefined;

    inline for (0..count) |i| {
        field_names[i] = std.fmt.comptimePrint("a{d}", .{i});
    }

    const field_types: [count]type = @splat(T);

    const field_attrs: [count]std.lang.Type.Struct.FieldAttributes =
        @splat(.{});

    return @Struct(
        .@"packed",
        null,
        &field_names,
        &field_types,
        &field_attrs,
    );
}

const FakeArrayInfo = struct {
    len: usize,
    element_type: type,
};

fn fakeArrayInfo(comptime T: type) ?FakeArrayInfo {
    const info = @typeInfo(T);

    if (info != .@"struct") return null;

    const s = info.@"struct";

    if (s.layout != .@"packed") return null;
    if (s.field_types.len == 0) return null;

    const ElementType = s.field_types[0];

    inline for (s.field_types, 0..) |FieldType, i| {
        if (FieldType != ElementType) return null;

        const expected_name = std.fmt.comptimePrint("a{d}", .{i});

        if (!std.mem.eql(u8, s.field_names[i], expected_name)) {
            return null;
        }
    }

    return .{
        .len = s.field_types.len,
        .element_type = ElementType,
    };
}

const Fake = fakeArray(u2, 8);

test "fakeArray" {
    var value: Fake = @bitCast(@as(u16, 0x1234));

    value.a0 = 0b01;
    value.a1 = 0b10;
    value.a2 = 0b11;

    try std.testing.expectEqual(@as(u2, 0b01), value.a0);
    try std.testing.expectEqual(@as(u2, 0b10), value.a1);
}

// ==============================

fn MMIOFieldTypeBetter(comptime Pointer: type, comptime field_name: []const u8) type {
    return getFakeArrayInfo(Pointer, field_name).element_type;
}

fn getFakeArrayInfo(comptime Pointer: type, comptime field_name: []const u8) FakeArrayInfo {
    const pointer_info = @typeInfo(Pointer);

    // Validate pointer
    if (pointer_info != .pointer) {
        @compileError(std.fmt.comptimePrint(
            "Expected a pointer to a packed register, got '{s}'",
            .{@typeName(Pointer)},
        ));
    }

    const ptr = pointer_info.pointer;

    if (ptr.size != .one) {
        @compileError(std.fmt.comptimePrint(
            "Expected a single-item pointer to a packed register, got '{s}'",
            .{@typeName(Pointer)},
        ));
    }

    if (checkVolatility and !ptr.attrs.@"volatile") {
        @compileLog(std.fmt.comptimePrint(
            "WARNING: Expected a volatile pointer, got '{s}'",
            .{@typeName(Pointer)},
        ));
    }

    // Validate register type
    const Register = ptr.child;
    const register_info = @typeInfo(Register);

    if (register_info != .@"struct") {
        @compileError(std.fmt.comptimePrint(
            "Expected pointer to a packed struct, got pointer to '{s}'",
            .{@typeName(Register)},
        ));
    }

    if (register_info.@"struct".layout != .@"packed") {
        @compileError(std.fmt.comptimePrint(
            "Expected pointer to a packed struct, got pointer to non-packed struct '{s}'",
            .{@typeName(Register)},
        ));
    }

    // Validate field existence
    if (!@hasField(Register, field_name)) {
        @compileError(std.fmt.comptimePrint(
            "Register '{s}' has no field named '{s}'",
            .{ @typeName(Register), field_name },
        ));
    }

    // Validate fake array
    const FieldType = @FieldType(Register, field_name);

    return fakeArrayInfo(FieldType) orelse {
        @compileError(std.fmt.comptimePrint(
            "Field '{s}' in register '{s}' is not a fake array (field type: '{s}')",
            .{ field_name, @typeName(Register), @typeName(FieldType) },
        ));
    };
}

//

pub fn writeFieldBetter(address: anytype, comptime field_name: []const u8, idx: u8, value: MMIOFieldTypeBetter(@TypeOf(address), field_name)) void {
    const fai = getFakeArrayInfo(@TypeOf(address), field_name);
    const T = fai.element_type;
    const len = fai.len;

    // const safety: bool = comptime builtin.mode != .fast;
    const safety: bool = comptime builtin.mode == .debug;

    if (safety) {
        if (idx >= len) {
            @panic("Trying to access a value outside the array");
        }
    }

    const Register = @typeInfo(@TypeOf(address)).pointer.child;
    const register_info = @typeInfo(Register);

    if (register_info != .@"struct") {
        @compileError(std.fmt.comptimePrint(
            "Expected pointer to a packed struct register, got '{s}'",
            .{@typeName(Register)},
        ));
    }

    if (register_info.@"struct".layout != .@"packed") {
        @compileError(std.fmt.comptimePrint(
            "Expected a packed struct register, got '{s}'",
            .{@typeName(Register)},
        ));
    }

    // It is a packed struct with a backing integer. const x = packed struct(u32)
    const Backing = register_info.@"struct".backing_integer orelse
        @compileError(std.fmt.comptimePrint(
            "Packed register '{s}' has no backing integer",
            .{@typeName(Register)},
        ));

    const startBitOffset: usize = @bitOffsetOf(Register, field_name);
    const width: usize = @bitSizeOf(T);
    const shift: usize = @as(usize, idx) * width + startBitOffset;

    // 32 in packed struct(u32)
    const backing_width = @bitSizeOf(Backing);
    if (startBitOffset + len * width > backing_width) {
        @compileError("Fake array exceeds the register's backing integer");
    }

    // u5 in packed struct(u32)
    const ShiftType = std.math.Log2Int(Backing);
    const shift_amount: ShiftType = @intCast(shift);
    const width_amount: ShiftType = @intCast(width);

    // in this case, if width = 4 (array of u4): 0b1111 << shift_amount
    const mask: Backing = ((@as(Backing, 1) << width_amount) - 1) << shift_amount;

    const raw: Backing = @backingInt(value);

    const current: Backing = @bitCast(address.*);
    const updated = (current & ~mask) | ((raw << shift_amount) & mask);

    address.* = @bitCast(updated);
}

// =========================== The test for this:

const PinState = enum(u2) {
    low = 0b00,
    high = 0b01,
    alternate = 0b10,
    analog = 0b11,
};

const TestRegister = packed struct(u16) {
    control: u8,
    states: fakeArray(PinState, 4),
};

var test_register: TestRegister = @bitCast(@as(u16, 0x0000));

test "writeFieldBetter - write enum fake array elements" {
    test_register = @bitCast(@as(u16, 0x0000));

    const ptr: *volatile TestRegister = &test_register;

    writeFieldBetter(ptr, "states", 0, .high);

    writeFieldBetter(ptr, "states", 1, .alternate);

    writeFieldBetter(ptr, "states", 2, .analog);
    writeFieldBetter(ptr, "states", 3, .low);

    const result: u16 = @bitCast(test_register);

    try std.testing.expectEqual(
        @as(u16, 0b00_11_10_01_00000000),
        result,
    );
}

// =========================== The actual macros

fn Pointee(comptime P: type) type {
    return @typeInfo(P).pointer.child;
}

inline fn checkAlignedRuntime(addr: anytype, comptime bytes: usize) void {
    // Only Debug (swap the condition to include ReleaseSafe if you want it there)
    if (comptime builtin.mode == .Debug) {
        if (@intFromPtr(addr) % bytes != 0) {
            @panic("misaligned peripheral access");
        }
    }
}

const runtimeAlignementCheckDuringDebug: bool = false;

pub inline fn checkRegComptime(comptime addr: anytype, comptime bytes: usize) void {
    const T = Pointee(@TypeOf(addr));
    comptime std.debug.assert(@sizeOf(T) == bytes);

    comptime std.debug.assert(@alignOf(T) == bytes);
    comptime std.debug.assert(std.mem.isAligned(@intFromPtr(addr), bytes)); // same as addr % bytes == 0
}

inline fn checkRegPartial(addr: anytype, comptime bytes: usize) void {
    const T = Pointee(@TypeOf(addr));
    comptime std.debug.assert(@sizeOf(T) == bytes);

    comptime std.debug.assert(@alignOf(T) == bytes);
}

inline fn checkReg(addr: anytype, comptime bytes: usize) void {
    checkRegPartial(addr, bytes);

    if (comptime runtimeAlignementCheckDuringDebug) {
        checkAlignedRuntime(addr, bytes);
    }
}

// ================================================== Read and Write macros, they are kinda useless;

/// READ32: one 32-bit volatile load, reinterpreted as the register's type.
pub inline fn read32(addr: anytype) Pointee(@TypeOf(addr)) {
    checkReg(addr, @sizeOf(u32));

    const raw: u32 = @as(*const volatile u32, @ptrCast(addr)).*;
    return @bitCast(raw);
}

pub inline fn read16(addr: anytype) Pointee(@TypeOf(addr)) {
    checkReg(addr, @sizeOf(u16));

    const raw: u16 = @as(*const volatile u16, @ptrCast(addr)).*;
    return @bitCast(raw);
}

pub inline fn read8(addr: anytype) Pointee(@TypeOf(addr)) {
    checkReg(addr, @sizeOf(u8));

    const raw: u8 = @as(*const volatile u8, @ptrCast(addr)).*;
    return @bitCast(raw);
}

/// WRITE32: the value's type must match the register's type (enforced by the signature).
pub inline fn write32(addr: anytype, value: Pointee(@TypeOf(addr))) void {
    checkReg(addr, @sizeOf(u32));
    comptime std.debug.assert(@sizeOf(@TypeOf(value)) == 4);

    @as(*volatile u32, @ptrCast(addr)).* = @bitCast(value);
}

pub inline fn write16(addr: anytype, value: Pointee(@TypeOf(addr))) void {
    checkReg(addr, @sizeOf(u16));
    comptime std.debug.assert(@sizeOf(@TypeOf(value)) == 2);

    @as(*volatile u16, @ptrCast(addr)).* = @bitCast(value);
}

pub inline fn write8(addr: anytype, value: Pointee(@TypeOf(addr))) void {
    checkReg(addr, @sizeOf(u8));
    comptime std.debug.assert(@sizeOf(@TypeOf(value)) == 1);

    @as(*volatile u8, @ptrCast(addr)).* = @bitCast(value);
}

/// FORCE_WRITE32: no type matching, any 32-bit value.
pub inline fn forceWrite32(addr: anytype, value: u32) void {
    checkReg(addr, @sizeOf(u32));
    comptime std.debug.assert(@sizeOf(@TypeOf(value)) == 4);

    @as(*volatile u32, @ptrCast(addr)).* = @bitCast(value);
}

pub inline fn forceWrite16(addr: anytype, value: u16) void {
    checkReg(addr, @sizeOf(u16));
    comptime std.debug.assert(@sizeOf(@TypeOf(value)) == 2);

    @as(*volatile u16, @ptrCast(addr)).* = @bitCast(value);
}

pub inline fn forceWrite8(addr: anytype, value: u8) void {
    checkReg(addr, @sizeOf(u8));
    comptime std.debug.assert(@sizeOf(@TypeOf(value)) == 1);

    @as(*volatile u8, @ptrCast(addr)).* = @bitCast(value);
}

// ================================ Comptime checks

pub fn checkRegisterType32(comptime T: type) void {
    if (@bitSizeOf(T) != 32)
        @compileError(@typeName(T) ++ " must be 32 bits");

    if (@alignOf(T) != @alignOf(u32))
        @compileError(@typeName(T) ++ " must be 32-bit aligned");
}
