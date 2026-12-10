local env = require("@testing/env")
local spec = require("@testing/spec")

local Humanize = require("@KDKit/Humanize")

local describe, it, expect = spec.describe, spec.it, spec.expect

describe("casing", function()
    it("splits words the documented way", function()
        local cases: { [string]: { string } } = {
            detectCasingAndExtractWords = { "detect", "Casing", "And", "Extract", "Words" },
            ["kebab-case"] = { "kebab", "case" },
            UPPER_SNAKE_CASE = { "UPPER", "SNAKE", "CASE" },
            ["separated by spaces"] = { "separated", "by", "spaces" },
            PascalCaseWithANAcronym = { "Pascal", "Case", "With", "ANAcronym" },
            ["123String456With789Numbers000"] = { "123", "String", "456", "With", "789", "Numbers", "000" },
            ["complex_-_Strings are \t REASONABLY_SUPPORTED, \n yes---really"] = {
                "complex",
                "Strings",
                "are",
                "REASONABLY",
                "SUPPORTED",
                "yes",
                "really",
            },
            [""] = {},
            ["  --  "] = {},
        }
        for text, words in cases do
            expect(Humanize.detectCasingAndExtractWords(text)).toEqual(words)
        end
    end)

    it("converts between modes", function()
        local expected: { [string]: string } = {
            none = "hello big world",
            title = "Hello Big World",
            pascal = "HelloBigWorld",
            camel = "helloBigWorld",
            snake = "hello_big_world",
            upperSnake = "HELLO_BIG_WORLD",
            kebab = "hello-big-world",
            upperKebab = "HELLO-BIG-WORLD",
            acronym = "hbw",
            upperAcronym = "HBW",
            dottedAcronym = "h.b.w.",
            upperDottedAcronym = "H.B.W.",
        }
        for _, source in { "hello big world", "HelloBigWorld", "helloBigWorld", "HELLO_BIG_WORLD", "hello-big-world" } do
            for mode, result in expected do
                expect(Humanize.casing(source, mode)).toBe(result)
            end
        end
    end)

    it("capitalises only the first word in sentence mode", function()
        expect(Humanize.casing("hello world", "sentence")).toBe("Hello world")
        expect(Humanize.casing("HELLO_BIG_WORLD", "sentence")).toBe("Hello big world")
        expect(Humanize.casing("helloBigWorld", "sentence")).toBe("Hello big world")
    end)

    it("handles the documented mixed input", function()
        expect(Humanize.casing("complex_-_Strings are \t REASONABLY_SUPPORTED!", "upperKebab")).toBe(
            "COMPLEX-STRINGS-ARE-REASONABLY-SUPPORTED"
        )
        expect(Humanize.casing("node_x", "camel")).toBe("nodeX")
    end)

    it("rejects unknown modes", function()
        expect(function()
            Humanize.casing("hello", "shouting")
        end).toThrow("Invalid casing mode")
    end)
end)

describe("list", function()
    it("joins with an Oxford comma", function()
        expect(Humanize.list({ "a", "b", "c" })).toBe("a, b, and c")
        expect(Humanize.list({ "x" })).toBe("x")
        expect(Humanize.list({})).toBe("")
    end)

    it("truncates to maxItems and counts the rest", function()
        expect(Humanize.list({ "a", "b", "c", "d", "e" }, 3, "thing")).toBe("a, b, c, and 2 other things")
        expect(Humanize.list({ "a", "b", "c" }, 2, "item")).toBe("a, b, and 1 other item")
        expect(Humanize.list({ "a", "b", "c", "d" }, 1)).toBe("a, and 3 other items")
        expect(Humanize.list({ "a", "b", "c" }, 3)).toBe("a, b, and c")
        expect(Humanize.list({ "a", "b", "c" }, 10)).toBe("a, b, and c")
    end)

    it("does not prefix a lone item with and when maxItems is given", function()
        expect(Humanize.list({ "x" }, 3)).toBe("x")
        expect(Humanize.list({}, 3)).toBe("")
        expect(Humanize.list({ "x" }, 1)).toBe("x")
    end)

    it("rejects tables that are not linear arrays", function()
        expect(function()
            Humanize.list({ a = "x" } :: any)
        end).toThrow("linear arrays")
        expect(function()
            Humanize.list({ [1] = "a", [3] = "c" } :: any)
        end).toThrow("linear arrays")
    end)
end)

