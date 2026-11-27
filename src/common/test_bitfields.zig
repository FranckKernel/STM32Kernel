const std = @import("std");

pub const PinMode = enum(u4) {
    input = 0,
    output = 1,
    alternate = 2,
    analog = 3,
    special = 4,
};

fn FieldType(comptime Pointer: type) type {
    const Register = @typeInfo(Pointer).pointer.child;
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

pub fn readField(
    address: *const volatile u32,
    comptime T: type,
    idx: u5,
) T {
    const width: u5 = @bitSizeOf(@typeInfo(T).@"enum".tag_type);
    const shift: u5 = idx * width;
    const mask: u32 = (@as(u32, 1) << width) - 1;

    return @fromBackingInt(@intCast(@as(
        @typeInfo(T).@"enum".tag_type,
        @intCast((address.* >> shift) & mask),
    )));
}

pub fn writeField(
    address: *volatile u32,
    comptime T: type,
    idx: u5,
    value: T,
) void {
    const width: u5 = @bitSizeOf(@typeInfo(T).@"enum".tag_type);
    const shift: u5 = idx * width;
    const mask: u32 = ((@as(u32, 1) << width) - 1) << shift;

    const raw: u32 = @intCast(@backingInt(value));

    address.* = (address.* & ~mask) | ((raw << shift) & mask);
}

test "write and read individual fields" {
    var register: u32 = 0;

    writeField(&register, PinMode, 0, .output);
    writeField(&register, PinMode, 1, .alternate);
    writeField(&register, PinMode, 2, .analog);
    writeField(&register, PinMode, 3, .special);

    try std.testing.expectEqual(PinMode.output, readField(&register, PinMode, 0));
    try std.testing.expectEqual(PinMode.alternate, readField(&register, PinMode, 1));
    try std.testing.expectEqual(PinMode.analog, readField(&register, PinMode, 2));
    try std.testing.expectEqual(PinMode.special, readField(&register, PinMode, 3));
}

test "writing a field preserves neighboring fields" {
    var register: u32 = 0x12345678;

    writeField(&register, PinMode, 2, .analog);

    try std.testing.expectEqual(@as(u32, 0x12345378), register);
}

test "all eight fields can be written" {
    var register: u32 = 0;

    for (0..8) |i| {
        writeField(&register, PinMode, @intCast(i), .output);
    }

    try std.testing.expectEqual(@as(u32, 0x11111111), register);

    for (0..8) |i| {
        try std.testing.expectEqual(
            PinMode.output,
            readField(&register, PinMode, @intCast(i)),
        );
    }
}

test "volatile register access" {
    var register: u32 = 0;
    const ptr: *volatile u32 = &register;

    writeField(ptr, PinMode, 7, .special);

    try std.testing.expectEqual(
        PinMode.special,
        readField(ptr, PinMode, 7),
    );
}
