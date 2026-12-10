local spec = require("@testing/spec")
local Utils = require("@KDKit/Utils")

local describe, it, expect = spec.describe, spec.it, spec.expect

local function sorted<T>(t: { T }): { T }
    local copy = table.clone(t)
    table.sort(copy :: any)
    return copy
end

local function abs(x: number): number
    return math.abs(x)
end

local function isSorted(t: { number }): boolean
    for i = 2, #t do
        if t[i - 1] > t[i] then
            return false
        end
    end
    return true
end

local function eachSequence(
    maxLength: number,
    lo: number,
    hi: number,
    nonDecreasing: boolean,
    visit: ({ number }) -> ()
)
    local t: { number } = {}
    local function extend(depth: number)
        visit(t)
        if depth == maxLength then
            return
        end
        for v = if nonDecreasing and depth > 0 then t[depth] else lo, hi do
            t[depth + 1] = v
            extend(depth + 1)
        end
        t[depth + 1] = nil
    end
    extend(0)
end

describe("strings", function()
    it("strips whitespace of every kind from the requested sides", function()
        local s = " \n\t hello there \r\n "
        expect(Utils.strip(s)).toBe("hello there")
        expect(Utils.lstrip(s)).toBe("hello there \r\n ")
        expect(Utils.rstrip(s)).toBe(" \n\t hello there")
        expect(Utils.strip("   ")).toBe("")
        expect(Utils.strip("")).toBe("")
    end)

    it("splits on whitespace runs or on a character class, dropping empty fields", function()
        expect(Utils.split("  \r\n whitespace   is  \t\t stripped \n ")).toEqual({ "whitespace", "is", "stripped" })
        expect(Utils.split("a_b_c", "_")).toEqual({ "a", "b", "c" })
        expect(Utils.split("abc123xyz", "%d")).toEqual({ "abc", "xyz" })
        expect(Utils.split("a,,b,", ",")).toEqual({ "a", "b" })
        expect(Utils.split("a-b_c", "-_")).toEqual({ "a", "b", "c" })
        expect(Utils.split("a.b", ".")).toEqual({ "a", "b" })
        expect(Utils.split("", ",")).toEqual({})
    end)

    it("splits a string into single characters", function()
        expect(Utils.characters("abc")).toEqual({ "a", "b", "c" })
        expect(Utils.characters("")).toEqual({})
    end)

    it("classifies characters like the documented examples", function()
        local cases = {
            { Utils.isAlpha, "Hello", true },
            { Utils.isAlpha, "Hello!", false },
            { Utils.isAlpha, "iHave3Apples", false },
            { Utils.isAlpha, "", true },
            { Utils.isUpper, "HELLO123", true },
            { Utils.isUpper, "Hello", false },
            { Utils.isLower, "hello123", true },
            { Utils.isLower, "hellO", false },
            { Utils.isNumeric, "0123456789", true },
            { Utils.isNumeric, "-5", false },
            { Utils.isNumeric, "1.5", false },
            { Utils.isAlphanumeric, "abc123", true },
            { Utils.isAlphanumeric, "abc 123", false },
            { Utils.isAlphanumeric, "", true },
        }
        for _, case in cases do
            expect((case[1] :: any)(case[2])).toBe(case[3])
        end
    end)

    it("checks prefixes and suffixes, including empty and over-long ones", function()
        expect(Utils.startsWith("hello world", "hello")).toBe(true)
        expect(Utils.startsWith("hello", "hello world")).toBe(false)
        expect(Utils.startsWith("abc", "")).toBe(true)
        expect(Utils.startsWith("", "a")).toBe(false)
        expect(Utils.startsWith("a.b", "%.")).toBe(false)
        expect(Utils.endsWith("hello world", "world")).toBe(true)
        expect(Utils.endsWith("bc", "abc")).toBe(false)
        expect(Utils.endsWith("abc", "")).toBe(true)
        expect(Utils.endsWith("", "abc")).toBe(false)
    end)

    it("indents every line", function()
        expect(Utils.indent("hello\nworld")).toBe("    hello\n    world")
        expect(Utils.indent("a\n\nb", "| ")).toBe("| a\n| \n| b")
        expect(Utils.indent("", "> ")).toBe("> ")
    end)

    it("indents with strings containing percent signs literally", function()
        expect(Utils.indent("a\nb", "% ")).toBe("% a\n% b")
        expect(Utils.indent("a\nb", "%1")).toBe("%1a\n%1b")
        expect(Utils.indent("a\nb", "%%")).toBe("%%a\n%%b")
    end)
end)

