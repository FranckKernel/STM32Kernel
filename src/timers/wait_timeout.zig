const std = @import("std");

extern fn wait_seconds_noop(seconds: f32) void;

pub extern fn get_time_s() f32;
pub extern fn get_time_ms() f32;

pub fn waitSeconds(waitTimeSeconds: f32) void {
    const startTime: f32 = get_time_s();

    while (true) {
        const nowTime: f32 = get_time_s();
        const deltaTime = nowTime - startTime;
        if (deltaTime > waitTimeSeconds) {
            return;
        }
    }
}

pub fn waitSecondsNoop(waitTimeSeconds: f32) void {
    return wait_seconds_noop(waitTimeSeconds);
}

const VoidPredicate = *const fn () bool;

pub fn waitUntilOrTimeoutVoid(
    timeoutTimeSeconds: f32,
    predicate: VoidPredicate,
) error{TimedOut}!void {
    const startTime = get_time_s();

    while (true) {
        if (predicate()) return;

        const elapsed = get_time_s() - startTime;
        if (elapsed >= timeoutTimeSeconds) {
            return error.TimedOut;
        }
    }
}

pub fn waitUntilOrTimeoutGeneric(
    timeoutTimeSeconds: f32,
    comptime predicate: anytype,
    args: anytype,
) error{TimedOut}!void {
    const ArgsType = @TypeOf(args);

    comptime {
        // Comptime here is redundant. But it's nice to have it all grouped in one block
        const PredicateType = @TypeOf(predicate);
        const predicateInfo = @typeInfo(PredicateType);

        if (predicateInfo != .@"fn") {
            @compileError("Predicate must be a function");
        }

        const FnInfo = predicateInfo.@"fn";

        if (FnInfo.params.len != 1) {
            @compileError("Predicate must accept exactly one argument");
        }

        const PredicateArgType = FnInfo.params[0].type orelse
            @compileError("Predicate argument must have a known type");

        if (PredicateArgType != ArgsType) {
            @compileError("Predicate argument type does not match args");
        }

        if (FnInfo.return_type.? != bool) {
            @compileError("Predicate must return bool");
        }
    }

    const startTime = get_time_s();

    while (true) {
        if (predicate(args)) return;

        if (get_time_s() - startTime > timeoutTimeSeconds) {
            return error.TimedOut;
        }
    }
}

// example usage
fn isReady(value: u32) bool {
    return value == 42;
}

fn main() !void {
    const value: u32 = 42;

    try waitUntilOrTimeoutGeneric(5.0, isReady, value);
}
