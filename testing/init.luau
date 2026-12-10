local DateTime = require("@lune/datetime")
local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")
local task = require("@lune/task")

local env = require("@self/env")
local spec = require("@self/spec")
local tree = require("@self/tree")

export type Options = {
    testing: string,
    project: string?,
    tests: string?,
    stubs: string?,
    alias: string?,
    skip: { string }?,
    filters: { string }?,
}

local STALE_AFTER = 600

local function depth(path: string): number
    local n = 0
    for part in path:gmatch("[^/]+") do
        if part ~= "." then
            n += 1
        end
    end
    return n
end

local function sweep(testsDir: string)
    local now = DateTime.now().unixTimestamp
    for _, name in fs.readDir(testsDir) do
        local path = testsDir .. "/" .. name
        if name:match("^%.run%-") and fs.isDir(path) then
            local modified = fs.metadata(path).modifiedAt
            if modified and now - modified.unixTimestamp > STALE_AFTER then
                pcall(fs.removeDir, path)
            end
        end
    end
end

local function color(code: string, text: string): string
    return stdio.color(code :: any) .. text .. stdio.color("reset")
end

local function run(options: Options): never
    local testsDir = options.tests or "tests"
    local project = options.project or "default.project.json"
    local stubs = options.stubs or testsDir .. "/stubs"
    local alias = options.alias or "game"
    local filters = options.filters or process.args
    local skip = { stubs = true, fixtures = true }
    for _, name in options.skip or {} do
        skip[name] = true
    end

    if not fs.isFile(project) or not fs.isDir(testsDir) then
        stdio.ewrite(`run the tests from the project root (no {project} or {testsDir}/ here)\n`)
        return process.exit(2)
    end

    sweep(testsDir)

    local runName = string.format(".run-%d-%06d", DateTime.now().unixTimestampMillis, math.random(0, 999999))
    local runDir = testsDir .. "/" .. runName

    local function cleanup()
        local err
        for _ = 1, 20 do
            if not fs.isDir(runDir) then
                return
            end
            local ok, e = pcall(fs.removeDir, runDir)
            if ok and not fs.isDir(runDir) then
                return
            end
            err = e
            task.wait(0.1)
        end
        stdio.ewrite(`could not remove {runDir} ({err}); the next run sweeps it after {STALE_AFTER} s\n`)
    end

    local function exit(code: number): never
        cleanup()
        return process.exit(code)
    end

    local files: { string } = {}
    local function walk(dir: string, relative: string)
        for _, name in fs.readDir(dir) do
            local path = dir .. "/" .. name
            local rel = if relative == "" then name else relative .. "/" .. name
            if fs.isDir(path) then
                if not skip[name] and name:sub(1, 1) ~= "." then
                    walk(path, rel)
                end
            elseif name:match("%.luau$") and rel ~= "init.luau" then
                fs.writeDir(runDir .. "/specs/" .. (rel:match("^(.*)/[^/]*$") or ""))
                fs.copy(path, runDir .. "/specs/" .. rel, true)
                if name:match("%.spec%.luau$") then
                    table.insert(files, rel)
                end
            end
        end
    end

    local up = string.rep("../", depth(runDir))
    local built, buildError = pcall(function()
        tree.build(project, runDir .. "/game", stubs)
        fs.writeFile(
            runDir .. "/.luaurc",
            `\{\n\t"aliases": \{\n\t\t"{alias}": "./game",\n\t\t"testing": "{up}{options.testing}"\n\t}\n}\n`
        )
        walk(testsDir, "")
    end)
    if not built then
        stdio.ewrite(`could not build the test tree: {buildError}\n`)
        return exit(2)
    end
    table.sort(files)
    env.install()

    local function selected(file: string): boolean
        if #filters == 0 then
            return true
        end
        for _, filter in filters do
            if file:lower():find(filter:lower(), 1, true) then
                return true
            end
        end
        return false
    end

    local specRoot = `@self/{string.rep("../", depth(options.testing))}{runDir}/specs/`
    local passed, failed = 0, 0
    local failures: { string } = {}
    local started = os.clock()

    local ran, runError = pcall(function()
        for _, file in files do
            if not selected(file) then
                continue
            end
            print(file)
            local ok, err = pcall(require, specRoot .. file:gsub("%.luau$", ""))
            local tests = spec.collect()
            if not ok then
                failed += 1
                table.insert(failures, `{file}: failed to load\n{err}`)
                print(color("red", "  ✗ failed to load"))
                continue
            end
            for _, test in tests do
                local testStarted = os.clock()
                local success, failure = spec.run(test)
                local ms = (os.clock() - testStarted) * 1000
                local timing = if ms >= 100 then string.format(" (%.0f ms)", ms) else ""
                if success then
                    passed += 1
                    print(color("green", "  ✓ ") .. test.name .. timing)
                else
                    failed += 1
                    print(color("red", "  ✗ " .. test.name) .. timing)
                    table.insert(failures, `{file}: {test.name}\n{failure}`)
                end
            end
        end
    end)
    if not ran then
        failed += 1
        table.insert(failures, `runner error: {runError}`)
    end

    for _, message in failures do
        print("\n" .. color("red", "FAIL ") .. message)
    end

    print(string.format("\n%d passed, %d failed (%.2f s)", passed, failed, os.clock() - started))
    return exit(if failed > 0 or passed == 0 then 1 else 0)
end

return {
    run = run,
    env = env,
    spec = spec,
    tree = tree,
}
