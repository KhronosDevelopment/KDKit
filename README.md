# KDKit

> [!WARNING]
> **Archived: this repository is no longer maintained.** Since December 2026 KDKit lives inside the repository of [Farming Adventures 2](https://www.roblox.com/games/130563272190498), and that copy has diverged from this one. Projects that pin a commit of this repository keep working; nothing here will change.

A collection of tools that Khronos Development uses in every game.

## Usage

First, [install](#installation) KDKit. Then, you can require all the tools:

```lua
local KDKit = require("@game/ReplicatedStorage/KDKit")

KDKit.Utils
    .try(function()
        local response = KDKit.Requests.get("https://catfact.ninja/fact")
        return response:json()["fact"]
    end)
    :catch(function(traceback)
        print("Failed to fetch a cat fact, got an error:", traceback)
    end)
    :proceed(function(fact)
        print("Did you know:", fact)
    end)
```

Or, you can require individual tools:

```lua
local Humanize = require("@game/ReplicatedStorage/KDKit/Humanize")

for _, word in {"item", "knife", "Option", "LIST"} do
    print(('The plural of "%s" is "%s"'):format(word, Humanize.plural(word)))
end
```

### Starting KDKit

Requiring KDKit does no work: no instances, connections or threads are created, so it can be required anywhere, including Studio's Edit mode. Its modules require each other by string, which never waits, so a client script in `ReplicatedFirst` that requires KDKit before `game.Loaded` waits for KDKit's own modules first (the list at the top of [KDKit/init.lua](KDKit/init.lua), which a spec keeps equal to the files). Such a script calls `KDKit.Preload.waitForGame()` before it requires anything outside `ReplicatedFirst`. Call `KDKit.start()` exactly once on the server and once on the client, at boot, before anything uses `Time`, `ReplicatedValue`, `GUI.Button`, `Assembly` or `MemoryStoreMutex` (they error until then). On the client, `start()` yields until the server's remotes have replicated. Other scripts that may run before the boot script can call `KDKit.waitForStart()`.

```lua
local KDKit = require("@game/ReplicatedStorage/KDKit")
KDKit.start()
```

## Features

KDKit is comprised of mostly-separable unique modules. Each module contains its own documentation (some better than others). A brief summary of each module is provided here:

| Module                                             | Description                                                                                                                                        |
| -------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| [KDKit.Assembly](KDKit/Assembly.lua)               | Manages the network owner of a physics object (aka an assembly).                                                                                   |
| [KDKit.Cryptography](KDKit/Cryptography/init.lua)  | Implements hashing and encoding functions.                                                                                                         |
| [KDKit.GUI](KDKit/GUI/README.md)                   | A complete GUI framework focused on automatically handling animations.                                                                             |
| [KDKit.Humanize](KDKit/Humanize.lua)               | Several utilities for working with the English language and numbers.                                                                               |
| [KDKit.Maid](KDKit/Maid.lua)                       | Keeps tracks of "tasks" that need to eventually be cleaned up. It's a ripoff [Nevermore/Maid](https://quenty.github.io/NevermoreEngine/api/Maid/). |
| [KDKit.Mouse](KDKit/Mouse.lua)                     | Simplifies tasks involving the mouse, especially managing the icon.                                                                                |
| [KDKit.Mutex](KDKit/Mutex.lua)                     | A [mutex lock](<https://en.wikipedia.org/wiki/Lock_(computer_science)>) implementation.                                                            |
| [KDKit.Preload](KDKit/Preload.lua)                 | Various utilities to help "wait for xyz".                                                                                                          |
| [KDKit.Random](KDKit/Random.lua)                   | Wrapper around global `Random` with additional functionality.                                                                                      |
| [KDKit.ReplicatedValue](KDKit/ReplicatedValue.lua) | Allows arbitrary data to replicated between the server and subscribing clients.                                                                    |
| [KDKit.Requests](KDKit/Requests.lua)               | Simplifies the process of making HTTP requests. API inspired by Python's [`requests`](https://github.com/psf/requests).                            |
| [KDKit.Time](KDKit/Time.lua)                       | Synchronized UTC time, since `os.time()` is woefully unreliable.                                                                                   |
| [KDKit.Utils](KDKit/Utils.lua)                     | Expansive collection of many utility functions, such as: `min`, `max`, `sum`, `median`, `any` etc.                                                 |

## Testing

[`testing/`](testing) is a [Lune](https://lune-org.github.io/docs) test runner for any Rojo project, KDKit included. It is not part of the Rojo tree, so nothing in it syncs into the game.

Each run copies the project's Rojo tree (from `default.project.json`) into its own `tests/.run-<id>/` folder, so runs can go in parallel. Files in `tests/stubs/` replace the modules at the same paths. The runner then installs the Roblox globals that Lune lacks (datatypes, `task`, `Random`, and a `game` with stub `HttpService` and `RunService`) and runs every `tests/**/*.spec.luau`. Specs load modules through an alias that points at the copied tree, `@game` by default. Lune Instances have no signals, `WaitForChild` or physics, so this suits modules that are pure logic.

To use it in a game that has KDKit as a submodule at `external/KDKit`, add `tests/init.luau`:

```lua
require("./external/KDKit/testing").run({ testing = "external/KDKit/testing" })
```

Then write a spec, e.g. `tests/ReplicatedStorage/Thing.spec.luau`:

```lua
local spec = require("@testing/spec")
local Thing = require("@game/ReplicatedStorage/Thing")

spec.describe("Thing", function()
    spec.it("adds", function()
        spec.expect(Thing.add(1, 2)).toBe(3)
    end)
end)
```

Run `lune run tests` from the project root, or `lune run tests <filter>` to run only the spec files whose path contains `<filter>`. Add `tests/.run-*/` to `.gitignore` and `.styluaignore`.

KDKit's own specs are in [`tests/`](tests), and they load modules through `@KDKit/<Module>`.

## Installation

### Manual

<details>
    <summary>Copy and paste code into Roblox.</summary>
  
If you know what you want, and don't care about versioning, you can simply copy and paste whatever you want into the game.

This is what a full KDKit installation looks like in-game:

<img height="400px" src=".github/readme-static/kdkit-ingame.png" />

Many of the features do not rely on each other, so you may choose to only add one or a few modules.

</details>

### Rojo

<details>
    <summary>Add KDKit as a git submodule.</summary>
  
Lets say you have the following [Rojo](https://rojo.space/) project for your game:
```
YourGame/
├── src/
│   ├── ReplicatedStorage/
│   │   └── YourReplicatedCode.lua
│   └── ServerScriptService/
│       └── YourServerCode.lua
└── default.project.json
```

Where `default.project.json` is:

```json
{
  "name": "YourGame",
  "tree": {
    "$className": "DataModel",
    "ServerScriptService": {
      "$ignoreUnknownInstances": true,
      "$path": "src/ServerScriptService"
    },
    "ReplicatedStorage": {
      "$ignoreUnknownInstances": true,
      "$path": "src/ReplicatedStorage"
    }
  }
}
```

And you want to install `KDKit` to `ReplicatedStorage/KDKit`. You can add it as a submodule:

```sh
cd YourGame/src/ReplicatedStorage
git submodule add "https://github.com/KhronosDevelopment/KDKit" KDKit
```

And you're done! Now you can use KDKit:

```lua
local KDKit = require("@game/ReplicatedStorage/KDKit")

print(KDKit.Utils.sum({ 1, 2, 3 }))
```

</details>

> [!NOTE]
> This repository does not use [Wally](https://wally.run/) due to [incompatibilities](https://discord.com/channels/385151591524597761/872225914149302333/1257773007577809027).
