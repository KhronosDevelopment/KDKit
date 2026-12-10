local task = require("@lune/task")

export type Test = {
    name: string,
    fn: () -> (),
    befores: { () -> () },
    afters: { () -> () },
    timeout: number,
}

type Scope = {
    name: string?,
    parent: Scope?,
    befores: { () -> () },
    afters: { () -> () },
}

local spec = {}

local DEFAULT_TIMEOUT = 10

local collected: { Test } = {}
local scope: Scope = { befores = {}, afters = {} }

local function fullName(name: string): string
    local parts = { name }
    local s: Scope? = scope
    while s do
        if s.name then
            table.insert(parts, 1, s.name)
        end
        s = s.parent
    end
    return table.concat(parts, " > ")
end

local function hooks(kind: "befores" | "afters"): { () -> () }
    local list: { () -> () } = {}
    local s: Scope? = scope
    while s do
        local own = if kind == "befores" then s.befores else s.afters
        for i = #own, 1, -1 do
            table.insert(list, 1, own[i])
        end
        s = s.parent
    end
    if kind == "afters" then
        local reversed: { () -> () } = {}
        for i = #list, 1, -1 do
            table.insert(reversed, list[i])
        end
        return reversed
    end
    return list
end

function spec.describe(name: string, body: () -> ())
    local parent = scope
    scope = { name = name, parent = parent, befores = {}, afters = {} }
    body()
    scope = parent
end

function spec.it(name: string, fn: () -> (), timeout: number?)
    table.insert(collected, {
        name = fullName(name),
        fn = fn,
        befores = hooks("befores"),
        afters = hooks("afters"),
        timeout = timeout or DEFAULT_TIMEOUT,
    })
end

function spec.beforeEach(fn: () -> ())
    table.insert(scope.befores, fn)
end

function spec.afterEach(fn: () -> ())
    table.insert(scope.afters, fn)
end

function spec.collect(): { Test }
    local tests = collected
    collected = {}
    scope = { befores = {}, afters = {} }
    return tests
end

local function runOne(test: Test): string?
    local failure: string? = nil
    local function call(fn: () -> ())
        if failure then
            return
        end
        local ok, err = xpcall(fn :: any, function(e)
            local lines: { string } = {}
            for _, line in debug.traceback(tostring(e), 2):split("\n") do
                if not line:find("testing[/\\]spec") then
                    table.insert(lines, line)
                end
            end
            return table.concat(lines, "\n")
        end)
        if not ok then
            failure = err
        end
    end

    for _, fn in test.befores do
        call(fn)
    end
    call(test.fn)
    local stillFailing = failure
    failure = nil
    for _, fn in test.afters do
        call(fn)
    end
    return stillFailing or failure
end

function spec.run(test: Test): (boolean, string?)
    local done, failure = false, nil :: string?
    local thread = task.defer(function()
        failure = runOne(test)
        done = true
    end)
    local deadline = os.clock() + test.timeout
    while not done do
        if os.clock() > deadline then
            task.cancel(thread)
            return false, `timed out after {test.timeout}s`
        end
        task.wait()
    end
    return failure == nil, failure
end

local function show(value: any): string
    if type(value) == "string" then
        return string.format("%q", value)
    elseif type(value) ~= "table" then
        return tostring(value)
    end
    local seen = {}
    local function render(v: any, depth: number): string
        if type(v) ~= "table" then
            return if type(v) == "string" then string.format("%q", v) else tostring(v)
        elseif seen[v] or depth > 3 then
            return "{...}"
        end
        seen[v] = true
        local keys = {}
        for k in v do
            table.insert(keys, k)
        end
        table.sort(keys, function(a, b)
            return tostring(a) < tostring(b)
        end)
        local parts = {}
        for i, k in keys do
            if i > 20 then
                table.insert(parts, `... ({#keys - 20} more)`)
                break
            end
            table.insert(parts, `[{render(k, depth + 1)}] = {render(v[k], depth + 1)}`)
        end
        seen[v] = nil
        return "{ " .. table.concat(parts, ", ") .. " }"
    end
    return render(value, 0)
end
spec.show = show

local function deepEqual(a: any, b: any, path: string): (boolean, string?)
    if a == b then
        return true, nil
    end
    if type(a) ~= "table" or type(b) ~= "table" then
        return false, `{path}: {show(a)} ~= {show(b)}`
    end
    for k, v in a do
        local ok, where = deepEqual(v, b[k], `{path}[{show(k)}]`)
        if not ok then
            return false, where
        end
    end
    for k, v in b do
        if a[k] == nil then
            return false, `{path}[{show(k)}]: nil ~= {show(v)}`
        end
    end
    return true, nil
end

local function makeExpect(actual: any, negated: boolean)
    local e = {}

    local function check(pass: boolean, message: string)
        if pass == negated then
            error((if negated then "expected not: " else "expected: ") .. message, 3)
        end
    end

    function e.toBe(expected: any)
        check(rawequal(actual, expected), `{show(actual)} to be {show(expected)}`)
    end

    function e.toEqual(expected: any)
        local ok, where = deepEqual(actual, expected, "value")
        check(ok, `{show(actual)} to equal {show(expected)}{if where then " (" .. where .. ")" else ""}`)
    end

    function e.toBeCloseTo(expected: number, epsilon: number?)
        local eps = epsilon or 1e-6
        check(math.abs(actual - expected) <= eps, `{show(actual)} to be within {eps} of {show(expected)}`)
    end

    function e.toBeNil()
        check(actual == nil, `{show(actual)} to be nil`)
    end

    function e.toBeTruthy()
        check(not not actual, `{show(actual)} to be truthy`)
    end

    function e.toBeLessThan(limit: number)
        check(actual < limit, `{show(actual)} < {show(limit)}`)
    end

    function e.toBeLessThanOrEqual(limit: number)
        check(actual <= limit, `{show(actual)} <= {show(limit)}`)
    end

    function e.toBeGreaterThan(limit: number)
        check(actual > limit, `{show(actual)} > {show(limit)}`)
    end

    function e.toBeGreaterThanOrEqual(limit: number)
        check(actual >= limit, `{show(actual)} >= {show(limit)}`)
    end

    function e.toBeA(typeName: string)
        check(typeof(actual) == typeName, `{show(actual)} to be a {typeName} (got {typeof(actual)})`)
    end

    function e.toContain(item: any)
        local found = false
        if type(actual) == "string" then
            found = (actual :: string):find(item, 1, true) ~= nil
        else
            for _, v in actual do
                if v == item then
                    found = true
                    break
                end
            end
        end
        check(found, `{show(actual)} to contain {show(item)}`)
    end

    function e.toThrow(pattern: string?)
        local ok, err = pcall(actual)
        local message = tostring(err)
        local pass = not ok and (pattern == nil or message:find(pattern, 1, true) ~= nil)
        check(pass, if ok then "function to throw" else `error {show(message)} to contain {show(pattern)}`)
    end

    return e
end

function spec.expect(actual: any)
    local e = makeExpect(actual, false) :: any
    e.never = makeExpect(actual, true)
    return e
end

return spec
