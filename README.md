# Speedometer

Speedometer is a World of Warcraft: Forever addon that records how the
character spends time and displays the current movement speed in a floating
panel.

> **Status:** Alpha / pre-release

The addon is being prepared for an initial public Alpha. Behavior, supported
transport routes, commands, and saved-data formats may still change.

## Features

- Current movement speed display.
- Time tracking by category:
  - combat;
  - ghost/death;
  - bank, merchant, auction, and mail;
  - crafting and gathering;
  - transport, flying, and traveling;
  - eating, resting, and idle.
- Per-character statistics stored through Foundry-1.0.
- English and Spanish localization.
- Optional forced-category mode for testing:

```text
/speed force <category>
/speed force off
```

- Minimap button and movable panel.
- Transport detection helper based on WoW APIs and verified station
  coordinates.

## Requirements

- World of Warcraft: Forever.
- Foundry-1.0, installed and enabled as a standalone addon.

The dependency is declared in `Speedometer.toc`. Speedometer uses the
`SpeedometerDB` SavedVariables namespace.

## Installation

1. Copy the `Speedometer` folder into the client's `Interface\AddOns`
   directory.
2. Install and enable `Foundry-1.0`.
3. Enable Speedometer from the character-selection AddOns menu.
4. Reload the UI with `/reload` after updating files.

## Commands

```text
/speed
/speed show
/speed hide
/speed reset
/speed resetpos
/speed debugspell
/speed force <category>
/speed force off
/speed compare <character>
/speed compare off
/speed lang <auto|en|es>
```

Use `/speed` without arguments to display a summary of the current
character's statistics. Use `/speed help` to display the localized command
help. The comparison pilot uses the current character as A and a saved
character as B.

## Project structure

```text
Speedometer.lua          Main addon logic, UI, tracking, and commands
Modules/Utils.lua        Shared safety, formatting, and utility helpers
Modules/Transport.lua    Isolated transport detection helper
Data/TransportData.lua   Station and route data
Locales/                 Localization files
Libs/                    Bundled libraries and Foundry-1.0
Speedometer.toc          Addon metadata and load order
```

## Transport detection

Transport detection currently combines:

- `UnitOnTaxi`;
- `UnitInVehicle`;
- proximity to known transport stations using map coordinates.

The station radius is currently a normalized approximation. Ship and
zeppelin routes are being validated in-game. Deeprun Tram detection is
intentionally postponed until the other transport types are stable.

## Development validation

The project does not currently have an automated test environment for the WoW
client. Lua syntax can be checked with the available Lua interpreter:

```text
lua -e "assert(loadfile('Modules/Utils.lua'))"
lua -e "assert(loadfile('Modules/Transport.lua'))"
lua -e "assert(loadfile('Speedometer.lua'))"
```

Functional validation must be performed in the game client, including UI
reloads, category changes, saved-data loading, and transport journeys.

## Third-party software and data

### Foundry-1.0

Speedometer uses Foundry-1.0 as its database and addon-platform library.
Foundry-1.0 is included under `Libs/Foundry-1.0` and is distributed with its
original [MIT license](Libs/Foundry-1.0/LICENSE).

Other bundled libraries retain their own original notices and licenses.

### Transport data

`Data/TransportData.lua` contains transport station and route data adapted from
the following projects and datasets:

- OneForAll transport landmark data;
- Azeroth Tripview route identifiers and related transport data.

The data file contains an attribution notice. The original project licenses
and attribution requirements must be preserved when redistributing this data.
Some source data is distributed under GPL-3.0 or compatible terms; the exact
source notices should be included and reviewed before the first public
release.

### Project license

The Speedometer project does not yet include a top-level `LICENSE` file.
Before publishing the Alpha, the project owner must choose and add a license
for the original Speedometer code. That license must be compatible with the
obligations of the third-party code and data included in the distribution.

## Roadmap

- Validate ships and zeppelins in-game.
- Improve station-coordinate accuracy using map dimensions and yard
  conversion where useful.
- Revisit Deeprun Tram detection.
- Complete third-party attribution and top-level licensing.
- Publish an initial Alpha package and release notes.