describe("collections", function()
    it("lists keys and values in array order for arrays", function()
        expect(Utils.keys({ "a", "b", "c" })).toEqual({ 1, 2, 3 })
        expect(Utils.values({ "a", "b", "c" })).toEqual({ "a", "b", "c" })
        expect(sorted(Utils.keys({ x = 1, y = 2, z = 3 }))).toEqual({ "x", "y", "z" })
        expect(sorted(Utils.values({ x = 3, y = 1, z = 2 }))).toEqual({ 1, 2, 3 })
        expect(Utils.keys({})).toEqual({})
    end)

    it("counts dictionary entries, inverts and deduplicates", function()
        expect(Utils.count({})).toBe(0)
        expect(Utils.count({ 1, 2, a = 3, [false] = 4 })).toBe(4)
        expect(Utils.invert({ a = "b", c = "d" })).toEqual({ b = "a", d = "c" })
        expect(Utils.invert({ "x", "y", "x" })).toEqual({ x = 3, y = 2 })
        expect(sorted(Utils.unique({ "a", "b", "c", "a", "b" }))).toEqual({ "a", "b", "c" })
    end)

    it("maps with every evaluator form without touching the input", function()
        local input = { { name = "a", pos = { x = 1 } }, { name = "b", pos = { x = 2 } } }
        local snapshot = Utils.deepCopy(input)
        expect(Utils.map({ 1, 2, 3 }, function(v: number)
            return v ^ 3
        end)).toEqual({ 1, 8, 27 })
        expect(Utils.map({ a = 1, b = 2 }, function(v: number, k: string)
            return k .. v
        end)).toEqual({ a = "a1", b = "b2" })
        expect(Utils.map(input, "name" :: any)).toEqual({ "a", "b" })
        expect(Utils.map(input, { "pos", "x" } :: any)).toEqual({ 1, 2 })
        expect(Utils.map(input, nil :: any)).toEqual(input)
        expect(input).toEqual(snapshot)
    end)

    it("imap transforms in place and returns the same table", function()
        local t = { 1, 2, 3 }
        expect(Utils.imap(t, function(v: number)
            return v * v
        end)).toBe(t)
        expect(t).toEqual({ 1, 4, 9 })
    end)

    it("mapf rekeys, passes a running index and drops nil keys", function()
        expect(Utils.mapf({ 1, 2, 3 }, function(v: number, k: number)
            return k + 1, v ^ 2
        end)).toEqual({ [2] = 1, [3] = 4, [4] = 9 })
        local indices = {}
        local out = Utils.mapf({ "a", "b", "c" }, function(v: string, _k: number, index: number)
            table.insert(indices, index)
            return if v == "b" then nil else v, index
        end)
        expect(indices).toEqual({ 1, 2, 3 })
        expect(out).toEqual({ a = 1, c = 3 })
    end)

    it("selects and rejects into compact arrays or keyed maps", function()
        local function even(x: number)
            return x % 2 == 0
        end
        expect(Utils.select({ 1, 2, 3, 4, 5 }, even)).toEqual({ 2, 4 })
        expect(Utils.reject({ 1, 2, 3, 4, 5 }, even)).toEqual({ 1, 3, 5 })
        expect(Utils.selectMap({ 1, 2, 3, 4 }, even)).toEqual({ [2] = 2, [4] = 4 })
        expect(Utils.rejectMap({ a = 1, b = 2 }, even)).toEqual({ a = 1 })
        expect(Utils.select({ { on = true, id = 1 }, { on = false, id = 2 } }, "on" :: any)).toEqual({
            { on = true, id = 1 },
        })
        expect(Utils.select({ 1, false, 2 } :: { any })).toEqual({ 1, 2 })
        expect(Utils.select({}, even)).toEqual({})
    end)

    it("find returns the first match and its key, or nothing", function()
        local v, k = Utils.find({ 5, 8, 10, 12 }, function(x: number)
            return x % 2 == 0
        end)
        expect(v).toBe(8)
        expect(k).toBe(2)
        local nv, nk = Utils.find({ 1, 3 }, function(x: number)
            return x > 5
        end)
        expect(nv).toBeNil()
        expect(nk).toBeNil()
        expect(Utils.index({ "a", "b", "a" }, "a")).toBe(1)
        expect(Utils.index({ x = "a" }, "a")).toBe("x")
        expect(Utils.index({ "a" }, "z")).toBeNil()
    end)

    it("any and all handle empty tables and stop at the first decisive element", function()
        expect(Utils.any({})).toBe(false)
        expect(Utils.all({})).toBe(true)
        expect(Utils.any({ false, true })).toBe(true)
        expect(Utils.all({ true, false })).toBe(false)
        local calls = 0
        local function negative(x: number)
            calls += 1
            return x < 0
        end
        expect(Utils.any({ 1, -2, 3, 4 }, negative)).toBe(true)
        expect(calls).toBe(2)
        calls = 0
        expect(Utils.all({ -1, 2, -3 }, negative)).toBe(false)
        expect(calls).toBe(2)
    end)

    it("min and max return value, key and (for min) the evaluation; ties keep the first", function()
        local v, k, e = Utils.min({ -8, 3 }, abs)
        expect({ v, k, e }).toEqual({ 3, 2, 3 })
        expect({ Utils.min({ 3, 1, 8, 1 }) }).toEqual({ 1, 2 })
        expect({ Utils.max({ 3, 9, 8, 9 }) }).toEqual({ 9, 2 })
        expect({ Utils.max({ -1, 5, -7 }, abs) }).toEqual({ -7, 3 })
        expect({ Utils.min({ -2, -5, -1 }) }).toEqual({ -5, 2 })
        expect(Utils.minKey({ a = 2, b = 1, c = 4 })).toBe("b")
        expect(Utils.maxKey({ a = 2, b = 1, c = 4 })).toBe("c")
        expect(Utils.minKey({ { n = 4 }, { n = 2 }, { n = 2 } }, "n" :: any)).toBe(2)
        expect(Utils.min({})).toBeNil()
        expect(Utils.max({}, abs)).toBeNil()
    end)

    it("sums, averages and finds the median without reordering the input", function()
        expect(Utils.sum({})).toBe(0)
        expect(Utils.sum({ 1, 2, 3 })).toBe(6)
        expect(Utils.sum({ { n = 2 }, { n = -5 } }, "n" :: any)).toBe(-3)
        expect(Utils.mean({ 7, 9, 2 })).toBe(6)
        expect(Utils.mean({ 3, 8 })).toBe(5.5)
        local input = { 9, 1, 5, 3 }
        expect(Utils.median(input)).toBe(4)
        expect(input).toEqual({ 9, 1, 5, 3 })
        expect(Utils.median({ 5, -1, 2 })).toBe(2)
        expect(Utils.median({ 7 })).toBe(7)
        expect(function()
            Utils.median({})
        end).toThrow("empty")
    end)

    it("merges and extends in place or into copies", function()
        local x = { a = 1, b = 2, c = 3 }
        expect(Utils.imerge(x, { a = 2, d = 4 }, { a = 9 })).toBe(x)
        expect(x).toEqual({ a = 9, b = 2, c = 3, d = 4 })
        local dst = { a = 1, b = 2 }
        expect(Utils.merge(dst, { a = 2, c = 3 })).toEqual({ a = 2, b = 2, c = 3 })
        expect(dst).toEqual({ a = 1, b = 2 })

        local left = { "a", "b" }
        expect(Utils.iextend(left, { "c" }, {}, { "d", "e" })).toBe(left)
        expect(left).toEqual({ "a", "b", "c", "d", "e" })
        local l2 = { 1 }
        expect(Utils.extend(l2, { 2, 3 })).toEqual({ 1, 2, 3 })
        expect(l2).toEqual({ 1 })
    end)

    it("reverses arrays of any length", function()
        for n = 0, 5 do
            local t, expected = {}, {}
            for i = 1, n do
                t[i] = i
                expected[n - i + 1] = i
            end
            expect(Utils.reverse(t)).toEqual(expected)
            expect(Utils.ireverse(t)).toBe(t)
            expect(t).toEqual(expected)
        end
    end)

    it("recognises linear arrays", function()
        expect(Utils.isLinearArray({})).toBe(true)
        expect(Utils.isLinearArray({ "a", "b", "c" })).toBe(true)
        expect(Utils.isLinearArray({ [2] = "a", [1] = "b", [3] = "c" })).toBe(true)
        expect(Utils.isLinearArray({ "a", "b", extra = "d" } :: any)).toBe(false)
        expect(Utils.isLinearArray({ [2] = "a", [3] = "c" })).toBe(false)
        expect(Utils.isLinearArray({ 1, nil, 3 })).toBe(false)
        expect(Utils.isLinearArray({ ["1"] = "a" } :: any)).toBe(false)
    end)

    it("compares value sets regardless of order", function()
        expect(Utils.setsEqual({ 1, 2, 3 }, { 3, 1, 2 })).toBe(true)
        expect(Utils.setsEqual({}, {})).toBe(true)
        expect(Utils.setsEqual({ 1, 2 }, { 1, 2, 3 })).toBe(false)
        expect(Utils.setsEqual({ 1, 2 }, { 1, 3 })).toBe(false)
    end)
end)

