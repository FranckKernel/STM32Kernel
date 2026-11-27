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
