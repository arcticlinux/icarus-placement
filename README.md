# Placement

A UE4SS mod for Icarus. Snapping placement for deployables (cupboards, benches, etc).

- If you set a snap angle for a placeable with R, it is remembered between placements.
- The deployable placement ghost is locked to the placement angle.
- Snapping Resolution - Numpad / steps through 0, 5, 10, 20, 30 and 40
- On/Off - Numpad * to toggle snapping

## Install

Install [UE4SS 4.0.0](https://github.com/UE4SS-RE/RE-UE4SS) for Icarus first.

[Download Zip](https://github.com/arcticlinux/icarus-placement/releases/download/0.1/Placement.zip) and unzip into Icarus\Binaries\Win64\ue4ss\Mods\.

Or can also be installed with [IcarusStarlink](https://github.com/MK-HATERS/IcarusStarlink).

## Settings

Edit Placement\config.lua to change settings:

```lua
return {
    toggle_key = "NumpadMultiply",
    grid_key = "NumpadDivide",
    grid_sizes = { 5, 10, 20, 30, 40 },
}
```

A hotkey can be any key or combination of Ctrl, Shift and Alt and a key, joined by -, for example "Ctrl-Shift-G". Use "" to turn one off. Keys are A to Z, F1 to F12, Insert, Mouse3 to Mouse5, and the number pad (Numpad0 to Numpad9, NumpadDivide, NumpadMultiply, NumpadAdd, NumpadSubtract, NumpadDecimal). May not work for all key combinations (eg. shift numpad keys tend to be treated as the arrow keys in windows). Changes apply the next time the game starts.
