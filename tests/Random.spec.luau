local spec = require("@testing/spec")

local KDRandom = require("@KDKit/Random")

local describe, it, expect = spec.describe, spec.it, spec.expect

local function seeded(seed: number, f: () -> ())
    KDRandom.withSeed(seed, f)
end

-- Runs f with an rng that returns the given unit fractions (scaled to the requested range) and integers in order.
local function scripted<R...>(units: { number }, integers: { number }, f: () -> R...): R...
    local u, i = 0, 0
    local rng = {
        NextNumber = function(_, min: number?, max: number?): number
            u += 1
            local unit = assert(units[u], "scripted rng ran out of numbers")
            local lo, hi = min or 0, max or 1
            return lo + unit * (hi - lo)
        end,
        NextInteger = function(_, min: number, max: number): number
            i += 1
            local v = assert(integers[i], "scripted rng ran out of integers")
            assert(v >= min and v <= max, `scripted integer {v} is outside [{min}, {max}]`)
            return v
        end,
    }
    local function finish(...: R...): R...
        expect(u).toBe(#units)
        expect(i).toBe(#integers)
        return ...
    end
    return finish(KDRandom.withRNG(rng :: any, f))
end

local function requestedBounds(f: () -> ()): { { any } }
    local bounds = {}
    local recorder = {
        NextInteger = function(_, min: number, max: number): number
            table.insert(bounds, { "integer", min, max })
            return min
        end,
        NextNumber = function(_, min: number, max: number): number
            table.insert(bounds, { "number", min, max })
            return min
        end,
    }
    KDRandom.withRNG(recorder :: any, f)
    return bounds
end

local function midpoints(n: number): { number }
    local out = table.create(n) :: { number }
    for k = 0, n - 1 do
        out[k + 1] = (k + 0.5) / n
    end
    return out
end

local function count<T>(n: number, draw: () -> T): { [T]: number }
    local counts: { [T]: number } = {}
    for _ = 1, n do
        local v = draw()
        counts[v] = (counts[v] or 0) + 1
    end
    return counts
end

local function sorted<T>(t: { T }): { T }
    local copy = table.clone(t)
    table.sort(copy :: any)
    return copy
end

local function isInteger(x: number): boolean
    return x % 1 == 0
end

describe("withSeed / withRNG", function()
    it("repeats the same sequence for the same seed", function()
        local function draw()
            local out = {}
            for _ = 1, 20 do
                table.insert(out, KDRandom.number())
                table.insert(out, KDRandom.integer(1, 1000))
            end
            table.insert(out, KDRandom.uuid(16))
            return out
        end
        local a = KDRandom.withSeed(1234, draw)
        local b = KDRandom.withSeed(1234, draw)
        expect(a).toEqual(b)
    end)

    it("passes arguments through and returns every result", function()
        local sum, tag = KDRandom.withSeed(1, function(x: number, y: number)
            return x + y, "done"
        end, 2, 3)
        expect(sum).toBe(5)
        expect(tag).toBe("done")
        expect(KDRandom.lastSeed).toBe(1)
    end)

    it("uses the given rng and restores the previous one", function()
        local before = KDRandom.rng
        local rng = Random.new(7)
        local inside = KDRandom.withRNG(rng, function()
            return KDRandom.rng
        end)
        expect(inside).toBe(rng)
        expect(KDRandom.rng).toBe(before)
    end)

    it("restores the previous rng when the callback errors", function()
        local before = KDRandom.rng
        expect(function()
            KDRandom.withSeed(5, function()
                error("boom")
            end)
        end).toThrow("boom")
        expect(KDRandom.rng).toBe(before)
    end)

    it("restores each level when nested", function()
        local before = KDRandom.rng
        local outer = Random.new(1)
        local inner = Random.new(2)
        local seen = {}
        KDRandom.withRNG(outer, function()
            table.insert(seen, KDRandom.rng)
            pcall(KDRandom.withRNG, inner, function()
                table.insert(seen, KDRandom.rng)
                error("inner failure")
            end)
            table.insert(seen, KDRandom.rng)
        end)
        expect(seen).toEqual({ outer, inner, outer })
        expect(KDRandom.rng).toBe(before)
    end)

    it("does not disturb the outer sequence by nesting", function()
        local plain = KDRandom.withSeed(99, function()
            return { KDRandom.number(), KDRandom.number() }
        end)
        local nested = KDRandom.withSeed(99, function()
            local first = KDRandom.number()
            KDRandom.withSeed(3, function()
                for _ = 1, 10 do
                    KDRandom.number()
                end
            end)
            return { first, KDRandom.number() }
        end)
        expect(nested).toEqual(plain)
    end)
end)

describe("integer / number", function()
    it("passes inclusive bounds, defaults and NumberRanges to the rng", function()
        expect(requestedBounds(function()
            KDRandom.integer(3, 7)
            KDRandom.integer()
            KDRandom.integer(NumberRange.new(-2, 2))
            KDRandom.number(-3, 5)
            KDRandom.number()
            KDRandom.number(NumberRange.new(10, 11))
        end)).toEqual({
            { "integer", 3, 7 },
            { "integer", 0, 1 },
            { "integer", -2, 2 },
            { "number", -3, 5 },
            { "number", 0, 1 },
            { "number", 10, 11 },
        })
    end)

    it("draws integers from the inclusive range", function()
        seeded(11, function()
            for _ = 1, 3000 do
                local v = KDRandom.integer(3, 7)
                expect(v >= 3 and v <= 7 and isInteger(v)).toBe(true)
            end
            expect(KDRandom.integer(4, 4)).toBe(4)
        end)
    end)

    it("defaults to 0..1 and accepts a NumberRange", function()
        seeded(12, function()
            for _ = 1, 500 do
                local v = KDRandom.integer()
                expect(v == 0 or v == 1).toBe(true)
                local ranged = KDRandom.integer(NumberRange.new(-2, 2))
                expect(ranged >= -2 and ranged <= 2 and isInteger(ranged)).toBe(true)
            end
        end)
    end)

    it("draws numbers inside the range", function()
        seeded(13, function()
            for _ = 1, 4000 do
                local x = KDRandom.number(-3, 5)
                expect(x >= -3 and x <= 5).toBe(true)
            end
            for _ = 1, 500 do
                local unit = KDRandom.number()
                expect(unit >= 0 and unit <= 1).toBe(true)
                local ranged = KDRandom.number(NumberRange.new(10, 11))
                expect(ranged >= 10 and ranged <= 11).toBe(true)
            end
        end)
    end)
end)

describe("choices", function()
    it("asks the rng for exactly the full index and weight ranges", function()
        expect(requestedBounds(function()
            KDRandom.linearChoice({ "a", "b", "c", "d" })
            KDRandom.iLinearChoice({ "a", "b", "c" })
            KDRandom.choices({ a = 1, b = 2, c = 3, d = 4 }, 2)
            KDRandom.enum(Enum.NormalId)
            KDRandom.shuffle({ 1, 2, 3, 4, 5 })
            KDRandom.weightedChoice({ never = 0, rare = 1, common = 3 })
            KDRandom.bakeWeightedChooser({ a = 1, b = 1, c = 2 })()
        end)).toEqual({
            { "integer", 1, 4 },
            { "integer", 1, 3 },
            { "integer", 1, 4 },
            { "integer", 1, 3 },
            { "integer", 1, #Enum.NormalId:GetEnumItems() },
            { "integer", 1, 5 },
            { "integer", 1, 4 },
            { "integer", 1, 3 },
            { "integer", 1, 2 },
            { "number", 0, 4 },
            { "number", 0, 4 },
        })
    end)

    it("picks any element without mutating the input", function()
        local options = { "a", "b", "c", "d" }
        seeded(21, function()
            for _ = 1, 2000 do
                expect(options).toContain(KDRandom.linearChoice(options))
            end
        end)
        local picks = scripted({}, { 1, 2, 3, 4 }, function()
            local out = {}
            for _ = 1, 4 do
                table.insert(out, KDRandom.linearChoice(options))
            end
            return out
        end)
        expect(picks).toEqual({ "a", "b", "c", "d" })
        expect(options).toEqual({ "a", "b", "c", "d" })
    end)

    it("removes the element it picks in place", function()
        seeded(22, function()
            local options = { 1, 2, 3, 4, 5 }
            local picked = KDRandom.iLinearChoice(options)
            expect(#options).toBe(4)
            expect(options).never.toContain(picked)
            table.insert(options, picked)
            expect(sorted(options)).toEqual({ 1, 2, 3, 4, 5 })
        end)
    end)

    it("refuses to choose from nothing", function()
        expect(function()
            KDRandom.linearChoice({})
        end).toThrow("Cannot choose from 0 elements")
        expect(function()
            KDRandom.iLinearChoice({})
        end).toThrow("Cannot choose from 0 elements")
        expect(function()
            KDRandom.weightedChoice({})
        end).toThrow("empty table")
    end)

    it("picks k distinct elements", function()
        seeded(23, function()
            local options = { "a", "b", "c", "d", "e", "f" }
            local n = #options
            for k = 0, n do
                local picked = KDRandom.linearChoices(options, k)
                expect(#picked).toBe(k)
                local seen = {}
                for _, v in picked do
                    expect(options).toContain(v)
                    expect(seen[v]).toBeNil()
                    seen[v] = true
                end
            end
            expect(sorted(KDRandom.linearChoices(options, #options))).toEqual(options)
            expect(options).toEqual({ "a", "b", "c", "d", "e", "f" })
            expect(function()
                KDRandom.linearChoices(options, 7)
            end).toThrow("Cannot choose more")
        end)
    end)

    it("asks for a whole index over the remaining elements for each of the k picks", function()
        expect(requestedBounds(function()
            KDRandom.iLinearChoices({ "a", "b", "c", "d" }, 3)
            KDRandom.linearChoices({ "a", "b" }, 2)
            KDRandom.keyChoices({ x = 1, y = 2, z = 3 }, 1)
        end)).toEqual({
            { "integer", 1, 4 },
            { "integer", 1, 3 },
            { "integer", 1, 2 },
            { "integer", 1, 2 },
            { "integer", 1, 1 },
            { "integer", 1, 3 },
        })
    end)

    it("can pick the last remaining element for each of the k picks", function()
        local options = { "a", "b", "c", "d" }
        expect(scripted({}, { 4, 3, 2, 1 }, function()
            return KDRandom.iLinearChoices(options, 4)
        end)).toEqual({ "d", "c", "b", "a" })
        expect(options).toEqual({})
        expect(scripted({}, { 3, 2 }, function()
            return KDRandom.linearChoices({ "a", "b", "c" }, 2)
        end)).toEqual({ "c", "b" })
        expect(sorted(scripted({}, { 3, 2, 1 }, function()
            return KDRandom.keyChoices({ x = 1, y = 2, z = 3 }, 3)
        end))).toEqual({ "x", "y", "z" })
    end)

    it("removes the k picked elements in place", function()
        seeded(24, function()
            local options = { 1, 2, 3, 4, 5, 6, 7 }
            local picked = KDRandom.iLinearChoices(options, 3)
            expect(#options).toBe(4)
            for _, v in picked do
                expect(options).never.toContain(v)
                table.insert(options, v)
            end
            expect(sorted(options)).toEqual({ 1, 2, 3, 4, 5, 6, 7 })
        end)
    end)

    it("picks keys and values of dictionaries", function()
        local options = { x = 1, y = 2, z = 3 }
        seeded(25, function()
            for _ = 1, 900 do
                expect(options[KDRandom.keyChoice(options)]).never.toBeNil()
                local v = KDRandom.choice(options)
                expect(v == 1 or v == 2 or v == 3).toBe(true)
            end
            local two = KDRandom.keyChoices(options, 2)
            expect(#two).toBe(2)
            expect(two[1]).never.toBe(two[2])
        end)
        local keys = scripted({}, { 1, 2, 3 }, function()
            return { KDRandom.keyChoice(options), KDRandom.keyChoice(options), KDRandom.keyChoice(options) }
        end)
        local values = scripted({}, { 1, 2, 3 }, function()
            return { KDRandom.choice(options), KDRandom.choice(options), KDRandom.choice(options) }
        end)
        expect(sorted(keys)).toEqual({ "x", "y", "z" })
        expect(sorted(values)).toEqual({ 1, 2, 3 })
        expect(options).toEqual({ x = 1, y = 2, z = 3 })
    end)

    it("chooses sub-dictionaries, optionally removing them", function()
        seeded(26, function()
            local options = { a = 1, b = 2, c = 3, d = 4 }
            local picked = KDRandom.choices(options, 2)
            local n = 0
            for k, v in picked do
                expect(options[k]).toBe(v)
                n += 1
            end
            expect(n).toBe(2)
            expect(options).toEqual({ a = 1, b = 2, c = 3, d = 4 })
            expect(function()
                KDRandom.choices(options, 5)
            end).toThrow("Cannot choose more")

            local removed = KDRandom.iChoices(options, 3)
            local removedCount, left = 0, 0
            for k in removed do
                expect(options[k]).toBeNil()
                removedCount += 1
            end
            for _ in options do
                left += 1
            end
            expect(removedCount).toBe(3)
            expect(left).toBe(1)

            local last = { only = "value" }
            expect(KDRandom.iChoice(last)).toBe("value")
            expect(next(last)).toBeNil()
        end)
    end)
end)

describe("weighted choice", function()
    it("only picks options with weight", function()
        seeded(31, function()
            for _ = 1, 8000 do
                local v = KDRandom.weightedChoice({ never = 0, rare = 1, common = 3 })
                expect(v == "rare" or v == "common").toBe(true)
            end
        end)
    end)

    it("splits the range in proportion to the weights", function()
        local counts = scripted(midpoints(400), {}, function()
            return count(400, function()
                return KDRandom.weightedChoice({ never = 0, rare = 1, common = 3 })
            end)
        end)
        expect(counts.never).toBeNil()
        expect(counts.rare).toBe(100)
        expect(counts.common).toBe(300)
    end)

    it("bakes a chooser with the same proportions", function()
        local choose = KDRandom.bakeWeightedChooser({ a = 1, b = 1, c = 2 })
        local counts = scripted(midpoints(400), {}, function()
            return count(400, function()
                return choose()
            end)
        end)
        expect(counts.a).toBe(100)
        expect(counts.b).toBe(100)
        expect(counts.c).toBe(200)
        seeded(32, function()
            for _ = 1, 2000 do
                local v = choose()
                expect(v == "a" or v == "b" or v == "c").toBe(true)
            end
        end)
    end)

    it("draws baked choices from the given rng", function()
        local weights = { a = 1, b = 2, c = 3, d = 4 }
        local function run(rng: Random?, rng2: Random?)
            local choose = KDRandom.bakeWeightedChooser(weights, rng)
            local out = {}
            for _ = 1, 50 do
                table.insert(out, choose(rng2))
            end
            return out
        end
        local fromBaked = run(Random.new(41))
        expect(run(Random.new(41))).toEqual(fromBaked)
        expect(run(Random.new(1), Random.new(41))).toEqual(fromBaked)

        local firstDraw = KDRandom.withSeed(5, KDRandom.number :: () -> number)
        local afterBaked = KDRandom.withSeed(5, function()
            run(Random.new(41))
            run(nil, Random.new(41))
            return KDRandom.number()
        end)
        expect(afterBaked).toBe(firstDraw)
    end)

    it("refuses weights that sum to nothing", function()
        expect(function()
            KDRandom.bakeWeightedChooser({})
        end).toThrow("no options")
        expect(function()
            KDRandom.bakeWeightedChooser({ a = 0 })
        end).toThrow("no options")
    end)
end)

describe("shuffle", function()
    it("returns a permutation of the input", function()
        seeded(41, function()
            for _ = 1, 6000 do
                expect(sorted(KDRandom.shuffle({ "a", "b", "c" }))).toEqual({ "a", "b", "c" })
            end
        end)
    end)

    it("maps every swap sequence to a different permutation", function()
        local seen: { [string]: boolean } = {}
        local permutations = 0
        for first = 1, 3 do
            for second = 1, 2 do
                local perm = scripted({}, { first, second }, function()
                    return table.concat(KDRandom.shuffle({ "a", "b", "c" }))
                end)
                expect(seen[perm]).toBeNil()
                seen[perm] = true
                permutations += 1
            end
        end
        expect(permutations).toBe(6)
    end)

    it("copies with shuffle and works in place with ishuffle", function()
        local original = {}
        for i = 1, 50 do
            original[i] = i
        end
        seeded(42, function()
            local copy = KDRandom.shuffle(original)
            expect(copy).never.toBe(original)
            expect(sorted(copy)).toEqual(original)

            local inPlace = table.clone(original)
            KDRandom.ishuffle(inPlace)
            expect(sorted(inPlace)).toEqual(original)
        end)
        expect(original[1]).toBe(1)
        expect(original[50]).toBe(50)

        local five = { 1, 2, 3, 4, 5 }
        local copy = scripted({}, { 1, 1, 1, 1 }, function()
            return KDRandom.shuffle(five)
        end)
        expect(copy).toEqual({ 2, 3, 4, 5, 1 })
        expect(five).toEqual({ 1, 2, 3, 4, 5 })
        scripted({}, { 1, 1, 1, 1 }, function()
            KDRandom.ishuffle(five)
        end)
        expect(five).toEqual({ 2, 3, 4, 5, 1 })

        local single = { "x" }
        scripted({}, {}, function()
            KDRandom.ishuffle(single)
        end)
        expect(single).toEqual({ "x" })
    end)
end)

describe("uuid", function()
    it("uses alphanumerics by default", function()
        seeded(51, function()
            for len = 0, 40, 8 do
                local id = KDRandom.uuid(len)
                expect(#id).toBe(len)
                expect(id:match("^[%w]*$")).toBe(id)
            end
        end)
    end)

    it("draws only from the given hat", function()
        seeded(52, function()
            local fromString = KDRandom.uuid(200, nil, "xyz")
            expect(fromString:match("^[xyz]+$")).toBe(fromString)
            local fromArray = KDRandom.uuid(30, nil, { "ab", "-" })
            expect((fromArray:gsub("ab", ""):gsub("%-", ""))).toBe("")
        end)
        expect(scripted({}, { 1, 2, 3, 3, 2, 1 }, function()
            return KDRandom.uuid(6, nil, "xyz")
        end)).toBe("xyzzyx")
        expect(scripted({}, { 1, 2, 1 }, function()
            return KDRandom.uuid(3, nil, { "ab", "-" })
        end)).toBe("ab-ab")
        expect(function()
            KDRandom.uuid(4, nil, "")
        end).toThrow("empty hat")
    end)

    it("avoids collisions, growing longer when it has to", function()
        seeded(53, function()
            local taken: { [string]: boolean } = {}
            for _ = 1, 30 do
                local id = KDRandom.uuid(2, taken, "01")
                expect(taken[id]).toBeNil()
                expect(#id >= 2).toBe(true)
                taken[id] = true
            end
            local grown = KDRandom.uuid(1, { a = true, b = true }, "ab")
            expect(#grown).toBe(2)
        end)
    end)
end)

describe("geometry and colors", function()
    it("makes vectors with the requested magnitude", function()
        seeded(61, function()
            for _ = 1, 200 do
                local v = KDRandom.vector(2, 5)
                expect(v.Magnitude >= 2 - 1e-4 and v.Magnitude <= 5 + 1e-4).toBe(true)
                expect(KDRandom.vector(3).Magnitude).toBeCloseTo(3, 1e-4)
            end
        end)
    end)

    it("makes pure rotations", function()
        seeded(62, function()
            for _ = 1, 50 do
                local cf = KDRandom.angle()
                expect(cf.Position.Magnitude).toBe(0)
                expect(cf.XVector.Magnitude).toBeCloseTo(1, 1e-4)
                expect(cf.XVector:Dot(cf.YVector)).toBeCloseTo(0, 1e-4)
            end
        end)
    end)

    it("draws each Euler angle from -pi to pi", function()
        local cf = scripted({ 0, 0.5, 0.75 }, {}, KDRandom.angle)
        expect(cf:FuzzyEq(CFrame.Angles(-math.pi, 0, math.pi / 2), 1e-6)).toBe(true)
    end)

    it("makes colors with the requested saturation and value", function()
        seeded(63, function()
            for _ = 1, 50 do
                local _, s, v = KDRandom.color(0.4, 0.8):ToHSV()
                expect(s).toBeCloseTo(0.4, 1e-3)
                expect(v).toBeCloseTo(0.8, 1e-3)
                local any = KDRandom.color()
                for _, channel in { any.R, any.G, any.B } do
                    expect(channel >= 0 and channel <= 1).toBe(true)
                end
            end
        end)
        local fixed = scripted({ 0.25 }, {}, function()
            return KDRandom.color(0.4, 0.8)
        end)
        expect(fixed).toEqual(Color3.fromHSV(0.25, 0.4, 0.8))
        local drawn = scripted({ 0.25, 0.5, 0.75 }, {}, function()
            return KDRandom.color()
        end)
        expect(drawn).toEqual(Color3.fromHSV(0.25, 0.5, 0.75))
    end)

    it("picks items of the given enum", function()
        seeded(64, function()
            for _ = 1, 300 do
                expect(KDRandom.enum(Enum.NormalId).EnumType).toBe(Enum.NormalId)
            end
        end)
        local items = Enum.NormalId:GetEnumItems()
        local indices = {}
        for i = 1, #items do
            indices[i] = i
        end
        local picked = scripted({}, indices, function()
            local out = {}
            for _ = 1, #items do
                table.insert(out, KDRandom.enum(Enum.NormalId))
            end
            return out
        end)
        expect(picked).toEqual(items)
    end)
end)

describe("coin flips", function()
    it("returns signs evenly", function()
        seeded(71, function()
            for _ = 1, 4000 do
                local s = KDRandom.sign()
                expect(s == 1 or s == -1).toBe(true)
            end
        end)
        local counts = scripted(midpoints(400), {}, function()
            return count(400, KDRandom.sign)
        end)
        expect(counts[-1]).toBe(200)
        expect(counts[1]).toBe(200)
        expect(scripted({ 0, 0.5 }, {}, function()
            return { KDRandom.sign(), KDRandom.sign() }
        end)).toEqual({ -1, 1 })
    end)

    it("passes tests with the given chance", function()
        scripted({}, {}, function()
            for _ = 1, 200 do
                expect(KDRandom.test(1)).toBe(true)
                expect(KDRandom.test(1.5)).toBe(true)
                expect(KDRandom.chance(0)).toBe(false)
                expect(KDRandom.test(-1)).toBe(false)
            end
        end)
        seeded(72, function()
            for _ = 1, 5000 do
                expect(KDRandom.test(0.3)).toBeA("boolean")
            end
        end)
        local counts = scripted(midpoints(1000), {}, function()
            return count(1000, function()
                return KDRandom.test(0.3)
            end)
        end)
        expect(counts[true]).toBe(300)
        expect(counts[false]).toBe(700)
        expect(scripted({ 0, 0.3 }, {}, function()
            return { KDRandom.test(0.3), KDRandom.test(0.3) }
        end)).toEqual({ true, false })
    end)

    it("rounds by the fractional part", function()
        scripted({}, {}, function()
            for _ = 1, 100 do
                expect(KDRandom.round(4)).toBe(4)
                expect(KDRandom.round(-2)).toBe(-2)
            end
        end)
        seeded(73, function()
            for _ = 1, 5000 do
                local up = KDRandom.round(1.75)
                expect(up == 1 or up == 2).toBe(true)
                local down = KDRandom.round(-1.99)
                expect(down == -1 or down == -2).toBe(true)
            end
        end)
        local up = scripted(midpoints(1000), {}, function()
            return count(1000, function()
                return KDRandom.round(1.75)
            end)
        end)
        expect(up[1]).toBe(250)
        expect(up[2]).toBe(750)
        local down = scripted(midpoints(1000), {}, function()
            return count(1000, function()
                return KDRandom.round(-1.99)
            end)
        end)
        expect(down[-1]).toBe(10)
        expect(down[-2]).toBe(990)
    end)

    it("draws a bounded standard normal", function()
        seeded(74, function()
            for _ = 1, 8000 do
                expect(math.abs(KDRandom.normal())).toBeLessThanOrEqual(4.3)
            end
        end)
        local extreme = scripted({ 0, 0 }, {}, KDRandom.normal)
        expect(extreme).toBeCloseTo(math.sqrt(-2 * math.log(0.0001)), 1e-9)
        expect(extreme).toBeLessThanOrEqual(4.3)
        expect(scripted({ 0, 0.5 }, {}, KDRandom.normal)).toBeCloseTo(-extreme, 1e-9)

        local grid = midpoints(100)
        local units = table.create(2 * #grid * #grid) :: { number }
        for _, u1 in grid do
            for _, u2 in grid do
                table.insert(units, u1)
                table.insert(units, u2)
            end
        end
        local n, sum, sumSq, within1 = #units / 2, 0, 0, 0
        scripted(units, {}, function()
            for _ = 1, n do
                local z = KDRandom.normal()
                expect(math.abs(z)).toBeLessThanOrEqual(4.3)
                sum += z
                sumSq += z * z
                if math.abs(z) <= 1 then
                    within1 += 1
                end
            end
        end)
        expect(sum / n).toBeCloseTo(0, 1e-9)
        expect(sumSq / n).toBeCloseTo(1, 0.01)
        expect(within1 / n).toBeCloseTo(0.6827, 0.002)
    end)
end)