describe("lookup", function()
    it("getattr returns the default only for missing values or failed indexing", function()
        expect(Utils.getattr({ a = 123 }, "b", 456)).toBe(456)
        expect(Utils.getattr({ a = false }, "a", 456)).toBe(false)
        expect(Utils.getattr(5, "x", "d")).toBe("d")
        expect(Utils.getattr(Vector3.new(), "blah")).toBeNil()
        expect(Utils.getattr(Vector3.new(1, 2, 3), "Y")).toBe(2)
    end)

    it("dig walks nested values and stops at nil", function()
        local t = { a = { b = { c = 1, f = false } } }
        expect(Utils.dig(t, "a", "b", "c")).toBe(1)
        expect(Utils.dig(t, "a", "b", "f")).toBe(false)
        expect(Utils.dig(t, "a", "x", "c")).toBeNil()
        expect(Utils.dig(nil, "a")).toBeNil()
        expect(Utils.dig(t)).toBe(t)
        expect(Utils.dig({ { "x", "y" } }, 1, 2)).toBe("y")
    end)

    it("setattr reports whether the assignment worked", function()
        local t = {}
        expect(Utils.setattr(t, "a", 1)).toBe(true)
        expect(t.a).toBe(1)
        expect(Utils.setattr(table.freeze({}), "a", 1)).toBe(false)
        expect(Utils.setattr(5, "a", 1)).toBe(false)
    end)

    it("callable accepts functions and tables with __call only", function()
        expect(Utils.callable(print)).toBe(true)
        expect(Utils.callable(function() end)).toBe(true)
        expect(Utils.callable(setmetatable({}, { __call = function() end }))).toBe(true)
        expect(Utils.callable(setmetatable({}, { __index = { __call = function() end } }))).toBe(false)
        expect(Utils.callable({})).toBe(false)
        expect(Utils.callable("print")).toBe(false)
    end)
end)

describe("equality and copying", function()
    it("shallowEqual compares one level, deepEqual recurses", function()
        expect(Utils.shallowEqual({ a = 1, b = 2 }, { b = 2, a = 1 })).toBe(true)
        expect(Utils.shallowEqual({ a = 1 }, { a = 1, b = 2 })).toBe(false)
        expect(Utils.shallowEqual({ a = { 1 } }, { a = { 1 } })).toBe(false)
        expect(Utils.shallowEqual(1, 1)).toBe(true)
        expect(Utils.shallowEqual({}, 1)).toBe(false)
        expect(Utils.deepEqual({ a = 1, b = { 1, 2, { c = 3 } } }, { b = { 1, 2, { c = 3 } }, a = 1 })).toBe(true)
        expect(Utils.deepEqual({ b = { 1, 2 } }, { b = { 1, 2, 3 } })).toBe(false)
        expect(Utils.deepEqual({ a = false }, {})).toBe(false)
        expect(Utils.deepEqual({}, { a = false })).toBe(false)
        expect(Utils.deepEqual({ 1 }, { "1" })).toBe(false)
    end)

    it("deepCopy makes independent copies that keep shared references and cycles", function()
        local shared = { n = 1 }
        local original: any = { a = shared, b = shared, list = { 1, 2, { 3 } } }
        original.self = original
        local copy = Utils.deepCopy(original)
        expect(copy).never.toBe(original)
        expect(copy.self).toBe(copy)
        expect(copy.a).toBe(copy.b)
        expect(copy.a).never.toBe(shared)
        expect(copy.list[3]).toEqual({ 3 })
        copy.list[3][1] = 99
        copy.a.n = 2
        expect(original.list[3][1]).toBe(3)
        expect(shared.n).toBe(1)
        expect(Utils.deepCopy(5)).toBe(5)
        expect(Utils.deepCopy(nil)).toBeNil()
    end)

    it("deepCopy keeps objects working and only clones Instances when asked", function()
        local Class = {}
        Class.__index = Class
        function Class.get(self: any)
            return self.value
        end
        local folder = Instance.new("Folder")
        folder.Name = "Thing"
        local obj = setmetatable({ value = 7, inst = folder }, Class)

        local copy = Utils.deepCopy(obj) :: any
        expect(copy:get()).toBe(7)
        expect(copy.inst).toBe(folder)

        local cloned = Utils.deepCopy(obj, true) :: any
        expect(cloned.inst).never.toBe(folder)
        expect(cloned.inst.Name).toBe("Thing")
    end)

    it("truncateAfterMaxDepth copies when deep enough and replaces past the limit", function()
        local t = { a = 1, b = { c = { d = 2 } } }
        local copy = Utils.truncateAfterMaxDepth(t, 10)
        expect(copy).toEqual(t)
        expect(copy.b).never.toBe(t.b)
        expect(Utils.truncateAfterMaxDepth(t, -1)).toBe("<exceeded maximum depth>")
        expect(Utils.truncateAfterMaxDepth("x", 0)).toBe("x")
        expect(Utils.truncateAfterMaxDepth(t, 2).b.c).toEqual({ d = "<exceeded maximum depth>" })
    end)
end)

