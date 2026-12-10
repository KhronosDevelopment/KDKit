local spec = require("@testing/spec")
local Signal = require("@KDKit/Signal")

local describe, it, expect = spec.describe, spec.it, spec.expect

local FRAME_LIMIT = 50
local NEVER = 60

local function frames(n: number)
    for _ = 1, n do
        task.wait()
    end
end

local function settle()
    frames(3)
end

local function pending(fn: () -> ...any)
    local state = { done = false, ok = nil :: boolean?, results = nil :: { any }? }
    task.defer(function()
        local packed = table.pack(pcall(fn))
        state.ok = packed[1]
        state.results = table.pack(select(2, table.unpack(packed, 1, packed.n)))
        state.done = true
    end)
    return state
end

local function waitFor(state: { done: boolean })
    for _ = 1, FRAME_LIMIT do
        if state.done then
            break
        end
        task.wait()
    end
    expect(state.done).toBe(true)
end

local function waitForSeconds(state: { done: boolean }, seconds: number)
    local deadline = os.clock() + seconds
    while not state.done and os.clock() < deadline do
        task.wait()
    end
    expect(state.done).toBe(true)
end

describe("Signal", function()
    describe("fire", function()
        it("defers every handler until the firing thread yields, then calls each once with the arguments", function()
            local s = Signal.new()
            local calls: { { any } } = {}
            for i = 1, 3 do
                s:connect(function(a, b)
                    table.insert(calls, { i, a, b })
                end)
            end

            s:fire("x", 7)
            expect(#calls).toBe(0)
            settle()

            expect(#calls).toBe(3)
            local seen = {}
            for _, call in calls do
                expect(call[2]).toBe("x")
                expect(call[3]).toBe(7)
                seen[call[1]] = true
            end
            expect(seen).toEqual({ true, true, true })
        end)

        it("delivers successive fires to one handler in fire order", function()
            local s = Signal.new()
            local got: { number } = {}
            s:connect(function(n)
                table.insert(got, n)
            end)
            for n = 1, 5 do
                s:fire(n)
            end
            settle()
            expect(got).toEqual({ 1, 2, 3, 4, 5 })
        end)

        it("passes nils, including trailing ones, to handlers", function()
            local s = Signal.new()
            local got = nil :: { n: number, [number]: any }?
            s:connect(function(...)
                got = table.pack(...)
            end)
            s:fire(nil, 2, nil, nil)
            settle()
            expect(got).toEqual({ n = 4, [2] = 2 })
        end)
    end)

    describe("connections", function()
        it("stop receiving fires once disconnected, and disconnecting twice is harmless", function()
            local s = Signal.new()
            local a, b = 0, 0
            local conn = s:connect(function()
                a += 1
            end)
            s:connect(function()
                b += 1
            end)

            s:fire()
            settle()
            conn.disconnect()
            conn.disconnect()
            s:fire()
            settle()

            expect(a).toBe(1)
            expect(b).toBe(2)
        end)

        it("can disconnect themselves from inside the handler", function()
            local s = Signal.new()
            local calls = 0
            local conn: Signal.SignalConnection<...any>
            conn = s:connect(function()
                calls += 1
                conn.disconnect()
            end)
            s:fire()
            settle()
            s:fire()
            settle()
            expect(calls).toBe(1)
        end)

        it("made inside a handler only receive later fires", function()
            local s = Signal.new()
            local inner = 0
            local outer = s:connect(function()
                s:connect(function()
                    inner += 1
                end)
            end)
            s:fire()
            settle()
            expect(inner).toBe(0)

            outer.disconnect()
            s:fire()
            settle()
            expect(inner).toBe(1)
        end)

        it("are all removed by clean", function()
            local s = Signal.new()
            local calls = 0
            for _ = 1, 3 do
                s:connect(function()
                    calls += 1
                end)
            end
            s:clean()
            s:fire()
            settle()
            expect(calls).toBe(0)
        end)
    end)

    describe("once", function()
        it("runs exactly once even when fired twice before handlers run", function()
            local s = Signal.new()
            local got: { any } = {}
            s:once(function(v)
                table.insert(got, v)
            end)
            s:fire("first")
            s:fire("second")
            settle()
            s:fire("third")
            settle()
            expect(got).toEqual({ "first" })
            expect(next(s.connections)).toBeNil()
        end)

        it("never runs if disconnected before the fire", function()
            local s = Signal.new()
            local calls = 0
            local conn = s:once(function()
                calls += 1
            end)
            conn.disconnect()
            s:fire()
            settle()
            expect(calls).toBe(0)
        end)
    end)

    describe("wait", function()
        it("yields until the next fire and returns its arguments", function()
            local s = Signal.new()
            local w = pending(function()
                return s:wait(NEVER)
            end)
            settle()
            expect(w.done).toBe(false)

            s:fire("a", nil, 3)
            waitFor(w)
            expect(w.ok).toBe(true)
            local results = w.results :: { any }
            expect(results[1]).toBe("a")
            expect(results[2]).toBeNil()
            expect(results[3]).toBe(3)
        end)

        it("returns trailing nils from the fire", function()
            local s = Signal.new()
            local w = pending(function()
                return s:wait(NEVER)
            end)
            settle()
            s:fire(1, nil)
            waitFor(w)
            expect(w.ok).toBe(true)
            expect(w.results).toEqual({ n = 2, 1 })
        end)

        it("resumes every waiter on one fire, and later waits need a later fire", function()
            local s = Signal.new()
            local waiters = {}
            for i = 1, 3 do
                waiters[i] = pending(function()
                    return s:wait(NEVER)
                end)
            end
            settle()
            s:fire(42)
            for _, w in waiters do
                waitFor(w)
                expect(w.ok).toBe(true)
                expect((w.results :: { any })[1]).toBe(42)
            end
            expect(next(s.waiting)).toBeNil()

            local late = pending(function()
                return s:wait(NEVER)
            end)
            settle()
            expect(late.done).toBe(false)
            s:fire(43)
            waitFor(late)
            expect((late.results :: { any })[1]).toBe(43)
        end)

        it("errors once the timeout passes without a fire", function()
            local s = Signal.new()
            local w = pending(function()
                return s:wait(0.05, NEVER)
            end)
            waitForSeconds(w, 5)
            expect(w.ok).toBe(false)
            expect(tostring((w.results :: { any })[1])).toContain("Signal wait timed out")
        end)

        it("stops waiting once it times out", function()
            local s = Signal.new()
            local w = pending(function()
                return s:wait(0.05, NEVER)
            end)
            waitForSeconds(w, 5)
            expect(w.ok).toBe(false)
            expect(tostring((w.results :: { any })[1])).toContain("Signal wait timed out")
            expect(next(s.waiting)).toBeNil()
        end)

        it("is cancelled by clean", function()
            local s = Signal.new()
            local w = pending(function()
                return s:wait(NEVER)
            end)
            settle()
            s:clean()
            waitFor(w)
            expect(w.ok).toBe(false)
            expect(tostring((w.results :: { any })[1])).toContain("Signal wait was cancelled")
        end)

        it("still returns the fire's arguments if clean runs before the waiter resumes", function()
            local s = Signal.new()
            local w = pending(function()
                return s:wait(NEVER)
            end)
            settle()
            s:fire("kept")
            s:clean()
            waitFor(w)
            expect(w.ok).toBe(true)
            expect((w.results :: { any })[1]).toBe("kept")
        end)

        it("is resolved by finishWaiting without calling handlers", function()
            local s = Signal.new()
            local calls = 0
            s:connect(function()
                calls += 1
            end)
            local w = pending(function()
                return s:wait(NEVER)
            end)
            settle()
            s:finishWaiting("done")
            waitFor(w)
            settle()
            expect((w.results :: { any })[1]).toBe("done")
            expect(calls).toBe(0)
        end)
    end)

    describe("invoke", function()
        it("runs handlers before returning and collects one result per handler", function()
            local s = Signal.new() :: Signal.Signal<(number), (number, number)>
            for i = 1, 3 do
                s:connect(function(x)
                    return x * i, i
                end)
            end
            local results = s:invoke(10)
            expect(#results).toBe(3)
            local byIndex = {}
            for _, r in results do
                expect(r.success).toBe(true)
                local ok, product, i = (r :: any):result()
                expect(ok).toBe(true)
                expect(product).toBe(10 * i)
                byIndex[i] = true
            end
            expect(byIndex).toEqual({ true, true, true })
        end)

        it("isolates a failing handler from the others", function()
            local s = Signal.new() :: Signal.Signal<(), (string)>
            local ran = 0
            s:connect(function()
                ran += 1
                return "fine"
            end)
            s:connect(function()
                error("handler exploded")
            end)
            s:connect(function()
                ran += 1
                return "fine"
            end)

            local results = s:invoke()
            expect(ran).toBe(2)
            local failures = 0
            for _, r in results do
                if r.success then
                    expect((r.results :: { any })[1]).toBe("fine")
                else
                    failures += 1
                    expect(r.traceback).toContain("handler exploded")
                end
            end
            expect(failures).toBe(1)
        end)

        it("waits for yielding handlers to finish", function()
            local s = Signal.new()
            local finished = 0
            for n = 1, 3, 2 do
                s:connect(function()
                    frames(n)
                    finished += 1
                end)
            end
            local results = s:invoke()
            expect(#results).toBe(2)
            expect(finished).toBe(2)
        end)

        it("also resolves waiters", function()
            local s = Signal.new()
            local w = pending(function()
                return s:wait(NEVER)
            end)
            settle()
            s:invoke("via invoke")
            waitFor(w)
            expect((w.results :: { any })[1]).toBe("via invoke")
        end)
    end)
end)
