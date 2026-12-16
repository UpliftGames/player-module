# player-module
Packaged formats of Roblox's player scripts for use with Wally.

This repo pulls Roblox's player scripts straight from the latest Roblox Studio build and packages them in a format that is compatible with Wally. It checks for a new version every 12 hours and publishes an update whenever a package's scripts change.

Three packages are published:

| Package | Contains | Lives under |
| --- | --- | --- |
| [`upliftgames/playermodule`](#upliftgamesplayermodule) | The legacy PlayerModule | `StarterPlayer.StarterPlayerScripts` |
| [`upliftgames/playermodule-ias`](#upliftgamesplayermodule-ias) | The PlayerModule built on the Input Action System (IAS) | `StarterPlayer` |
| [`upliftgames/rbxcharactersounds`](#upliftgamesrbxcharactersounds) | The RbxCharacterSounds script | `StarterPlayer.StarterPlayerScripts` |

## Installation

Add the packages you need to your `wally.toml`:

```toml
[dependencies]
PlayerModule = "upliftgames/playermodule@<version>"
PlayerModuleIAS = "upliftgames/playermodule-ias@<version>"
RbxCharacterSounds = "upliftgames/rbxcharactersounds@<version>"
```

Package versions follow Roblox's versions: Roblox `0.751.0.7511587` is published as `751.0.7511587`. A new Roblox version is a new major version, so Wally never upgrades you to a different version of the scripts automatically.

## Package interface

All three packages expose the same interface:

```luau
-- returns the Roblox version the scripts were pulled from
Package.getVersionInfo(): { version: string, guid: string }

-- returns a copy of the packaged script (the PlayerModule or RbxCharacterSounds)
Package.getCopy(): ModuleScript

-- replaces the existing script with the provided copy
Package.replace(copy: ModuleScript)
```

The only difference is where `replace` puts the copy: `StarterPlayer` for the IAS package and `StarterPlayer.StarterPlayerScripts` for the other two.

For example, from a server script that runs before players join:

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PlayerModulePackage = require(ReplicatedStorage.Packages.PlayerModule)

local playerModule = PlayerModulePackage.getCopy()
-- make any changes to the copy here
PlayerModulePackage.replace(playerModule)
```

## upliftgames/playermodule

The legacy PlayerModule (`StarterPlayer.StarterPlayerScripts.PlayerModule`).

By default the legacy `CameraModule` returns an empty table, so there's no way to reach the camera API. This package patches the `CameraModule` so that requiring it returns the real camera API.

The patch only prepends code to the top of the `CameraModule` and never edits a line Roblox wrote, so future Roblox updates are unlikely to break it. The prepended header overrides `setmetatable`. At the time of writing, `CameraModule.new` calls `setmetatable` exactly once, and one of its arguments is the camera API, so the header captures that value and returns it. If `setmetatable` is ever called a different number of times, the patch warns and falls back to the unpatched result.

## upliftgames/playermodule-ias

The current PlayerModule, built on Roblox's Input Action System (`InputContext`, `InputAction` and `InputBinding` instances). Roblox places it directly under `StarterPlayer` (`StarterPlayer.PlayerModule`).

The scripts are not modified. The package reproduces the setup Roblox ships with them:
- `InputSetup` is a server `Script` and `PlayerScriptsLoader` is a `LocalScript`.
- `ServerAuthority.ServerAuthorityServer` and `ServerAuthority.ServerAuthorityClient` are disabled.
- An `InputContexts` folder holds the input contexts, actions and bindings.

This PlayerModule needs no camera patch: on the client, its `CameraModule` already returns the camera API.

## upliftgames/rbxcharactersounds

The script that plays the default character sounds (`StarterPlayer.StarterPlayerScripts.RbxCharacterSounds`). Versions up to `678.0.6780751` were published from [UpliftGames/rbx-character-sounds](https://github.com/UpliftGames/rbx-character-sounds).

Roblox ships `RbxCharacterSounds` as a `LocalScript`. This package ships it as a `ModuleScript` (with `return {}` appended), so it doesn't run on its own: requiring it on the client runs it. The script itself is not modified.

## Where's the source?

To keep the main branch free of automated changes, each package's source is committed to its own release branch:

| Package | Branch | Tags and releases | Release file |
| --- | --- | --- | --- |
| `upliftgames/playermodule` | [`release`](https://github.com/UpliftGames/player-module/tree/release) | `playermodule-legacy-v0.751.0.7511587` | `PlayerModule.rbxm` |
| `upliftgames/playermodule-ias` | [`release-ias`](https://github.com/UpliftGames/player-module/tree/release-ias) | `playermodule-ias-v0.751.0.7511587` | `PlayerModule-IAS.rbxm` |
| `upliftgames/rbxcharactersounds` | [`release-character-sounds`](https://github.com/UpliftGames/player-module/tree/release-character-sounds) | `character-sounds-v0.751.0.7511587` | `RbxCharacterSounds.rbxm` |

Every [GitHub release](https://github.com/UpliftGames/player-module/releases) has the built `.rbxm` attached.

## How it works

The [Lune](https://github.com/lune-org/lune) scripts in [`lune/pull`](https://github.com/UpliftGames/player-module/tree/main/lune/pull) download Roblox's script package for the latest Studio version, extract the scripts and package them as Rojo projects. [release.yml](https://github.com/UpliftGames/player-module/blob/main/.github/workflows/release.yml) runs them on a schedule and publishes each package separately.

To run a pull locally, install the toolchain with [Rokit](https://github.com/rojo-rbx/rokit) (`rokit install`), then run from the repository root:

```sh
lune run pull playermodule-legacy   # upliftgames/playermodule
lune run pull playermodule-ias      # upliftgames/playermodule-ias
lune run pull character-sounds      # upliftgames/rbxcharactersounds
```

The pull writes the package to `src/` and updates `default.project.json` and `wally.toml`. Add `true` after the target name to also check that the running Lune version matches `rokit.toml`.

To publish a release by hand, run the **Release** workflow from the Actions tab. Check **force** to release every package, even those that haven't changed.