describe("compare", function()
    it("orders numbers and strings", function()
        expect(Utils.compare(5, 10)).toBe(-1)
        expect(Utils.compare(10, 10)).toBe(0)
        expect(Utils.compare(15, 10)).toBe(1)
        expect(Utils.compare(-3, -2)).toBe(-1)
        expect(Utils.compare("apple", "banana")).toBe(-1)
        expect(Utils.compare("b", "a")).toBe(1)
    end)

    it("compares arrays element by element like tuples", function()
        expect(Utils.compare({ "a", "y" }, { "a", "z" })).toBe(-1)
        expect(Utils.compare({ "a", "b" }, { "a", "b" })).toBe(0)
        expect(Utils.compare({ "a", "z" }, { "a", "y" })).toBe(1)
        expect(Utils.compare({ "a", "z" }, { "b", "y" })).toBe(-1)
        expect(Utils.compare({ 1, { 2, 3 } }, { 1, { 2, 4 } })).toBe(-1)
    end)

    it("orders a tuple that is a prefix of another first, from either side", function()
        expect(Utils.compare({ 1 }, { 1, 2 })).toBe(-1)
        expect(Utils.compare({ 1, 2 }, { 1 })).toBe(1)
        expect(Utils.compare({}, { 1 })).toBe(-1)
        expect(Utils.compare({ 1 }, {})).toBe(1)
        expect(Utils.compare({ 2 }, { 1, 5 })).toBe(1)
        expect(Utils.compare({ 1, { 2 } }, { 1, { 2, 0 } })).toBe(-1)
    end)

    it("refuses tables with keys outside the array part, since records have no order", function()
        local refused = "compare can only order arrays"
        expect(function()
            Utils.compare({ kind = "a" }, { kind = "b" })
        end).toThrow(refused)
        expect(function()
            Utils.compare({ 1, 2 }, { 1, 2, n = 2 })
        end).toThrow(refused)
        expect(function()
            Utils.compare({ 1, { size = 1 } }, { 1, { size = 2 } })
        end).toThrow(refused)
        expect(function()
            Utils.sort({ "x", "y" }, function(v: string): any
                return { name = v }
            end)
        end).toThrow(refused)
        local holey: { any } = { 0, nil, "title" }
        expect(Utils.compare(holey, { 0, nil, "z" } :: { any })).toBe(-1)
    end)

    it("orders mismatched types by type name when the left type name is greater", function()
        expect(Utils.compare("a", 1)).toBe(1)
        expect(Utils.compare({}, 1)).toBe(1)
    end)

    it("orders nil after every other value from either side", function()
        expect(Utils.compare(nil, 5)).toBe(1)
        expect(Utils.compare(5, nil)).toBe(-1)
        expect(Utils.compare(nil, "a")).toBe(1)
        expect(Utils.compare("a", nil)).toBe(-1)
        expect(Utils.compare(nil, nil)).toBe(0)
    end)

    it("orders mismatched types by type name from either side", function()
        expect(Utils.compare(1, "a")).toBe(-1)
        expect(Utils.compare(1, {})).toBe(-1)
        expect(Utils.compare(true, 1)).toBe(-1)
        expect(Utils.compare(1, true)).toBe(1)
        expect(Utils.compare(Vector3.zero, CFrame.identity)).toBe(1)
        expect(Utils.compare(CFrame.identity, Vector3.zero)).toBe(-1)
        expect(Utils.compare(Vector3.zero, 1)).toBe(1)
        expect(Utils.compare(1, Vector3.zero)).toBe(-1)
        expect(Utils.compare("a", Vector3.zero)).toBe(-1)
    end)

    it("orders false before true", function()
        expect(Utils.compare(false, true)).toBe(-1)
        expect(Utils.compare(true, false)).toBe(1)
        expect(Utils.compare(true, true)).toBe(0)
        expect(Utils.map(Utils.sort({ { k = true }, { k = false }, { k = true } }, "k" :: any), "k" :: any)).toEqual({
            false,
            true,
            true,
        })
    end)
end)