describe("time", function()
    it("formats iso8601 in UTC with microseconds", function()
        expect(Humanize.iso8601(0)).toBe("1970-01-01T00:00:00.000000Z")
        expect(Humanize.iso8601(1724370746.5)).toBe("2024-08-22T23:52:26.500000Z")
        expect(Humanize.iso8601(951782400.25)).toBe("2000-02-29T00:00:00.250000Z")
        expect(Humanize.iso8601(86399.75)).toBe("1970-01-01T23:59:59.750000Z")
    end)

    it("formats timestamps with a custom UTC format", function()
        expect(Humanize.timestamp(0, "!%Y-%m-%d %I:%M:%S %p", false)).toBe("1970-01-01 12:00:00 AM")
        expect(Humanize.timestamp(1724370746, "!%Y-%m-%d %I:%M:%S %p", false)).toBe("2024-08-22 11:52:26 PM")
    end)

    it("leaves the timezone off on the client by default", function()
        local rs = env.runService
        local wasServer, wasClient = rs.isServer, rs.isClient
        rs.isServer, rs.isClient = false, true
        local ok, result = pcall(Humanize.timestamp :: (number, string) -> string, 43200, "!%H:%M")
        rs.isServer, rs.isClient = wasServer, wasClient
        expect(ok).toBe(true)
        expect(result).toBe("12:00")
    end)

    local function localZone(): string
        local zone = os.date("%Z")
        local initials: { string } = {}
        for word in zone:gmatch("%S+") do
            table.insert(initials, word:sub(1, 1):upper())
        end
        return if #initials > 1 then table.concat(initials) else zone
    end

    it("appends the local timezone, abbreviated, when asked", function()
        expect(Humanize.timestamp(0, "!%Y-%m-%d", true)).toBe("1970-01-01 " .. localZone())
        expect(Humanize.date(1724328000, true):sub(11)).toBe(" " .. localZone())
    end)

    it("appends the timezone on the server by default", function()
        local rs = env.runService
        local wasServer, wasClient = rs.isServer, rs.isClient
        rs.isServer, rs.isClient = true, false
        local ok, result = pcall(Humanize.timestamp :: (number, string) -> string, 0, "!%Y-%m-%d")
        rs.isServer, rs.isClient = wasServer, wasClient
        expect(ok).toBe(true)
        expect(result).toBe("1970-01-01 " .. localZone())
    end)

    it("formats local dates and times in the documented shape", function()
        local t = 1724328000
        local date = Humanize.date(t, false)
        expect(date:match("^%d%d%d%d%-%d%d%-%d%d$")).toBe(date)
        expect(({ ["2024-08-21"] = true, ["2024-08-22"] = true, ["2024-08-23"] = true })[date]).toBe(true)
        expect(Humanize.timestamp(t, nil, false):match("^%d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d [AP]M$")).never.toBeNil()
    end)

    it("describes durations with the largest whole unit", function()
        local cases: { { number | string } } = {
            { 0, "0 seconds" },
            { 0.9, "0 seconds" },
            { 1, "1 second" },
            { 10, "10 seconds" },
            { 59.9, "59 seconds" },
            { 65, "1 minute" },
            { 90, "1 minute" },
            { 120, "2 minutes" },
            { 3599, "59 minutes" },
            { 3600, "1 hour" },
            { 86400, "1 day" },
            { 86400 * 7 - 1, "6 days" },
            { 86400 * 7, "1 week" },
            { 86400 * 365.2425, "1 year" },
            { 86400 * 800, "2 years" },
            { -10, "-10 seconds" },
            { -86400 * 7 * 3, "-3 weeks" },
        }
        for _, case in cases do
            expect(Humanize.timeDelta(case[1] :: number)).toBe(case[2])
        end
    end)

    it("abbreviates durations to one letter", function()
        expect(Humanize.timeDelta(10, true)).toBe("10s")
        expect(Humanize.timeDelta(300, true)).toBe("5m")
        expect(Humanize.timeDelta(7200, true)).toBe("2h")
        expect(Humanize.timeDelta(86400 * 3, true)).toBe("3d")
        expect(Humanize.timeDelta(86400 * 14, true)).toBe("2w")
        expect(Humanize.timeDelta(86400 * 366, true)).toBe("1y")
        expect(Humanize.timeDelta(-10, true)).toBe("-10s")
    end)
end)

