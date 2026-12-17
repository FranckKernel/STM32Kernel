const std = @import("std");
const builtin = @import("builtin");
const usart = @import("usart");
// const stdio = @import("stdio");

pub fn readField(address: *const volatile u32, comptime T: type, idx: u5) T {
    const width: u5 = @bitSizeOf(@typeInfo(T).@"enum".tag_type);
    const shift: u5 = idx * width;
    const mask: u32 = (@as(u32, 1) << width) - 1;

    return @fromBackingInt(@intCast(@as(
        @typeInfo(T).@"enum".tag_type,
        @intCast((address.* >> shift) & mask),
    )));
}

pub fn writeField(address: *volatile u32, comptime T: type, idx: u5, value: T) void {
    const width: u5 = @bitSizeOf(@typeInfo(T).@"enum".tag_type);
    const shift: u5 = idx * width;
    const mask: u32 = ((@as(u32, 1) << width) - 1) << shift;

    const raw: u32 = @intCast(@backingInt(value));

    address.* = (address.* & ~mask) | ((raw << shift) & mask);
}

const CommonError = error{
    Full,
    Empty,
};

pub fn RingQueue(comptime T: type, comptime capacity: usize) type {
    return struct {
        const Self = @This();

        buffer: [capacity]T = undefined,
        head_idx: usize = 0,
        tail_idx: usize = 0,
        count: usize = 0,

        // ! means error union
        ///
        pub fn enqueue(self: *Self, item: T) error{Full}!void {
            if (self.count == capacity) {
                return error.Full;
            }

            // Zig will perform a value copy
            // So, it should copy.
            self.buffer[self.tail_idx] = item;
            self.tail_idx = (self.tail_idx + 1) % capacity;
            self.count += 1;
        }

        /// Dangerous, this needs to start with a big element. Like, consecutive data
        /// And, then, it must have a len field
        /// It might be worth it to remove this one?
        pub fn enqueueSlice(self: *Self, item: []const u8, max_size: usize) error{ Full, TooLarge }!void {
            if (self.count == capacity) return error.Full;
            if (item.len > max_size) return error.TooLarge;

            const entry = &self.buffer[self.tail_idx];

            @memcpy(entry.msg[0..item.len], item);
            // Careful, hardwritten. Needs a len.
            // And it needs to start with a fixed slice
            entry.len = @intCast(item.len);

            self.tail_idx = (self.tail_idx + 1) % capacity;
            self.count += 1;
            // _ = stdio.printp("memcpy message (in enqueue slice) = {s}\n", .{self.buffer[self.tail_idx - 1].msg[0..3]}) catch {};
        }

        pub fn dequeue(self: *Self) !T {
            if (self.count == 0) {
                return error.Empty;
            }

            const item = self.buffer[self.head_idx];
            self.head_idx = (self.head_idx + 1) % capacity;
            self.count -= 1;
            return item;
        }

        pub fn isEmpty(self: *const Self) bool {
            return self.count == 0;
        }

        pub fn isFull(self: *const Self) bool {
            return self.count == capacity;
        }
    };
}

const common_variables = @import("common_variables");
const print_message_capacity = common_variables.print_message_capacity;
const default_max_dim: usize = 8;

const SplitResult = struct {
    slices: [default_max_dim][]const u8,
    len: usize,
};

///
///
/// Use max_dim = 0 for default behavior. (It will have 8)
pub fn splitTextLength(
    text: []const u8,
    length: usize,
    comptime max_dim: usize,
) !SplitResult {
    if (length == 0) return error.InvalidLength;

    const a: usize = text.len / length;
    const r: usize = text.len % length;

    const used_max_dim: usize = comptime if (max_dim == 0) default_max_dim else max_dim;
    const number_of_slices: usize = if (r > 0) a + 1 else a;

    if (number_of_slices > used_max_dim) {
        return error.TooBig;
    }

    var ret: SplitResult = .{
        .slices = undefined,
        .len = number_of_slices,
    };

    for (0..number_of_slices) |i| {
        const start = i * length;
        const end = @min(start + length, text.len);

        ret.slices[i] = text[start..end];
    }

    return ret;
}
