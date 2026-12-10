--!nolint DeprecatedApi
local env = require("@testing/env")
local spec = require("@testing/spec")
local Maid = require("@KDKit/Maid")
local Signal = require("@KDKit/Signal")

local describe, it, expect = spec.describe, spec.it, spec.expect

local globals = getfenv(0)
local warnings: { string } = {}
local realWarn = globals.warn
local realIsStudio = env.runService.isStudio

local function counter()
    local c = { n = 0 }
    function c.fn()
        c.n += 1
    end
    return c
end

describe("Maid", function()
    spec.beforeEach(function()
        table.clear(warnings)
        globals.warn = function(...)
            local parts = {}
            for i = 1, select("#", ...) do
                table.insert(parts, tostring((select(i, ...))))
            end
            table.insert(warnings, table.concat(parts, " "))
        end
    end)

    spec.afterEach(function()
        globals.warn = realWarn
        env.runService.isStudio = realIsStudio
    end)

    describe("give", function()
        it("returns the task and tracks it until removed", function()
            local maid = Maid.new()
            local c = counter()
            expect(maid:give(c.fn)).toBe(c.fn)
            expect(maid:has(c.fn)).toBe(true)

            maid:remove(c.fn)
            expect(maid:has(c.fn)).toBe(false)
            maid:clean()
            expect(c.n).toBe(0)
        end)

        it("rejects values it cannot clean, including threads", function()
            local maid = Maid.new()
            for _, bad in { 5, "text", true, {}, { name = "no methods" }, coroutine.create(function() end) } do
                expect(function()
                    maid:give(bad)
                end).toThrow("[KDKit.Maid] Invalid task")
            end
            expect(next(maid.tasks)).toBeNil()
        end)

        it("forgets everything on removeAll without cleaning", function()
            local maid = Maid.new()
            local a, b = counter(), counter()
            maid:give(a.fn)
            maid:give(b.fn)
            maid:removeAll()
            maid:clean()
            expect(a.n + b.n).toBe(0)
        end)
    end)

    describe("clean", function()
        it("cleans every task once, and a second clean does nothing", function()
            local maid = Maid.new()
            local counters = {}
            for i = 1, 10 do
                counters[i] = counter()
                maid:give(counters[i].fn)
            end
            maid:clean()
            maid:clean()
            for _, c in counters do
                expect(c.n).toBe(1)
            end
            expect(next(maid.tasks)).toBeNil()
            expect(#warnings).toBe(0)
        end)

        it("cleans every task, including ones given by cleanups during the clean", function()
            local maid = Maid.new()
            local originals: { typeof(counter()) } = {}
            local added: { typeof(counter()) } = {}
            local cleaned = 0
            for i = 1, 256 do
                local c = counter()
                originals[i] = c
                maid:give(function()
                    c.fn()
                    cleaned += 1
                    if cleaned == 128 then
                        for j = 1, 16 do
                            added[j] = counter()
                            maid:give(added[j].fn)
                        end
                    end
                end)
            end

            maid:clean()

            local missed = 0
            for _, c in originals do
                if c.n ~= 1 then
                    missed += 1
                end
            end
            expect(missed).toBe(0)
            expect(#added).toBe(16)
            for _, c in added do
                expect(c.n).toBe(1)
            end
            expect(next(maid.tasks)).toBeNil()
        end)

        it("cleans only the given task when one is passed", function()
            local maid = Maid.new()
            local a, b = counter(), counter()
            maid:give(a.fn)
            maid:give(b.fn)
            maid:clean(a.fn)
            expect(a.n).toBe(1)
            expect(b.n).toBe(0)
            expect(maid:has(b.fn)).toBe(true)
        end)

        it("has destroy, Destroy, disconnect and Disconnect as aliases", function()
            for _, alias in { "destroy", "Destroy", "disconnect", "Disconnect" } do
                local maid = Maid.new() :: any
                local c = counter()
                maid:give(c.fn)
                maid[alias](maid)
                expect(c.n).toBe(1)
            end
        end)

        it("destroys Instances with their descendants", function()
            local maid = Maid.new()
            local folder = Instance.new("Folder")
            folder.Parent = workspace
            local child = Instance.new("Part")
            child.Parent = folder
            maid:give(folder)
            maid:clean()

            expect(folder.Parent).toBeNil()
            expect(function()
                folder.Parent = workspace
            end).toThrow()
            expect(function()
                child.Parent = workspace
            end).toThrow()
        end)

        it("cleans nested maids and Signal connections", function()
            local parent = Maid.new()
            local child = parent:give(Maid.new())
            local c = counter()
            child:give(c.fn)

            local signal = Signal.new()
            local fired = counter()
            parent:give(signal:connect(fired.fn))

            parent:clean()
            signal:fire()
            for _ = 1, 3 do
                task.wait()
            end
            expect(c.n).toBe(1)
            expect(next(child.tasks)).toBeNil()
            expect(fired.n).toBe(0)
        end)

        it("calls the first cleaning method it finds, with self", function()
            local function object(methods: { string }, callable: boolean?)
                local o = { called = {} :: { string }, selfOk = true }
                for _, name in methods do
                    (o :: any)[name] = function(selfArg)
                        o.selfOk = o.selfOk and selfArg == o
                        table.insert(o.called, name)
                    end
                end
                if callable then
                    setmetatable(o, {
                        __call = function()
                            table.insert(o.called, "__call")
                        end,
                    })
                end
                return o
            end

            local cases: { { methods: { string }, callable: boolean, expected: string } } = {
                {
                    methods = { "destroy", "clean", "Disconnect", "disconnect", "Destroy", "Clean" },
                    callable = true,
                    expected = "destroy",
                },
                {
                    methods = { "clean", "Disconnect", "disconnect", "Destroy", "Clean" },
                    callable = true,
                    expected = "clean",
                },
                {
                    methods = { "Disconnect", "disconnect", "Destroy", "Clean" },
                    callable = true,
                    expected = "Disconnect",
                },
                { methods = { "disconnect", "Destroy", "Clean" }, callable = true, expected = "disconnect" },
                { methods = { "Destroy", "Clean" }, callable = true, expected = "Destroy" },
                { methods = { "Clean" }, callable = true, expected = "Clean" },
                { methods = {}, callable = true, expected = "__call" },
            }
            for _, case in cases do
                local maid = Maid.new()
                local o = object(case.methods, case.callable)
                maid:give(o)
                maid:clean()
                expect(o.called).toEqual({ case.expected })
                expect(o.selfOk).toBe(true)
            end
        end)

        it("does not wait for a task that yields", function()
            local maid = Maid.new()
            local started, released, finished = false, false, false
            maid:give(function()
                started = true
                while not released do
                    task.wait()
                end
                finished = true
            end)
            maid:clean()
            expect(started).toBe(true)
            expect(finished).toBe(false)
            expect(next(maid.tasks)).toBeNil()

            released = true
            for _ = 1, 50 do
                if finished then
                    break
                end
                task.wait()
            end
            expect(finished).toBe(true)
        end)
    end)

    describe("errors", function()
        it("warns about a failing task and still cleans the rest", function()
            local maid = Maid.new()
            local before, after = counter(), counter()
            maid:give(before.fn)
            maid:give(function()
                error("cleanup exploded")
            end)
            maid:give({
                destroy = function()
                    error("method exploded")
                end,
            })
            maid:give(after.fn)

            maid:clean()

            expect(before.n).toBe(1)
            expect(after.n).toBe(1)
            expect(next(maid.tasks)).toBeNil()
            expect(#warnings).toBe(2)
            local text = table.concat(warnings, "\n")
            expect(text).toContain("[KDKit.Maid] Failed to clean task")
            expect(text).toContain("cleanup exploded")
            expect(text).toContain("method exploded")
        end)

        it("errors in Studio on cleaning a task it never received or already cleaned", function()
            env.runService.isStudio = true
            local maid = Maid.new()
            local c = counter()
            maid:give(c.fn)
            maid:clean(c.fn)

            expect(function()
                maid:clean(c.fn)
            end).toThrow("Never received or already cleaned")
            expect(function()
                maid:clean(function() end)
            end).toThrow("Never received or already cleaned")
            expect(c.n).toBe(1)
        end)

        it("only warns outside Studio on cleaning a task it never received or already cleaned", function()
            env.runService.isStudio = false
            local maid = Maid.new()
            local c = counter()
            maid:give(c.fn)
            maid:clean(c.fn)

            expect(function()
                maid:clean(c.fn)
            end).never.toThrow()
            expect(c.n).toBe(1)
            expect(#warnings).toBe(1)
            expect(warnings[1]).toContain("Never received or already cleaned")
        end)
    end)
end)