describe("plural", function()
    it("adds s or es", function()
        expect(Humanize.plural("item")).toBe("items")
        expect(Humanize.plural("box")).toBe("boxes")
        expect(Humanize.plural("church")).toBe("churches")
        expect(Humanize.plural("brush")).toBe("brushes")
        expect(Humanize.plural("waltz")).toBe("waltzes")
        expect(Humanize.plural("class")).toBe("classes")
        expect(Humanize.plural("status")).toBe("statuses")
        expect(Humanize.plural("Option")).toBe("Options")
    end)

    it("keeps upper case words upper case", function()
        expect(Humanize.plural("LIST")).toBe("LISTS")
        expect(Humanize.plural("STUFF", 5)).toBe("STUFFS")
        expect(Humanize.plural("KNIFE")).toBe("KNIVES")
    end)

    it("picks the es ending regardless of case", function()
        expect(Humanize.plural("BOX")).toBe("BOXES")
        expect(Humanize.plural("CLASS")).toBe("CLASSES")
        expect(Humanize.plural("BRUSH")).toBe("BRUSHES")
        expect(Humanize.plural("ChurCH")).toBe("ChurCHes")
        expect(Humanize.plural("WaltZ")).toBe("WaltZes")
    end)

    it("uses irregular plurals", function()
        expect(Humanize.plural("knife")).toBe("knives")
        expect(Humanize.plural("fish", 5)).toBe("fish")
        expect(Humanize.plural("person")).toBe("people")
        expect(Humanize.plural("bus")).toBe("busses")
        expect(Humanize.plural("child")).toBe("children")
    end)

    it("keeps a capitalised irregular word capitalised", function()
        expect(Humanize.plural("Knife")).toBe("Knives")
        expect(Humanize.plural("Kitchen Knife")).toBe("Kitchen Knives")
    end)

    it("depends on the count", function()
        expect(Humanize.plural("example", 1)).toBe("example")
        expect(Humanize.plural("example", 0)).toBe("examples")
        expect(Humanize.plural("example", 5)).toBe("examples")
        expect(Humanize.plural("example", -1)).toBe("examples")
        expect(Humanize.plural("knife", 1)).toBe("knife")
    end)

    it("pluralizes only the last word", function()
        expect(Humanize.plural("Wooden Box", 2)).toBe("Wooden Boxes")
        expect(Humanize.plural("red apple")).toBe("red apples")
        expect(Humanize.plural("kitchen knife")).toBe("kitchen knives")
    end)

    it("keeps trailing punctuation after the plural", function()
        expect(Humanize.plural("apple!")).toBe("apples!")
        expect(Humanize.plural("(wolf)", 3)).toBe("(wolves)")
        expect(Humanize.plural("Wooden Box?")).toBe("Wooden Boxes?")
        expect(Humanize.plural("apples!")).toBe("apples!")
        expect(Humanize.plural("Ghastly Seed (2025)")).toBe("Ghastly Seeds (2025)")
    end)

    it("keeps digits attached to the last word", function()
        expect(Humanize.plural("MP3")).toBe("MP3S")
        expect(Humanize.plural("Sawmill Mk2")).toBe("Sawmill Mk2s")
        expect(Humanize.plural("Box2")).toBe("Box2s")
        expect(Humanize.plural("2x4", 3)).toBe("2x4s")
    end)

    it("does not pluralize twice", function()
        for _, word in { "items", "knives", "children", "people", "boxes", "cities", "Wooden Boxes" } do
            expect(Humanize.isPlural(word)).toBe(true)
            expect(Humanize.plural(word)).toBe(word)
        end
        for _, word in { "item", "glass", "status", "axis", "box" } do
            expect(Humanize.isPlural(word)).toBe(false)
        end
        expect(Humanize.plural("lens")).toBe("lens")
        expect(Humanize.plural("lens", nil, true)).toBe("lenses")
    end)

    it("honours skipAlreadyPluralCheck on the last of several words", function()
        expect(Humanize.plural("glass lens")).toBe("glass lens")
        expect(Humanize.plural("glass lens", nil, true)).toBe("glass lenses")
        expect(Humanize.plural("lens!", 2, true)).toBe("lenses!")
    end)
end)

