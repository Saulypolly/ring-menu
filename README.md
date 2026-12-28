# Ring menu

https://github.com/user-attachments/assets/7a8e524b-ea9f-4bd0-8bfa-efa40f6dd7c7

I wanted a widget on my mouse that opens my favourite things. The one I liked felt too heavy for that, so I made a small one.

Press a button and a ring opens around the mouse. Click what you want and it opens. If it is already open, the ring takes you to it.

It runs on Windows with AutoHotkey.

## Set it up
1. Install [AutoHotkey v2](https://www.autohotkey.com/).
2. Copy `favourites.example.txt` and name the copy `favourites.txt`. This is your list.
3. Run `ring-menu.ahk`.

## Use it
- Hold the left button still and the ring opens. You can change this to a side button or the wheel in settings.
- `Ctrl+Alt+Space` opens it too, even in fullscreen.
- Some slices are groups. Point at one and its items fan out.
- The Windows slice shows what is open, last used first. Apps already on your ring are left out. Click one to jump to it.
- Click the Windows slice itself to go back to the last window you used. The last spot in the fan opens the Alt+Tab screen when there is more to show.
- Got an older list? Open settings, press Add and pick Open windows.
- Click outside the ring, right click or press Esc to close it.
- The gear at the bottom of the middle opens settings. Add things there, remove them, move them, group them.

## The files
- `ring-menu.ahk` is the ring. Sizes and speeds are at the top.
- `look.ahk` and the `look` folder are how it is drawn.
- `settings.ahk` is the settings window.
- `windows.ahk` finds the windows you have open.
- `favourites.txt` and `settings.ini` are yours. They stay on your PC and never go to Git.
