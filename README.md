# Ring menu

A small ring of favourites that opens around the mouse on Windows.

## Set up
1. Install [AutoHotkey v2](https://www.autohotkey.com/).
2. Copy `favourites.example.txt` and name the copy `favourites.txt`.
3. Run `ring-menu.ahk`.

## Use
- By default, hold the left button still to open it. Settings can change this to a side button or the wheel.
- `Ctrl+Alt+Space` always opens it.
- Point at a group and its items fan out. Click one to open it.
- Click outside, right click or press Esc to close.
- Click the gear in the ring for settings.

## Files
- `ring-menu.ahk`: the ring. Sizes and speeds are in `Cfg` at the top.
- `look.ahk` and `look/`: how it is drawn, and its pictures.
- `settings.ahk`: the settings window.
- `favourites.txt` and `settings.ini`: your own list and choices. Git ignores both.