describe("sorting and searching", function()
    it("sort copies, isort sorts in place, both ascending unless told otherwise", function()
        local t = { 3, -1, 2, 10, 0 }
        expect(Utils.sort(t)).toEqual({ -1, 0, 2, 3, 10 })
        expect(t).toEqual({ 3, -1, 2, 10, 0 })
        expect(Utils.sort(t, nil, true)).toEqual({ 10, 3, 2, 0, -1 })
        expect(Utils.sort(t, abs)).toEqual({ 0, -1, 2, 3, 10 })
        expect(Utils.isort(t)).toBe(t)
        expect(t).toEqual({ -1, 0, 2, 3, 10 })
        expect(Utils.sort({})).toEqual({})
    end)

    it("sorts records by field or by tuple keys with tiebreakers", function()
        local people = {
            { name = "cy", team = 2 },
            { name = "al", team = 1 },
            { name = "bo", team = 2 },
            { name = "di", team = 1 },
        }
        expect(Utils.map(Utils.sort(people, "name" :: any), "name" :: any)).toEqual({ "al", "bo", "cy", "di" })
        local byTeam = Utils.sort(people, function(p: { name: string, team: number })
            return { p.team, p.name }
        end)
        expect(Utils.map(byTeam, "name" :: any)).toEqual({ "al", "di", "bo", "cy" })
        local desc = Utils.sort(people, function(p: { name: string, team: number })
            return { p.team, p.name }
        end, true)
        expect(Utils.map(desc, "name" :: any)).toEqual({ "cy", "bo", "di", "al" })
    end)

    it("sorts values whose key is nil last", function()
        local function skipMultiplesOfThree(v: number): number?
            if v % 3 == 0 then
                return nil
            end
            return v
        end
        local out = Utils.sort({ 5, 4, 3, 2, 1, 0, 9, 8, 7, 6 }, skipMultiplesOfThree)
        expect(table.move(out, 1, 6, 1, {})).toEqual({ 1, 2, 4, 5, 7, 8 })
        expect(sorted(table.move(out, 7, 10, 1, {}))).toEqual({ 0, 3, 6, 9 })
    end)

    it("sort agrees with table.sort on every short sequence and on long sequences with duplicates", function()
        local lists: { { number } } = {
            {},
            { 5 },
            { -20, 20 },
            { 20, -20 },
            table.create(30, 7),
            { 3, -3, 3, -3, 3, -3, 0, 0 },
            { -20, -20, -19, 0, 0, 0, 19, 20, 20 },
            { 20, 20, 19, 0, 0, 0, -19, -20, -20 },
        }
        local ascending, descending = {}, {}
        for v = -20, 20 do
            table.insert(ascending, v)
            table.insert(descending, -v)
        end
        table.insert(lists, ascending)
        table.insert(lists, descending)
        for n = 0, 30 do
            for _, step in { 7, 11, 13, 17 } do
                local scrambled, sawtooth = {}, {}
                for i = 1, n do
                    scrambled[i] = (i * step + n) % 41 - 20
                    sawtooth[i] = (i * step) % 9 - 4
                end
                table.insert(lists, scrambled)
                table.insert(lists, sawtooth)
            end
        end
        for _, t in lists do
            expect(Utils.sort(t)).toEqual(sorted(t))
        end

        local mismatches: { string } = {}
        local function check(t: { number })
            local actual, expected = Utils.sort(t), sorted(t)
            for i = 1, math.max(#actual, #expected) do
                if actual[i] ~= expected[i] then
                    table.insert(mismatches, table.concat(t, ","))
                    return
                end
            end
        end
        eachSequence(5, -2, 2, false, check)
        eachSequence(7, -1, 1, false, check)
        expect(mismatches).toEqual({})
    end)

    it("bisects like Python, 1-based", function()
        local t = { 10, 11, 12, 14, 15 }
        expect(Utils.bisect_right(t, 13)).toBe(4)
        expect(Utils.bisect_left(t, 13)).toBe(4)
        expect(Utils.bisect).toBe(Utils.bisect_right)

        local dupes = { 1, 2, 2, 2, 3 }
        expect(Utils.bisect_right(dupes, 2)).toBe(5)
        expect(Utils.bisect_left(dupes, 2)).toBe(2)
        expect(Utils.bisect_left(dupes, 0)).toBe(1)
        expect(Utils.bisect_right(dupes, 9)).toBe(6)
        expect(Utils.bisect_right({}, 5)).toBe(1)
        expect(Utils.bisect_left({}, 5)).toBe(1)
        expect(Utils.bisect_left(dupes, 2, nil, 3)).toBe(3)
        expect(Utils.bisect_right(dupes, 2, nil, 1, 3)).toBe(4)
        expect(Utils.bisect_left({ { k = 1 }, { k = 5 } }, 3, "k" :: any)).toBe(2)
    end)

    it("insort places ties right or left and keeps arrays sorted in every insertion order", function()
        local a, b, c = { k = 1 }, { k = 2, id = "old" }, { k = 3 }
        local t = { a, b, c }
        local new = { k = 2, id = "new" }
        expect(Utils.insort_right(t, new, "k" :: any)).toBe(3)
        expect(t[3]).toBe(new)
        local t2 = { a, b, c }
        expect(Utils.insort_left(t2, new, "k" :: any)).toBe(2)
        expect(t2[2]).toBe(new)
        expect(Utils.insort).toBe(Utils.insort_right)

        local orders: { { number } } = { {}, {}, {} }
        for v = -50, 50 do
            table.insert(orders[1], v)
            table.insert(orders[1], v)
            table.insert(orders[2], -v)
            table.insert(orders[2], -v)
        end
        for i = 0, 100 do
            orders[3][i + 1] = (i * 37) % 101 - 50
            orders[3][i + 102] = (i * 53) % 101 - 50
        end
        for _, order in orders do
            for side = 1, 3 do
                local values: { number } = {}
                for n, v in order do
                    local left = side == 1 or (side == 3 and n % 2 == 0)
                    local expected = if left then Utils.bisect_left(values, v) else Utils.bisect_right(values, v)
                    local i = if left then Utils.insort_left(values, v) else Utils.insort_right(values, v)
                    expect(i).toBe(expected)
                    expect(values[i]).toBe(v)
                end
                expect(#values).toBe(202)
                expect(isSorted(values)).toBe(true)
                expect(values).toEqual(sorted(order))
            end
        end
    end)

    it("insort_or_replace replaces an entry with the same key and inserts otherwise", function()
        local t = { { id = 1, v = "a" }, { id = 3, v = "c" } }
        expect(Utils.insort_or_replace(t, { id = 3, v = "C" }, "id" :: any)).toBe(2)
        expect(Utils.map(t, "v" :: any)).toEqual({ "a", "C" })
        expect(Utils.insort_or_replace(t, { id = 2, v = "b" }, "id" :: any)).toBe(2)
        expect(Utils.insort_or_replace(t, { id = 9, v = "z" }, "id" :: any)).toBe(4)
        expect(Utils.insort_or_replace(t, { id = 0, v = "0" }, "id" :: any)).toBe(1)
        expect(Utils.map(t, "v" :: any)).toEqual({ "0", "a", "b", "C", "z" })
        local empty = {}
        expect(Utils.insort_or_replace(empty, 5)).toBe(1)
        expect(empty).toEqual({ 5 })
    end)

    it("exponential searches match bisect whenever their precondition holds, on every small sorted array", function()
        local checked = 0
        local mismatches: { string } = {}
        local function check(t: { number }, lo: number, hi: number)
            for value = lo - 1, hi + 1 do
                local left, right = Utils.bisect_left(t, value), Utils.bisect_right(t, value)
                for start = 1, #t + 1 do
                    if left >= start then
                        local got = Utils.exponential_search_right(t, value, nil, start)
                        if got ~= left then
                            table.insert(mismatches, `right [{table.concat(t, ",")}] {value} @{start}: {got}`)
                        end
                        checked += 1
                    end
                end
                for start = 0, #t + 1 do
                    if right <= start + 1 then
                        local got = Utils.exponential_search_left(t, value, nil, start)
                        if got ~= right then
                            table.insert(mismatches, `left [{table.concat(t, ",")}] {value} @{start}: {got}`)
                        end
                        checked += 1
                    end
                end
            end
        end
        eachSequence(8, 1, 6, true, function(t)
            check(t, 1, 6)
        end)
        eachSequence(14, 1, 3, true, function(t)
            check(t, 1, 3)
        end)
        for n = 9, 14 do
            for k = 0, 5 do
                local longRun, spread = {}, {}
                for v = 1, 6 do
                    for _ = 1, if v == k + 1 then n - 5 else 1 do
                        table.insert(longRun, v)
                    end
                end
                for i = 1, n do
                    spread[i] = math.min(6, 1 + (i - 1 + k) * 6 // n)
                end
                check(longRun, 1, 6)
                check(spread, 1, 6)
            end
        end
        expect(mismatches).toEqual({})
        expect(checked).toBeGreaterThan(100000)
    end, 30)
end)

describe("numbers", function()
    it("lerps and unlerps, clamping to the range in either direction", function()
        expect(Utils.lerp(0, 20, 0.1)).toBeCloseTo(2)
        expect(Utils.lerp(0, 20, 1.5)).toBe(30)
        expect(Utils.lerp(0, 20, 1.5, true)).toBe(20)
        expect(Utils.lerp(10, 0, 1.5, true)).toBe(0)
        expect(Utils.lerp(10, 0, -1, true)).toBe(10)
        expect(Utils.unlerp(10, 20, 12)).toBeCloseTo(0.2)
        expect(Utils.unlerp(10, 20, 25)).toBe(1.5)
        expect(Utils.unlerp(10, 20, 25, true)).toBe(1)
        expect(Utils.unlerp(20, 10, 25, true)).toBe(0)
        for _, f in { -0.5, 0, 0.3, 1, 2 } do
            expect(Utils.unlerp(-4, 6, Utils.lerp(-4, 6, f))).toBeCloseTo(f)
        end
    end)
end)

describe("repr and serialization", function()
    it("represents primitives", function()
        expect(Utils.repr("hi")).toBe("'hi'")
        expect(Utils.repr(5)).toBe("5")
        expect(Utils.repr(-3)).toBe("-3")
        expect(Utils.repr(2.5)).toBe("2.5")
        expect(Utils.repr(1 / 3)).toBe("0.333333")
        expect(Utils.repr(2 ^ 53)).toBe("9007199254740992")
        expect(Utils.repr(math.huge)).toBe("inf")
        expect(Utils.repr(nil)).toBe("nil")
        expect(Utils.repr(false)).toBe("false")
        expect(Utils.repr(Enum.Material.Wood)).toBe("Enum.Material.Wood")
        local folder = Instance.new("Folder")
        folder.Name = "Thing"
        expect(Utils.repr(folder)).toBe("<Instance.Folder> Thing")
        expect(Utils.startsWith(Utils.repr(print), "<Unrepresentable type `function`>")).toBe(true)
    end)

    it("represents integers too large for 64 bits without overflowing", function()
        expect(Utils.repr(1e300)).toBe("1e+300")
        expect(Utils.repr(-1e300)).toBe("-1e+300")
        expect(Utils.repr(2 ^ 63)).toBe("9223372036854776000")
        expect(Utils.repr(-2 ^ 63)).toBe("-9223372036854775808")
        expect(Utils.repr(2 ^ 63 - 1024)).toBe("9223372036854774784")
    end)

    it("represents Enum types by name", function()
        expect(Utils.repr(Enum.Material)).toBe("Enum.Material")
        local HttpService = game:GetService("HttpService")
        expect(HttpService:JSONDecode(Utils.safeJSONEncode({ Enum.Material }))).toEqual({ "Enum.Material" })
    end)

    it("represents flat tables inline or indented", function()
        expect(Utils.repr({ "a", 2 }, nil, nil, false)).toBe("{ [1] = 'a', [2] = 2 }")
        expect(Utils.repr({ "a" })).toBe("{\n  [1] = 'a',\n}")
        expect(Utils.repr({})).toBe("{}")
    end)

    it("indents nested tables at every level with the given indent string", function()
        expect(Utils.repr({ { { 1 } } })).toBe("{\n  [1] = {\n    [1] = {\n      [1] = 1,\n    },\n  },\n}")
        expect(Utils.repr({ 1 }, nil, nil, "\t")).toBe("{\n\t[1] = 1,\n}")
        expect(Utils.repr({ { 1 } }, nil, nil, "\t")).toBe("{\n\t[1] = {\n\t\t[1] = 1,\n\t},\n}")
        expect(Utils.repr({ { 1 } }, nil, nil, "% ")).toBe("{\n% [1] = {\n% % [1] = 1,\n% },\n}")
    end)

    it("limits depth and verbosity and detects cycles", function()
        local long = {}
        for i = 1, 20 do
            long[i] = i
        end
        expect(Utils.repr(long, nil, 3, false)).toBe("{ [1] = 1, [2] = 2, [3] = 3, ... }")
        expect(Utils.repr({ 1, 2, 3, 4, 5 }, nil, 3)).toBe("{\n  [1] = 1,\n  [2] = 2,\n  [3] = 3,\n  ...,\n}")
        expect(Utils.repr({ { { 1 } } }, 2, nil, false)).toContain("<table depth exceeded>")
        local cyclic: any = { 1 }
        cyclic.self = cyclic
        expect(Utils.repr(cyclic, nil, nil, false)).toContain("<cyclic table detected>")
        local shared = { 7 }
        local twice = Utils.repr({ shared, shared })
        expect(twice).never.toContain("cyclic")
        expect(select(2, twice:gsub("%[1%] = 7", ""))).toBe(2)
    end)

    it("makeSerializable keeps arrays, stringifies non-string keys and odd values", function()
        local folder = Instance.new("Folder")
        folder.Name = "Thing"
        expect(Utils.makeSerializable({ "hi", true, folder, Enum.Material.Wood, { "sub", value = 123 } })).toEqual({
            "hi",
            true,
            "<Instance.Folder> Thing",
            "Enum.Material.Wood",
            { ["1"] = "sub", value = 123 },
        })
        expect(Utils.makeSerializable({ [true] = 1, [1.5] = 2, x = 3 })).toEqual({ ["true"] = 1, ["1.5"] = 2, x = 3 })
        expect(Utils.makeSerializable(5)).toEqual({ data = 5 })
        expect(Utils.makeSerializable("s")).toEqual({ data = "s" })
        local out = Utils.makeSerializable({ f = print }) :: any
        expect(Utils.startsWith(out.f, "<Unrepresentable type `function`>")).toBe(true)
    end)

    it("makeSerializable keeps every entry when stringified keys collide", function()
        expect(Utils.makeSerializable({ [1] = "int", ["1"] = "str" })).toEqual({ ["1"] = "str", ["1 (2)"] = "int" })
        expect(Utils.makeSerializable({ [true] = 1, ["true"] = 2, ["true (2)"] = 3 })).toEqual({
            ["true"] = 2,
            ["true (2)"] = 3,
            ["true (3)"] = 1,
        })
        local out = Utils.makeSerializable({ [{}] = 1, [{}] = 2 }) :: { [string]: number }
        expect(sorted(Utils.keys(out))).toEqual({ "{}", "{} (2)" })
        expect(sorted(Utils.values(out))).toEqual({ 1, 2 })
    end)

    it("makeSerializable copies, breaks cycles and still serializes shared tables twice", function()
        local inner = { 1, 2 }
        local cyclic: any = { a = inner, b = inner }
        cyclic.self = cyclic
        local out = Utils.makeSerializable(cyclic) :: any
        expect(out.a).toEqual({ 1, 2 })
        expect(out.a).never.toBe(inner)
        expect(out.b).toEqual({ 1, 2 })
        expect(Utils.startsWith(out.self, "<cyclic table detected>")).toBe(true)
    end)

    it("safeJSONEncode produces JSON that decodes back to the serializable copy", function()
        local HttpService = game:GetService("HttpService")
        local data: any = { "hi", false, { "sub", value = 123 }, { n = -1.5 } }
        data[3].loop = data
        local decoded = HttpService:JSONDecode(Utils.safeJSONEncode(data))
        expect(decoded[1]).toBe("hi")
        expect(decoded[2]).toBe(false)
        expect(decoded[3]["1"]).toBe("sub")
        expect(decoded[3].value).toBe(123)
        expect(Utils.startsWith(decoded[3].loop, "<cyclic table detected>")).toBe(true)
        expect(decoded[4]).toEqual({ n = -1.5 })
        expect(HttpService:JSONDecode(Utils.safeJSONEncode(print)).data).toContain("function")
    end)
end)

describe("errors and control flow", function()
    it("packedXPCall packs results or returns the handled error", function()
        local ok, results = Utils.packedXPCall(function(a: number, b: number)
            return a + b, "x"
        end, tostring, 2, 3)
        expect(ok).toBe(true)
        expect({ (results :: any)[1], (results :: any)[2] }).toEqual({ 5, "x" })
        local failed, handled = Utils.packedXPCall(error, function(e: any)
            return "handled: " .. tostring(e)
        end, "boom", 0)
        expect(failed).toBe(false)
        expect(handled).toBe("handled: boom")
    end)

    it("try runs only the matching callbacks and returns results", function()
        local log = {}
        local r = Utils.try(function(x: number)
            return nil, x * 2
        end, 21)
            :catch(function()
                table.insert(log, "catch")
            end)
            :proceed(function(a, b)
                table.insert(log, `proceed {a} {b}`)
            end)
            :after(function(err)
                table.insert(log, `after {err}`)
            end)
        expect(log).toEqual({ "proceed nil 42", "after nil" })
        expect(select("#", r:result())).toBe(3)
        expect({ r:result() }).toEqual({ true, nil, 42 })
        expect({ r:raise():result() }).toEqual({ nil, 42 })
    end)

    it("try captures errors with a traceback and raise rethrows them", function()
        local log = {}
        local r = Utils.try(function()
            error("kaboom")
        end)
            :catch(function(err)
                table.insert(log, err)
            end)
            :proceed(function()
                table.insert(log, "proceed")
            end)
            :after(function(err)
                table.insert(log, err)
            end)
        expect(r.success).toBe(false)
        expect(#log).toBe(2)
        expect(log[1]).toContain("kaboom")
        expect(log[2]).toBe(log[1])
        local ok, tb = r:result()
        expect(ok).toBe(false)
        expect(tb).toContain("kaboom")
        expect(function()
            r:raise()
        end).toThrow("The following error occurred during a KDKit.Utils.try call.")
        expect(function()
            r:raise()
        end).toThrow("kaboom")
        expect(Utils.try(error, {}).traceback).toBeA("string")
    end)

    it("try keeps errors thrown as non-string values in the traceback", function()
        local r = Utils.try(function()
            error({ code = 1 })
        end)
        expect(r.success).toBe(false)
        expect(r.traceback).toContain("['code'] = 1")
        expect(r.traceback).never.toContain("error in error handling")
        expect(function()
            r:raise()
        end).toThrow("['code'] = 1")
        expect(Utils.try(error, 42).traceback).toContain("42")
    end)

    it("ensure always runs the callback before returning or rethrowing", function()
        local calls = {}
        local a, b = Utils.ensure(function(failed, tb)
            table.insert(calls, { failed, tb })
        end, function(x: number)
            return x, x + 1
        end, 1)
        expect({ a, b }).toEqual({ 1, 2 })
        expect(calls).toEqual({ { false } })

        local ranBeforeRaise = false
        expect(function()
            Utils.ensure(function(failed, tb)
                ranBeforeRaise = failed and (tb :: string):find("nope", 1, true) ~= nil
            end, error, "nope")
        end).toThrow("nope")
        expect(ranBeforeRaise).toBe(true)
    end)

    it("aggregateErrors runs every aggregated call before reporting all failures", function()
        expect({
            Utils.aggregateErrors(function(aggregate, x: number)
                return select(
                    2,
                    aggregate(function()
                        return x * 2
                    end)
                ),
                    "done"
            end, 4),
        }).toEqual({ 8, "done" })

        local ran = 0
        local ok, err = pcall(Utils.aggregateErrors, function(aggregate)
            for i = 1, 3 do
                aggregate(function()
                    ran += 1
                    if i ~= 2 then
                        error(`failure {i}`)
                    end
                end)
            end
            error("outside")
        end)
        expect(ok).toBe(false)
        expect(ran).toBe(3)
        expect(err).toContain("The following 3 error(s)")
        expect(err).toContain("failure 1")
        expect(err).toContain("failure 3")
        expect(err).never.toContain("failure 2")
        expect(err).toContain("outside of a call to `aggregate`")
    end)

    it("gather runs tasks concurrently, waits for all and keeps results in queue order", function()
        local secondFinished = false
        local results = Utils.gather(function(queue, prefix: string)
            queue(function()
                for _ = 1, 100 do
                    if secondFinished then
                        task.wait()
                        return prefix .. "first"
                    end
                    task.wait()
                end
                error("tasks did not run concurrently")
            end)
            queue(function()
                task.wait()
                secondFinished = true
                return prefix .. "second"
            end)
            queue(function()
                error("third failed")
            end)
        end, "p-")
        expect(#results).toBe(3)
        expect({ results[1]:result() }).toEqual({ true, "p-first" })
        expect({ results[2]:result() }).toEqual({ true, "p-second" })
        expect(results[3].success).toBe(false)
        expect(results[3].traceback).toContain("third failed")
        expect(Utils.gather(function() end)).toEqual({})
    end)

    describe("retry", function()
        local globals = getfenv(Utils.retry)
        local realTask = globals.task
        local waits: { number }
        spec.beforeEach(function()
            waits = {}
            globals.task = setmetatable({
                wait = function(d: number)
                    table.insert(waits, d)
                    return d
                end,
            }, { __index = realTask })
        end)
        spec.afterEach(function()
            globals.task = realTask
        end)

        it("returns the first success and backs off exponentially between failures", function()
            local attempts = 0
            local a, b = Utils.retry(6, function()
                attempts += 1
                if attempts < 5 then
                    error("flaky")
                end
                return "ok", attempts
            end, 0.5)
            expect({ a, b }).toEqual({ "ok", 5 })
            expect(waits).toEqual({ 0.5, 1, 2, 4 })
        end)

        it("uses the given backoff rate and lets the last failure propagate", function()
            local attempts = 0
            expect(function()
                Utils.retry(3, function()
                    attempts += 1
                    error(`attempt {attempts}`)
                end, 1, nil, 3)
            end).toThrow("attempt 3")
            expect(attempts).toBe(3)
            expect(waits).toEqual({ 1, 3 })
        end)

        it("caps the backoff at the given maximum wait", function()
            expect(function()
                Utils.retry(6, function()
                    error("down")
                end, 1, 3)
            end).toThrow("down")
            expect(waits).toEqual({ 1, 2, 3, 3, 3 })
        end)

        it("caps the backoff at 2^6 times the first wait by default", function()
            expect(function()
                Utils.retry(10, function()
                    error("down")
                end, 1)
            end).toThrow("down")
            expect(waits).toEqual({ 1, 2, 4, 8, 16, 32, 64, 64, 64 })
        end)

        it("calls once without waiting when only one attempt is allowed", function()
            expect(Utils.retry(1, function()
                return 7
            end)).toBe(7)
            expect(waits).toEqual({})
        end)
    end)
end)

describe("geometry", function()
    it("getAABB bounds translated and rotated boxes", function()
        local function check(size: Vector3, cf: CFrame, min: Vector3, max: Vector3)
            local lo, hi = Utils.getAABB(size, cf)
            expect((lo - min).Magnitude).toBeLessThan(1e-5)
            expect((hi - max).Magnitude).toBeLessThan(1e-5)
        end
        check(Vector3.new(2, 4, 6), CFrame.new(), Vector3.new(-1, -2, -3), Vector3.new(1, 2, 3))
        check(Vector3.new(2, 4, 6), CFrame.new(10, 0, -5), Vector3.new(9, -2, -8), Vector3.new(11, 2, -2))
        check(Vector3.new(2, 4, 6), CFrame.Angles(0, math.pi / 2, 0), Vector3.new(-3, -2, -1), Vector3.new(3, 2, 1))
        local r = math.sqrt(2)
        check(Vector3.new(2, 2, 2), CFrame.Angles(0, math.pi / 4, 0), Vector3.new(-r, -1, -r), Vector3.new(r, 1, r))
    end)

    it("partTouchesPoint tests points against a rotated box, surface included", function()
        local part = Instance.new("Part")
        part.Size = Vector3.new(4, 2, 2)
        part.CFrame = CFrame.new(0, 10, 0) * CFrame.Angles(0, 0, math.pi / 2)
        expect(Utils.partTouchesPoint(part, Vector3.new(0, 10, 0))).toBe(true)
        expect(Utils.partTouchesPoint(part, Vector3.new(0, 11.9, 0))).toBe(true)
        expect(Utils.partTouchesPoint(part, Vector3.new(0, 12.1, 0))).toBe(false)
        expect(Utils.partTouchesPoint(part, Vector3.new(1.5, 10, 0))).toBe(false)
        expect(Utils.partTouchesPoint(part, Vector3.new(0.9, 10, 0.9))).toBe(true)

        part.CFrame = CFrame.new(0, 10, 0)
        expect(Utils.partTouchesPoint(part, Vector3.new(2, 11, -1))).toBe(true)
        expect(Utils.partTouchesPoint(part, Vector3.new(-2, 9, 1))).toBe(true)
        expect(Utils.partTouchesPoint(part, Vector3.new(2.001, 10, 0))).toBe(false)
    end)

    it("resolveNormalId maps world normals to the part's faces", function()
        local part = Instance.new("Part")
        local function face(normal: Vector3): string
            return tostring(Utils.resolveNormalId(part, normal.Unit))
        end
        expect(face(Vector3.new(0, 1, 0))).toBe("Enum.NormalId.Top")
        expect(face(Vector3.new(0, -1, 0))).toBe("Enum.NormalId.Bottom")
        expect(face(Vector3.new(1, 0.2, 0))).toBe("Enum.NormalId.Right")
        expect(face(Vector3.new(0, 0, -1))).toBe("Enum.NormalId.Front")
        expect(face(Vector3.new(0, 0, 1))).toBe("Enum.NormalId.Back")
        part.CFrame = CFrame.Angles(0, 0, math.pi / 2)
        expect(face(Vector3.new(0, 1, 0))).toBe("Enum.NormalId.Right")
        expect(face(Vector3.new(1, 0, 0))).toBe("Enum.NormalId.Bottom")
        expect(face(Vector3.new(-1, 0, 0))).toBe("Enum.NormalId.Top")
    end)
end)
