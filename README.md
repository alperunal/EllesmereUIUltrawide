# EllesmereUI Ultrawide

Ultrawide monitor support for [EllesmereUI](https://www.curseforge.com/wow/addons/ellesmereui), in the style of [ElvUI](https://github.com/tukui-org/ElvUI)'s ultrawide mode.

On a 21:9 or 32:9 screen, EllesmereUI spreads across the full width of the monitor, so your minimap, unit frames and bars end up far out in your peripheral vision. This addon gives the layout a centered **play area** that is the full height of the screen. The default is 16:9. Your whole layout stays inside it, and the sides of the screen are left for the game world.

> This is an unofficial companion addon. It is not made by or affiliated with the EllesmereUI or ElvUI authors.

![EllesmereUI Unlock Mode on retail on a 32:9 monitor: the grid and the layout sit inside the centered play area, and the sides are dimmed](docs/unlock-mode-retail.webp)

*Retail, Unlock Mode on a 32:9 monitor. The layout sits inside the centered play area, and the sides are dimmed.*

![EllesmereUI Unlock Mode on WoW Forever on a 32:9 monitor](docs/unlock-mode.webp)

*The same on WoW Forever.*

Works on **retail** and on **WoW Forever**, which uses the same client version range as EllesmereUI.

## Features

- **Centered play area**: a 16:9 area by default. You can pick another aspect ratio or a fixed width in pixels.
- **Screen edges follow the area**: in Unlock Mode, anything you link to a screen edge (left, right, top, bottom) now uses the edge of the play area instead of the edge of your monitor.
- **Elements stay inside**: anything EllesmereUI places on screen is pushed sideways into the play area if it would sit outside it. An element at the far right of a 32:9 screen lands on the area's right edge.
  - This only happens while Unlock Mode is closed, so it never fights your dragging.
  - When you close Unlock Mode, anything you left outside is pulled back in.
  - Your EllesmereUI saved positions are never rewritten by this addon. Turn it off and everything goes back to where it was.
- **Unlock Mode shows the area**: the grid only covers the play area, the sides are dimmed, and the area's edges are drawn in your EllesmereUI accent color.
- **Follows your screen**: it updates on resolution, window size and UI scale changes. If one happens during combat, the layout is reapplied when combat ends.
- **No effect on normal screens**: if your screen isn't wider than the area, the addon does nothing.

## Requirements

- [EllesmereUI](https://www.curseforge.com/wow/addons/ellesmereui) (required dependency)

## Installation

1. Download the latest release, or clone this repository.
2. Put the folder in your AddOns directory so the path looks like this:
   ```
   World of Warcraft\_retail_\Interface\AddOns\EllesmereUIUltrawide\EllesmereUIUltrawide.toc
   ```
   Use your client's folder in place of `_retail_` if you play another one.
   The folder must be named exactly `EllesmereUIUltrawide`. If you downloaded a ZIP from GitHub, rename `EllesmereUIUltrawide-main` to `EllesmereUIUltrawide`.
3. Restart the game, or `/reload` if it was already running.

It's on by default with a 16:9 area. Open EllesmereUI's Unlock Mode to see the area.

## Commands

Use `/euiuw` or `/ultrawide`.

| Command | What it does |
| --- | --- |
| `/euiuw` | Show the command list |
| `/euiuw on` / `off` | Turn ultrawide support on or off |
| `/euiuw ratio 16:9` | Set the area's aspect ratio. Presets: `16:9`, `16:10`, `21:9`, `4:3`, `32:9`. Any `W:H` works too |
| `/euiuw width 2560` | Fix the area at a width in screen pixels. `0` goes back to using the ratio |
| `/euiuw clamp on` / `off` | Turn the "keep elements inside the area" behavior on or off |
| `/euiuw show` | Toggle an outline of the area when Unlock Mode is closed |
| `/euiuw dim 0.55` | How dark the sides are in Unlock Mode (`0` to `1`) |
| `/euiuw status` | Show the current settings and the area's size |

Settings are saved account-wide in `EllesmereUIUltrawideDB`.

### Examples

A 32:9 (5120×1440) monitor where you want the UI in the middle 2560 pixels:

```
/euiuw width 2560
```

A 21:9 area on a 32:9 monitor:

```
/euiuw ratio 21:9
```

## How it works

EllesmereUI saves positions as offsets from the center of the screen, and places elements through one shared helper. This addon:

1. Creates a frame, `EllesmereUIUltrawideArea`, centered on the screen at the chosen width and the full screen height.
2. Re-anchors EllesmereUI's four Screen Edge anchor targets to that frame's edges, then refreshes everything linked to them.
3. Wraps the shared placement helper so every placement relative to the screen is shifted sideways into the area. The shift doesn't change frames that are already inside, and it is skipped for frames parked off screen on purpose.
4. In Unlock Mode, trims the grid to the area and draws the dimmed sides and the area's edges.

Other addons can read the area with:

```lua
local active, left, width = EllesmereUI.GetUltrawideArea()
-- or anchor to the frame directly: EllesmereUIUltrawideArea / EllesmereUI.UltrawideArea
```

## Known limitations

- **Chat window**: the addon doesn't move it. EllesmereUI's chat keeps its own guard that puts chat back at its saved spot, so moving it from outside causes a tug of war. Drag chat into the area once in Unlock Mode and it stays there.
- **Blizzard frames EllesmereUI doesn't place**: the default tooltip spot, error messages, alerts and similar frames still use the full screen.
- **Micro Menu and Bag Bar on retail**: EllesmereUI only controls whether these show. Blizzard's Edit Mode decides where they go, so the addon can't move them. Move them into the play area once in Blizzard's Edit Mode (Esc → Edit Mode).
- **Elements placed directly by modules**: an EllesmereUI module that places a frame itself, without going through the shared helper, isn't kept inside the area. Position it once in Unlock Mode.
- **Grid trimming** finds EllesmereUI's private grid frame by its internal field names. If an EllesmereUI update renames them, the grid goes back to full screen. Everything else keeps working.

## Reporting issues

Please open an issue and include:

- your resolution and UI scale
- the output of `/euiuw status`
- your EllesmereUI version
- any Lua errors (BugSack/BugGrabber make these easy to copy)

## Credits

- Made by [alperunal](https://github.com/alperunal).
- [EllesmereUI](https://www.curseforge.com/wow/addons/ellesmereui) by Ellesmere, the UI this extends.
- [ElvUI](https://github.com/tukui-org/ElvUI) by the Tukui team, whose ultrawide support inspired this addon.