describe("percent", function()
    it("formats the documented cases", function()
        local cases: { { number | string } } = {
            { -0.5, "0%" },
            { 1 / 1_000_000, "0%" },
            { 2 / 1_000_000, "<1%" },
            { 0.1 / 100, "<1%" },
            { 1 / 100, "1%" },
            { 5 / 100, "5%" },
            { 5.3 / 100, "5.3%" },
            { 73.8 / 100, "74%" },
            { 0.994, "99%" },
            { 99.9999 / 100, "99%" },
            { 100 / 100, "100%" },
            { 500 / 100, "100%" },
        }
        for _, case in cases do
            expect(Humanize.percent(case[1] :: number)).toBe(case[2])
        end
    end)

    it("shows a plain percentage of at most 99% below certainty", function()
        for odds = 0.01, 0.99999, 0.0001 do
            local shown = Humanize.percent(odds)
            local value = tonumber(shown:match("^(%d+%.?%d*)%%$"))
            expect(value).never.toBeNil()
            expect(value :: number).toBeLessThanOrEqual(99)
            expect(value :: number).toBeCloseTo(odds * 100, 0.051 * odds * 100)
        end
    end)
end)

describe("number", function()
    it("formats the documented cases", function()
        expect(Humanize.number(1, {})).toBe("1")
        expect(Humanize.number(123.456, {})).toBe("123.456")
        expect(Humanize.number(2 / 3, { decimalPlaces = 3 })).toBe("0.667")
        expect(Humanize.number(math.pi * 1000000, { addCommas = true, decimalPlaces = 4 })).toBe("3,141,592.6536")
        expect(Humanize.number(1, { decimalPlaces = 4, removeTrailingZeros = false })).toBe("1.0000")
    end)

    it("removes trailing zeros and a bare radix", function()
        expect(Humanize.number(100, {})).toBe("100")
        expect(Humanize.number(2.5, { decimalPlaces = 3 })).toBe("2.5")
        expect(Humanize.number(-7.25, {})).toBe("-7.25")
        expect(Humanize.number(1000, { decimalPlaces = 0 })).toBe("1000")
    end)

    it("removes trailing zeros after an inner zero", function()
        expect(Humanize.number(1.05, { decimalPlaces = 4 })).toBe("1.05")
        expect(Humanize.number(0.05, {})).toBe("0.05")
        expect(Humanize.number(-0.05, {})).toBe("-0.05")
        expect(Humanize.number(100.5, {})).toBe("100.5")
        expect(Humanize.number(1000.05, { addCommas = true, decimalPlaces = 3 })).toBe("1,000.05")
        expect(Humanize.number(1000, { addCommas = true, decimalPlaces = 2 })).toBe("1,000")
    end)

    it("groups thousands with commas", function()
        local cases: { { number | string } } = {
            { 0, "0" },
            { 999, "999" },
            { 1000, "1,000" },
            { 12345, "12,345" },
            { 123456, "123,456" },
            { 1234567, "1,234,567" },
            { -1234567, "-1,234,567" },
            { -123, "-123" },
        }
        for _, case in cases do
            expect(Humanize.number(case[1] :: number, { addCommas = true, decimalPlaces = 0 })).toBe(case[2])
            expect(Humanize.integer(case[1] :: number)).toBe(case[2])
        end
        expect(Humanize.number(-1234567.5, { addCommas = true, decimalPlaces = 2 })).toBe("-1,234,567.5")
    end)

    it("renders infinities", function()
        expect(Humanize.number(math.huge, {})).toBe("∞")
        expect(Humanize.number(-math.huge, { addCommas = true })).toBe("-∞")
    end)
end)

