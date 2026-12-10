--!nolint DeprecatedApi
local spec = require("@testing/spec")
local Mutex = require("@KDKit/Mutex")

local describe, it, expect = spec.describe, spec.it, spec.expect

local globals = getfenv(0)
local warnings: { string } = {}
local realWarn = globals.warn

local FRAME_LIMIT = 200

local function waitFrames(condition: () -> boolean)
    for _ = 1, FRAME_LIMIT do
        if condition() then
            break
        end
        task.wait()
    end
    expect(condition()).toBe(true)
end

local function waitSeconds(condition: () -> boolean, seconds: number)
    local deadline = os.clock() + seconds
    while not condition() and os.clock() < deadline do
        task.wait()
    end
    expect(condition()).toBe(true)
end

local function gate(isOpen: () -> boolean)
    while not isOpen() do
        task.wait()
    end
end

local function frames(n: number)
    for _ = 1, n do
        task.wait()
    end
end

local function background(fn: () -> ...any)
    local state = { done = false, ok = nil :: boolean?, err = nil :: any }
    task.defer(function()
        local ok, err = pcall(fn)
        state.ok, state.err, state.done = ok, err, true
    end)
    return state
end
type Background = typeof(background(function() end))

describe("Mutex", function()
    spec.beforeEach(function()
        table.clear(warnings)
        globals.warn = function(...)
            table.insert(warnings, tostring((...)))
        end
    end)

    spec.afterEach(function()
        globals.warn = realWarn
    end)

    describe("lock", function()
        it("returns what the function returns and releases the lock", function()
            local m = Mutex.new()
            local a, b, c = m:lock(function()
                expect(m.locked).toBe(true)
                return 1, nil, "three"
            end)
            expect(a).toBe(1)
            expect(b).toBeNil()
            expect(c).toBe("three")
            expect(m.locked).toBe(false)
        end)

        it("never lets two threads hold it at once, and every waiter eventually runs", function()
            local m = Mutex.new()
            local holders, maxHolders, completed = 0, 0, 0
            local log: { string } = {}
            for i = 1, 5 do
                task.defer(function()
                    m:lock(function()
                        holders += 1
                        maxHolders = math.max(maxHolders, holders)
                        table.insert(log, `+{i}`)
                        frames(2)
                        table.insert(log, `-{i}`)
                        holders -= 1
                    end)
                    completed += 1
                end)
            end
            waitFrames(function()
                return completed == 5
            end)

            expect(maxHolders).toBe(1)
            expect(#log).toBe(10)
            for k = 1, #log, 2 do
                expect(log[k]:sub(1, 1)).toBe("+")
                expect(log[k + 1]).toBe("-" .. log[k]:sub(2))
            end
            expect(m.locked).toBe(false)
        end)

        it("is released when the function errors, and the error reaches the caller", function()
            local m = Mutex.new()
            expect(function()
                m:lock(function()
                    error("inside the lock")
                end)
            end).toThrow("inside the lock")
            expect(m.locked).toBe(false)

            expect(m:lock(function()
                return "usable again"
            end)).toBe("usable again")
        end)

        it("is not re-entrant: a nested lock in the same thread times out", function()
            local m = Mutex.new(0.05)
            local innerRan = false
            expect(function()
                m:lock(function()
                    m:lock(function()
                        innerRan = true
                    end)
                end)
            end).toThrow("Timed out after")
            expect(innerRan).toBe(false)
            expect(m.locked).toBe(false)
        end)

        it("times out a waiter while another thread holds it, leaving the holder unaffected", function()
            -- the warning is due at half the timeout: keep that far above any scheduling stall
            local m = Mutex.new(0.5)
            local release = false
            local holder = background(function()
                return m:lock(function()
                    gate(function()
                        return release
                    end)
                end)
            end)
            waitFrames(function()
                return m.locked
            end)

            local waiterRan = false
            local waiter = background(function()
                m:lock(function()
                    waiterRan = true
                end)
            end)
            waitSeconds(function()
                return waiter.done
            end, 5)

            expect(waiter.ok).toBe(false)
            expect(tostring(waiter.err)).toContain("[KDKit.Mutex] Timed out after 0.5 seconds")
            expect(waiterRan).toBe(false)
            expect(#warnings).toBe(1)
            expect(warnings[1]).toContain("Potential deadlock detected")
            expect(m.locked).toBe(true)

            release = true
            waitFrames(function()
                return holder.done
            end)
            expect(holder.ok).toBe(true)
            expect(m.locked).toBe(false)
        end)

        it("makes waiters and new lockers error once destroyed", function()
            local m = Mutex.new()
            local release = false
            local holder = background(function()
                m:lock(function()
                    gate(function()
                        return release
                    end)
                end)
            end)
            waitFrames(function()
                return m.locked
            end)
            local waiter = background(function()
                m:lock(function() end)
            end)
            frames(2)
            expect(waiter.done).toBe(false)
            m:destroy()
            waitFrames(function()
                return waiter.done
            end)
            release = true
            waitFrames(function()
                return holder.done
            end)

            expect(holder.ok).toBe(true)
            expect(waiter.ok).toBe(false)
            expect(tostring(waiter.err)).toContain("The mutex has been destroyed")
            expect(function()
                m:lock(function() end)
            end).toThrow("The mutex has been destroyed")
        end)
    end)

    describe("unlock", function()
        it("releases the lock for the duration of a non-yielding function, then takes it back", function()
            local m = Mutex.new()
            local lockedInside, lockedAfter
            local result = m:lock(function(unlock)
                local value = unlock(function()
                    lockedInside = m.locked
                    return "from unlocked"
                end)
                lockedAfter = m.locked
                return value
            end)
            expect(lockedInside).toBe(false)
            expect(lockedAfter).toBe(true)
            expect(result).toBe("from unlocked")
            expect(m.locked).toBe(false)
        end)

        it("lets the unlocked function take the lock itself", function()
            local m = Mutex.new(1)
            local order: { string } = {}
            m:lock(function(unlock)
                table.insert(order, "outer")
                unlock(function()
                    m:lock(function()
                        table.insert(order, "inner")
                    end)
                end)
                table.insert(order, "outer again")
                expect(m.locked).toBe(true)
            end)
            expect(order).toEqual({ "outer", "inner", "outer again" })
            expect(m.locked).toBe(false)
        end)

        it("waits for an unlocked function that yields while holding the lock it took", function()
            local m = Mutex.new(1)
            local order: { string } = {}
            local result = m:lock(function(unlock)
                local value = unlock(function()
                    return m:lock(function()
                        table.insert(order, "inner start")
                        frames(3)
                        table.insert(order, "inner end")
                        return "inner"
                    end)
                end)
                table.insert(order, "outer again")
                expect(m.locked).toBe(true)
                return value
            end)
            expect(result).toBe("inner")
            expect(order).toEqual({ "inner start", "inner end", "outer again" })
            expect(m.locked).toBe(false)
        end)

        it("waits for a thread that took the lock meanwhile before taking it back", function()
            local m = Mutex.new()
            local holders, maxHolders = 0, 0
            local log: { string } = {}
            local function critical(name: string)
                holders += 1
                maxHolders = math.max(maxHolders, holders)
                table.insert(log, `+{name}`)
                frames(3)
                table.insert(log, `-{name}`)
                holders -= 1
            end

            local other: Background?
            local outer = background(function()
                m:lock(function(unlock)
                    unlock(function()
                        m:lock(function()
                            frames(1)
                        end)
                        other = background(function()
                            m:lock(function()
                                critical("other")
                            end)
                        end)
                    end)
                    critical("outer")
                end)
            end)
            waitFrames(function()
                return outer.done and other ~= nil and other.done
            end)
            local competitor = assert(other)

            expect(outer.ok).toBe(true)
            expect(competitor.ok).toBe(true)
            expect(maxHolders).toBe(1)
            expect(log).toEqual({ "+other", "-other", "+outer", "-outer" })
            expect(m.locked).toBe(false)
        end)

        it("does not release another thread's lock when taking it back times out", function()
            local m = Mutex.new(0.1)
            local release = false
            local other: Background?
            local outerRanAgain = false
            local outer = background(function()
                m:lock(function(unlock)
                    unlock(function()
                        m:lock(function()
                            frames(1)
                        end)
                        other = background(function()
                            m:lock(function()
                                gate(function()
                                    return release
                                end)
                            end)
                        end)
                    end)
                    outerRanAgain = true
                end)
            end)
            waitSeconds(function()
                return outer.done
            end, 5)

            expect(outer.ok).toBe(false)
            expect(tostring(outer.err)).toContain("Timed out after")
            local competitor = assert(other)
            expect(outerRanAgain).toBe(false)
            expect(competitor.done).toBe(false)
            expect(m.locked).toBe(true)

            release = true
            waitFrames(function()
                return competitor.done
            end)
            expect(competitor.ok).toBe(true)
            expect(m.locked).toBe(false)
        end)

        it("re-acquires after the unlocked function errors and passes the error on", function()
            local m = Mutex.new()
            local ok, err, lockedAfterError = m:lock(function(unlock)
                local ok, err = pcall(unlock, function()
                    error("unlocked failure")
                end)
                return ok, err, m.locked
            end)
            expect(ok).toBe(false)
            expect(tostring(err)).toContain("unlocked failure")
            expect(lockedAfterError).toBe(true)
            expect(m.locked).toBe(false)
        end)

        it("refuses a function that yields without taking the lock", function()
            local m = Mutex.new()
            expect(function()
                m:lock(function(unlock)
                    unlock(function()
                        task.wait()
                    end)
                end)
            end).toThrow("You may not unlock a function which yields before acquiring the mutex lock")
            expect(m.locked).toBe(false)
        end)

        it("stops a refused function so it never runs without the lock", function()
            local m = Mutex.new()
            local resumed = false
            local ok = pcall(function()
                m:lock(function(unlock)
                    unlock(function()
                        task.wait()
                        resumed = true
                    end)
                end)
            end)
            expect(ok).toBe(false)
            frames(5)
            expect(resumed).toBe(false)
        end)

        it("cannot be used after its lock was released", function()
            local m = Mutex.new()
            local saved: (() -> ()) -> ()
            m:lock(function(unlock)
                saved = unlock
            end)
            expect(function()
                saved(function() end)
            end).toThrow("This unlocker is not available")
        end)
    end)

    describe("acquire and release", function()
        it("hand out a new owner token each time and only the owner may release", function()
            local m = Mutex.new()
            local first = m:acquire()
            expect(m.locked).toBe(true)
            expect(function()
                m:release(first + 1)
            end).toThrow("You may not release a mutex lock you do not own")
            expect(m.locked).toBe(true)
            m:release(first)
            expect(m.locked).toBe(false)

            local second = m:acquire()
            expect(second).never.toBe(first)
            expect(function()
                m:release(first)
            end).toThrow("You may not release a mutex lock you do not own")
            m:release(second)
        end)

        it("block lock until released", function()
            local m = Mutex.new()
            local token = m:acquire()
            local ran = false
            local waiter = background(function()
                m:lock(function()
                    ran = true
                end)
            end)
            frames(3)
            expect(ran).toBe(false)
            m:release(token)
            waitFrames(function()
                return waiter.done
            end)
            expect(waiter.ok).toBe(true)
            expect(ran).toBe(true)
        end)

        it("refuses a second owner while locked", function()
            local m = Mutex.new()
            local token = m:acquire()
            expect(function()
                m:newOwner()
            end).toThrow("already owns this lock")
            m:release(token)
        end)
    end)
end)