describe("money", function()
    it("truncates to cents", function()
        expect(Humanize.money(15.8277)).toBe("15.82")
        expect(Humanize.money(0.5)).toBe("0.50")
        expect(Humanize.money(0.999)).toBe("0.99")
        expect(Humanize.money(1234567.5)).toBe("1,234,567.50")
    end)

    it("does not lose a cent to floating point", function()
        expect(Humanize.money(0.29)).toBe("0.29")
        expect(Humanize.money(1.15)).toBe("1.15")
        expect(Humanize.money(4.35)).toBe("4.35")
        expect(Humanize.money(1234567.29)).toBe("1,234,567.29")
        expect(Humanize.money(0.28999)).toBe("0.28")
        for cents = 1, 19999 do
            if cents % 100 ~= 0 then
                expect(Humanize.money(cents / 100)).toBe(
                    Humanize.integer(cents // 100) .. ("%.2f"):format(cents % 100 / 100):sub(2)
                )
            end
        end
    end)

    it("drops zero cents", function()
        expect(Humanize.money(1)).toBe("1")
        expect(Humanize.money(1000)).toBe("1,000")
        expect(Humanize.money(0)).toBe("0")
    end)

    it("truncates to whole units without cents", function()
        expect(Humanize.money(25.87, true)).toBe("25")
        expect(Humanize.money(13, true)).toBe("13")
        expect(Humanize.money(9999.99, true)).toBe("9,999")
    end)

    it("rounds negative amounts towards zero", function()
        expect(Humanize.money(-1.5, true)).toBe("-1")
        expect(Humanize.money(-15.8277)).toBe("-15.82")
        expect(Humanize.money(-0.29)).toBe("-0.29")
        expect(Humanize.money(-1234.567)).toBe("-1,234.56")
        expect(Humanize.money(-0.5, true)).toBe("0")
        expect(Humanize.money(-0.001)).toBe("0")
        expect(Humanize.money(-0)).toBe("0")
        expect(Humanize.money(-0, true)).toBe("0")
        expect(Humanize.money(-1.5, true, "gem")).toBe("-1 gem")
        expect(Humanize.shortMoney(-999.5)).toBe("-999")
    end)

    it("pluralizes the unit unless the amount is one", function()
        expect(Humanize.money(5, true, "dollar")).toBe("5 dollars")
        expect(Humanize.money(1, true, "gem")).toBe("1 gem")
        expect(Humanize.money(1.5, true, "gem")).toBe("1 gem")
        expect(Humanize.money(0, true, "gem")).toBe("0 gems")
        expect(Humanize.money(85.98, false, "pound")).toBe("85.98 pounds")
        expect(Humanize.money(1, false, "pound")).toBe("1 pound")
        expect(Humanize.money(2, true, "item")).toBe("2 items")
    end)
end)

describe("hugeNumber", function()
    it("formats the documented cases with three significant figures", function()
        local cases: { { number | string } } = {
            { 1.23456789, "1.23" },
            { 12.3456789, "12.3" },
            { 123.456789, "123" },
            { 1234.56789, "1.23k" },
            { 12345.6789, "12.3k" },
            { 123456.789, "123k" },
            { 1234567.89, "1.23M" },
            { 12345678.9, "12.3M" },
            { 123456789, "123M" },
            { 1.23456e9, "1.23B" },
            { 12.3456e9, "12.3B" },
            { 123.456e9, "123B" },
            { 1234.56e9, "1.23T" },
            { 12345.6e9, "12.3T" },
            { 123456e9, "123T" },
        }
        for _, case in cases do
            expect(Humanize.hugeNumber(case[1] :: number, {})).toBe(case[2])
        end
    end)

    it("handles zero, signs, exact powers and huge exponents", function()
        expect(Humanize.hugeNumber(0, {})).toBe("0")
        expect(Humanize.hugeNumber(1000, {})).toBe("1k")
        expect(Humanize.hugeNumber(1500000, {})).toBe("1.5M")
        expect(Humanize.hugeNumber(-1234.5, {})).toBe("-1.23k")
        expect(Humanize.hugeNumber(1.5e15, {})).toBe("1.5E15")
    end)

    it("keeps the sign of numbers below one", function()
        expect(Humanize.hugeNumber(-0.5, {})).toBe("-0.5")
        expect(Humanize.hugeNumber(-0.0123456, {})).toBe("-0.0123")
        expect(Humanize.hugeNumber(0.5, {})).toBe("0.5")
    end)

    it("removes trailing zeros below one by default, like above one", function()
        expect(Humanize.hugeNumber(0.5, {})).toBe("0.5")
        expect(Humanize.hugeNumber(0.5, { sigFigs = 2 })).toBe("0.5")
        expect(Humanize.hugeNumber(0.012345, {})).toBe("0.0123")
        expect(Humanize.hugeNumber(0.0100001, {})).toBe("0.01")
        expect(Humanize.hugeNumber(0.99999, {})).toBe("1")
        expect(Humanize.hugeNumber(1.5, {})).toBe("1.5")
    end)

    it("keeps trailing zeros everywhere when removeTrailingZeros is false", function()
        expect(Humanize.hugeNumber(0.5, { removeTrailingZeros = false })).toBe("0.500")
        expect(Humanize.hugeNumber(-0.5, { removeTrailingZeros = false })).toBe("-0.500")
        expect(Humanize.hugeNumber(0.0100001, { removeTrailingZeros = false })).toBe("0.0100")
        expect(Humanize.hugeNumber(0.99999, { removeTrailingZeros = false })).toBe("1.00")
        expect(Humanize.hugeNumber(1.5, { removeTrailingZeros = false })).toBe("1.50")
        expect(Humanize.hugeNumber(1500, { removeTrailingZeros = false })).toBe("1.50k")
    end)

    it("leaves the caller's options untouched", function()
        local options: { sigFigs: number?, removeTrailingZeros: boolean?, separator: string? } = {}
        Humanize.hugeNumber(0.5, options)
        Humanize.hugeNumber(1500, options)
        expect(options).toEqual({})
    end)

    it("moves to the next suffix when rounding reaches it", function()
        expect(Humanize.hugeNumber(999999, {})).toBe("1M")
        expect(Humanize.hugeNumber(999.9, {})).toBe("1k")
        expect(Humanize.hugeNumber(999.6e6, {})).toBe("1B")
        expect(Humanize.hugeNumber(-999999, {})).toBe("-1M")
        expect(Humanize.hugeNumber(999999, { removeTrailingZeros = false })).toBe("1.00M")
        expect(Humanize.hugeNumber(99.99, {})).toBe("100")
        expect(Humanize.hugeNumber(9.9999, {})).toBe("10")
        expect(Humanize.hugeNumber(0.99999, {})).toBe("1")
        expect(Humanize.hugeNumber(999.4, {})).toBe("999")
        expect(Humanize.hugeNumber(9994999, { sigFigs = 3 })).toBe("9.99M")
        expect(Humanize.hugeNumber(99999, { sigFigs = 5 })).toBe("99.999k")
        expect(Humanize.hugeNumber(99999.7, { sigFigs = 5 })).toBe("100k")
        expect(Humanize.shortMoney(999999.99)).toBe("1M")
    end)

    it("honours sigFigs, separator and removeTrailingZeros", function()
        expect(Humanize.hugeNumber(1234567, { sigFigs = 5 })).toBe("1.2346M")
        expect(Humanize.hugeNumber(1234567, { sigFigs = 1 })).toBe("1M")
        expect(Humanize.hugeNumber(1500, { separator = " " })).toBe("1.5 k")
        expect(Humanize.hugeNumber(1500, { removeTrailingZeros = false })).toBe("1.50k")
    end)

    it("rounds to fewer significant figures than the number has digits", function()
        expect(Humanize.hugeNumber(123, { sigFigs = 1 })).toBe("100")
        expect(Humanize.hugeNumber(123, { sigFigs = 2 })).toBe("120")
        expect(Humanize.hugeNumber(-123, { sigFigs = 1 })).toBe("-100")
        expect(Humanize.hugeNumber(12345, { sigFigs = 1 })).toBe("10k")
        expect(Humanize.hugeNumber(12345, { sigFigs = 2 })).toBe("12k")
        expect(Humanize.hugeNumber(167, { sigFigs = 1 })).toBe("200")
        expect(Humanize.hugeNumber(456789, { sigFigs = 2 })).toBe("460k")
        expect(Humanize.hugeNumber(1234567, { sigFigs = 1 })).toBe("1M")
        expect(Humanize.hugeNumber(999, { sigFigs = 1 })).toBe("1k")
        expect(Humanize.hugeNumber(999999, { sigFigs = 1 })).toBe("1M")
        expect(Humanize.hugeNumber(98765, { sigFigs = 1, removeTrailingZeros = false })).toBe("100k")
    end)

    it("shortens money only from a thousand up", function()
        expect(Humanize.shortMoney(999.99)).toBe("999")
        expect(Humanize.shortMoney(12)).toBe("12")
        expect(Humanize.shortMoney(1500)).toBe("1.5k")
        expect(Humanize.shortMoney(2345678)).toBe("2.35M")
        expect(Humanize.shortMoney(-1500)).toBe("-1.5k")
    end)
end)

describe("hex", function()
    it("encodes and decodes the documented strings", function()
        expect(Humanize.hex("hello")).toBe("68656C6C6F")
        expect(Humanize.hex("\0\n\t\v\0")).toBe("000A090B00")
        expect(Humanize.unhex("68656C6C6F")).toBe("hello")
        expect(Humanize.unhex("68656c6c6f")).toBe("hello")
        expect(Humanize.hex("")).toBe("")
    end)

    it("round-trips every byte", function()
        local bytes = table.create(256)
        for i = 0, 255 do
            bytes[i + 1] = string.char(i)
        end
        local all = table.concat(bytes)
        local encoded = Humanize.hex(all)
        expect(#encoded).toBe(512)
        expect(encoded:match("^[0-9A-F]+$")).toBe(encoded)
        expect(Humanize.unhex(encoded)).toBe(all)
    end)

    it("converts colors to and from hex codes", function()
        expect(Humanize.colorToHex(Color3.fromRGB(0, 0, 0))).toBe("000000")
        expect(Humanize.colorToHex(Color3.fromRGB(59, 124, 217))).toBe("3B7CD9")
        expect(Humanize.colorToHex(Color3.fromRGB(255, 255, 255))).toBe("FFFFFF")
        expect(Humanize.colorToHex(Color3.new(2, -1, 0.5))).toBe("FF0080")
        local color = Humanize.hexToColor("3B7CD9")
        expect(math.round(color.R * 255)).toBe(59)
        expect(math.round(color.G * 255)).toBe(124)
        expect(math.round(color.B * 255)).toBe(217)
        for _, code in { "000000", "FFFFFF", "0A1B2C", "C0FFEE" } do
            expect(Humanize.colorToHex(Humanize.hexToColor(code))).toBe(code)
        end
    end)

    it("rejects malformed hex codes", function()
        for _, code in { "", "12345", "1234567", "GG0000", "#12345" } do
            expect(function()
                Humanize.hexToColor(code)
            end).toThrow("Invalid hex code")
        end
    end)
end)
