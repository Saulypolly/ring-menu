#Requires AutoHotkey v2.0
#SingleInstance Force
#Include look.ahk
#Include settings.ahk
#Include windows.ahk
; Ring menu: opens your favourites in a ring around the mouse.
; Edit favourites.txt to change what is in it.

; ---------- Settings ----------
class Cfg {
    static MouseKey := ""              ; set by the settings window
    static BackupKey := "^!Space"      ; Ctrl + Alt + Space
    static HoldMs := 450               ; set by the settings window. 0 = off
    static HoldSlop := 5               ; moving further than this counts as a drag
    ; Apps where holding left does real work, so a long press is ignored there
    static NoHold := "^(blender|UnrealEditor|UE4Editor|krita|Photoshop|RobloxStudioBeta|RobloxPlayerBeta)\.exe$"
    static MaxItems := 16              ; slices on the ring
    static KidSize := 0.94             ; icons in a fan, against icons on the ring
    static MaxKids := 8                ; items in one group
    static Slack := 8                  ; this close to the edge still counts as inside
    static FanIn := 1.035, FanOut := 1.345, FanIcon := 1.19   ; the fan of a group, as parts of the disc
    static Small := { disc: 150, icon: 118, name: 19 }    ; up to 8 items: disc size, icon distance, name size
    static Large := { disc: 182, icon: 143, name: 23 }    ; 9 items or more
    static AppIcon := 32               ; size of real app icons
    static HubR := 46                  ; middle circle, moving inside it picks nothing
    static GearY := 58, GearR := 16    ; the gear: how far below the middle, and how big its click area is
    static IconSize := 27
    static OpenMs := 80                ; fade in
    static Glide := 20                 ; how fast things follow the mouse, in ms. Smaller = snappier
    static Inner := 0.565              ; inner edge of the band, as part of the disc
    static Dim := 0xFFA9A294           ; line icons at rest
    static Ink := 0xFF14110E           ; line icons on the lit slice
    static Bone := 0xFFE9E2D2          ; the name in the middle
    static Lamp := 0xFFB054            ; warm lamp colour, no alpha
}

Icons := Map("folder", 0xE8B7, "download", 0xE896, "picture", 0xE8B9, "video", 0xE714
    , "music", 0xE8D6, "web", 0xE774, "game", 0xE7FC, "calculator", 0xE8EF, "note", 0xE70B
    , "mail", 0xE715, "settings", 0xE713, "star", 0xE734, "camera", 0xE722, "brush", 0xE771
    , "code", 0xE943, "chat", 0xE8BD, "mute", 0xE74F, "sound", 0xE767, "play", 0xE768
    , "next", 0xE893, "previous", 0xE892, "mic", 0xE720, "micoff", 0xF781, "windows", 0xE7C4)

DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
CoordMode "Mouse", "Screen"
A_IconTip := "Ring menu"
A_TrayMenu.Insert("1&", "Settings", (*) => Settings.Show())
A_TrayMenu.Default := "Settings"
A_TrayMenu.Insert("2&", "Edit favourites", (*) => Run('notepad.exe "' A_ScriptDir '\favourites.txt"'))

Prefs.Read()
Ring.Init()
Windows.Watch()
try Look.Ready(Ring.Load())            ; get the icons ready now, so the first open is quick
Keys.Bind()
HotIf Keys.shut
Hotkey "~LButton", (*) => Hold.Down()
HotIf Keys.isOpen
Hotkey "*LButton", (*) => Ring.Pick()
Hotkey "*LButton Up", (*) => Hold.Up()
Hotkey "*RButton", (*) => Ring.Close()
Hotkey "Esc", (*) => Ring.Close()
HotIf
Hotkey Cfg.BackupKey, (*) => Ring.open ? Ring.Close() : Ring.Show()

; Opens the ring when the left button is held still.
class Hold {
    static id := 0, fromHold := false

    static Down() {
        if !Cfg.HoldMs
            return
        MouseGetPos &x, &y, &win
        this.x := x, this.y := y, this.t := A_TickCount, this.fromHold := false
        if this.Allowed(x, y, win)
            SetTimer this.Check, 15
    }

    static Allowed(x, y, win) {
        if !(A_Cursor ~= "^(Arrow|IBeam)$")    ; links, resize edges, brushes, hidden pointers
            return false
        try {
            if WinGetProcessName(win) ~= "i)" Cfg.NoHold || WinGetPID(win) = ProcessExist()
                return false
            ; 1 = inside the window. Anything else is a scrollbar, title bar or close button.
            hit := 0
            DllCall("SendMessageTimeoutW", "ptr", win, "uint", 0x84, "ptr", 0
                , "ptr", (y & 0xFFFF) << 16 | (x & 0xFFFF), "uint", 2, "uint", 50, "ptr*", &hit)
            return hit = 1
        }
        return false
    }

    static Check := () => Hold.Poll()

    static Poll() {
        MouseGetPos &x, &y, &win, &ctl, 2
        lim := Cfg.HoldSlop * A_ScreenDPI / 96
        if Ring.open || !GetKeyState("LButton") || Abs(x - this.x) > lim || Abs(y - this.y) > lim
            return SetTimer(this.Check, 0)
        if A_TickCount - this.t < Cfg.HoldMs
            return
        SetTimer this.Check, 0
        if IsFullscreen() || !(A_Cursor ~= "^(Arrow|IBeam)$")
            return
        ; Let go of whatever is under the pointer without clicking it.
        DllCall("SendMessageTimeoutW", "ptr", ctl || win, "uint", 0x1F, "ptr", 0, "ptr", 0, "uint", 2, "uint", 50, "ptr*", 0)
        SendEvent "{Blind}{LButton Up}"
        Ring.Show()
        this.fromHold := Ring.open
    }

    static Up() {
        if this.fromHold
            Ring.Released()
        this.fromHold := false
    }
}

; Leaves the mouse alone in fullscreen games and videos.
IsFullscreen() {
    try {
        id := WinExist("A")
        if !id || WinGetClass(id) ~= "^(Progman|WorkerW)$" || (WinGetStyle(id) & 0xC00000)
            return false
        WinGetPos &x, &y, &w, &h, id
        m := MonitorAt(x + w // 2, y + h // 2)
        return x <= m.L && y <= m.T && x + w >= m.R && y + h >= m.B
    }
    return false
}

MonitorAt(x, y) {
    mon := DllCall("MonitorFromPoint", "int64", (y << 32) | (x & 0xFFFFFFFF), "uint", 2, "ptr")
    mi := Buffer(40, 0), NumPut("uint", 40, mi)
    DllCall("GetMonitorInfoW", "ptr", mon, "ptr", mi)
    dpi := 96
    DllCall("shcore\GetDpiForMonitor", "ptr", mon, "int", 0, "uint*", &dpi, "uint*", &dy := 0)
    n := (o) => NumGet(mi, o, "int")
    return { L: n(4), T: n(8), R: n(12), B: n(16), wL: n(20), wT: n(24), wR: n(28), wB: n(32), scale: dpi / 96 }
}

; Real app icons, asked from Windows once and kept.
class AppIcon {
    static cache := Map()

    static Get(src) {
        if !this.cache.Has(src) {
            img := 0
            try img := this.Read(src)
            if !img                            ; not found yet: show a star and try again next time
                return 0
            this.cache[src] := img
        }
        return this.cache[src]
    }

    static Read(src) {
        if src ~= "i)\.png$" {
            DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", src, "ptr*", &img := 0)
            return img
        }
        iid := Buffer(16)
        DllCall("ole32\CLSIDFromString", "wstr", "{bcc18b79-ba16-442f-80c4-8a59c30c463b}", "ptr", iid)
        if DllCall("shell32\SHCreateItemFromParsingName", "wstr", src, "ptr", 0, "ptr", iid, "ptr*", &item := 0)
            return 0
        bad := ComCall(3, item, "int64", (96 << 32) | 96, "uint", 4, "ptr*", &hbm := 0, "int")
        ObjRelease(item)
        if bad
            return 0
        ds := Buffer(104, 0)
        if DllCall("GetObjectW", "ptr", hbm, "int", 104, "ptr", ds) < 104
            return 0
        w := NumGet(ds, 4, "int"), h := NumGet(ds, 8, "int"), row := NumGet(ds, 12, "int"), bits := NumGet(ds, 24, "ptr")
        if NumGet(ds, 40, "int") > 0           ; stored upside down
            bits += row * (h - 1), row := -row
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", w, "int", h, "int", row, "int", 0xE200B, "ptr", bits, "ptr*", &img := 0)
        return img                             ; hbm stays alive because img reads from it
    }
}

; Quick actions: things to do, not things to open. Written as do:mute in favourites.txt.
; The microphone Windows uses. Both the normal one and the one for calls, which can differ.
class Mic {
    static Each(fn) {
        list := ComObject("{BCDE0395-E52F-467C-8E3D-C4579291692E}", "{A95664D2-9614-4F35-A746-DE8DB63617E6}")
        id := Buffer(16), DllCall("ole32\CLSIDFromString", "wstr", "{5CDF2C82-841E-4546-9722-0CF74078229A}", "ptr", id)
        for role in [0, 2] {
            ComCall(4, list, "int", 1, "int", role, "ptr*", dev := ComValue(13, 0))
            ComCall(3, dev, "ptr", id, "uint", 23, "ptr", 0, "ptr*", vol := ComValue(13, 0))
            fn(vol)
        }
    }

    ; Only "muted" when both are, so one click always silences you.
    static Muted() {
        all := true
        this.Each(Look1)
        return all
        Look1(vol) {
            ComCall(15, vol, "int*", &off := 0)
            all := all && off
        }
    }

    static Mute(off) => this.Each((vol) => ComCall(14, vol, "int", off, "ptr", 0))
}

class Action {
    static keys := Map("do:mute", "{Volume_Mute}", "do:play", "{Media_Play_Pause}"
        , "do:next", "{Media_Next}", "do:previous", "{Media_Prev}"
        , "do:windows", "^!{Tab}")          ; the Alt+Tab screen, and it stays open

    static Do(target) {
        if StrLower(target) = "do:mic" {
            try Mic.Mute(off := !Mic.Muted()), Ring.Say(off ? "Mic is off" : "Mic is on")
            catch
                Ring.Say("Could not reach the microphone")
            return true
        }
        if !this.keys.Has(StrLower(target))
            return false
        Send this.keys[StrLower(target)]
        return true
    }

    ; Mute shows what a click will do right now.
    static Label(it) {
        if StrLower(it.target) = "do:mic" {
            off := false
            try off := Mic.Muted()
            it.name := off ? "Unmute mic" : "Mute mic"
            it.glyph := Chr(Icons[off ? "micoff" : "mic"])
            return
        }
        if StrLower(it.target) != "do:mute"
            return
        off := 0
        try off := SoundGetMute()
        it.name := off ? "Unmute" : "Mute"
        it.glyph := Chr(off ? Icons["mute"] : Icons["sound"])
    }
}

; Finds a window the app already has open, newest first, and brings it to the front.
class OpenApp {
    static Jump(item) {
        win := 0
        try win := this.Find(item)
        if !win
            return false
        try {
            if WinGetMinMax(win) = -1
                WinRestore win
            WinActivate win
            return true
        }
        return false
    }

    static Find(item) {
        if RegExMatch(item.target, "i)^shell:AppsFolder\\(.+)$", &m)
            return this.First((win) => this.SameApp(win, m[1]))
        if item.exe != ""                      ; games: the icon path names the program
            return this.First((win) => WinGetProcessName(win) = item.exe)
        if item.target ~= "i)^shell:" || DirExist(item.target)
            return this.Folder(item.target)
        return 0
    }

    static First(test) {
        for win in WinGetList() {
            try {
                if WinGetTitle(win) = "" || WinGetExStyle(win) & 0x80 || this.Cloaked(win)
                    continue
                if test(win)
                    return win
            }
        }
        return 0
    }

    static Cloaked(win) {                      ; sleeping Store apps and other virtual desktops
        DllCall("dwmapi\DwmGetWindowAttribute", "ptr", win, "uint", 14, "uint*", &c := 0, "uint", 4)
        return c
    }

    static SameApp(win, id) {
        for has in [this.WindowId(win), this.ProcessId(win)]
            if has != "" && (has = id || InStr(has, id ".UserData.") = 1)
                return true
        return false
    }

    static WindowId(win) {
        iid := Buffer(16), key := Buffer(20), v := Buffer(24, 0)
        DllCall("ole32\CLSIDFromString", "wstr", "{886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99}", "ptr", iid)
        DllCall("ole32\CLSIDFromString", "wstr", "{9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3}", "ptr", key)
        NumPut("uint", 5, key, 16)
        if DllCall("shell32\SHGetPropertyStoreForWindow", "ptr", win, "ptr", iid, "ptr*", &store := 0)
            return ""
        ComCall(5, store, "ptr", key, "ptr", v), ObjRelease(store)
        id := NumGet(v, "ushort") = 31 ? StrGet(NumGet(v, 8, "ptr"), "UTF-16") : ""
        DllCall("ole32\PropVariantClear", "ptr", v)
        return id
    }

    static ProcessId(win) {
        h := DllCall("OpenProcess", "uint", 0x1000, "int", 0, "uint", WinGetPID(win), "ptr")
        if !h
            return ""
        n := 256, b := Buffer(512, 0)
        bad := DllCall("GetApplicationUserModelId", "ptr", h, "uint*", &n, "ptr", b)
        DllCall("CloseHandle", "ptr", h)
        return bad ? "" : StrGet(b, "UTF-16")
    }

    static Folder(target) {
        sh := ComObject("Shell.Application"), want := sh.NameSpace(target).Self.Path
        for w in sh.Windows
            try if w.Document.Folder.Self.Path = want
                return w.HWND
        return 0
    }
}

; Finds a tab that is already open in Chrome and jumps to it.
class ChromeTab {
    static Open(site) {
        try {
            loop 2 {                           ; Chrome can need a moment the first time it is asked
                seen := 0
                for win in WinGetList("ahk_class Chrome_WidgetWin_1 ahk_exe chrome.exe")
                    if this.InWindow(win, site, &seen)
                        return true
                if seen
                    break
                Sleep 150
            }
        }
        return false
    }

    static InWindow(win, site, &seen) {
        static uia := ComObject("{ff48dba4-60ef-4201-aa87-54103eef594e}", "{30cbe57d-d9d0-452a-ab13-7ac5ac4825ee}")
        static isTab := this.TabRule(uia)
        ComCall(6, uia, "ptr", win, "ptr*", &root := 0)                        ; ElementFromHandle
        ComCall(6, root, "int", 4, "ptr", isTab, "ptr*", &tabs := 0)           ; FindAll
        ObjRelease(root)
        ComCall(3, tabs, "int*", &n := 0), seen += n, done := false
        loop n {
            ComCall(4, tabs, "int", A_Index - 1, "ptr*", &tab := 0)
            ComCall(23, tab, "ptr*", &b := 0)                                  ; name
            name := b ? StrGet(b, "UTF-16") : ""
            DllCall("oleaut32\SysFreeString", "ptr", b)
            if this.Matches(name, site) {
                ComCall(16, tab, "int", 10010, "ptr*", &pat := 0)              ; "can be selected"
                sel := ComObjQuery(pat, "{a8efa66a-0fda-421a-9194-38021f3578ea}")
                ObjRelease(pat), ComCall(3, sel)
                if WinGetMinMax(win) = -1
                    WinRestore win
                WinActivate win
                done := true
            }
            ObjRelease(tab)
            if done
                break
        }
        ObjRelease(tabs)
        return done
    }

    static TabRule(uia) {
        v := Buffer(24, 0), NumPut("ushort", 3, v), NumPut("int", 50019, v, 8)
        ComCall(23, uia, "int", 30003, "ptr", v, "ptr*", &rule := 0)
        return rule
    }

    ; "Song - YouTube - Audio playing" is YouTube. "YouTube Studio" and a Google search for it are not.
    static Matches(name, site) => !InStr(name, " - Google Search")
        && name ~= "(^(\(\d+\) )?| - )\Q" site "\E( - |$)"
}

class Ring {
    static open := false, busy := false, gear := false, items := [], sel := 0, kid := 0, fan := 0, fanT := 0, main := 0, kidHeat := [], kidAng := 0, heat := [], glow := 0, ang := 0

    static Init() {
        DllCall("LoadLibrary", "str", "gdiplus")
        si := Buffer(24, 0), NumPut("uint", 1, si)
        DllCall("gdiplus\GdiplusStartup", "ptr*", &tok := 0, "ptr", si, "ptr", 0)
        this.gui := Gui("-Caption +AlwaysOnTop +ToolWindow +E0x80000 +E0x20 +E0x8000000", "RingMenu")
        this.tick := ObjBindMethod(this, "Frame")
        this.iconFont := this.Family("Segoe Fluent Icons") || this.Family("Segoe MDL2 Assets")
        this.textFont := this.Family("Palatino Linotype") || this.Family("Georgia")
        DllCall("gdiplus\GdipStringFormatGetGenericTypographic", "ptr*", &base := 0)
        DllCall("gdiplus\GdipCloneStringFormat", "ptr", base, "ptr*", &f := 0)
        DllCall("gdiplus\GdipSetStringFormatAlign", "ptr", f, "int", 1)
        DllCall("gdiplus\GdipSetStringFormatLineAlign", "ptr", f, "int", 1)
        this.fmt := f
    }

    static Family(name) {
        fam := 0
        DllCall("gdiplus\GdipCreateFontFamilyFromName", "wstr", name, "ptr", 0, "ptr*", &fam)
        return fam
    }

    ; A line starting with "- " belongs to the group above it.
    static Load(all := false) {
        list := [], group := 0
        for line in StrSplit(FileRead(A_ScriptDir "\favourites.txt", "UTF-8"), "`n", "`r") {
            line := Trim(line)
            if line = "" || SubStr(line, 1, 1) = "#"
                continue
            inside := SubStr(line, 1, 2) = "- "
            p := StrSplit(inside ? SubStr(line, 3) : line, "|", " `t")
            if p.Length < 2
                continue
            if p[2] = "group" && !inside {
                list.Push(group := this.Group(p[1]))
                continue
            }
            it := this.Item(p[1], p[2], p.Length > 2 ? p[3] : "star", p.Length > 3 ? p[4] : "")
            if inside && group
                group.kids.Push(it)
            else
                list.Push(it), group := 0
        }
        if all
            return list
        out := []                              ; the ring leaves out empty groups and anything over the limit
        for it in list {
            if it.kids && !it.kids.Length || out.Length = Cfg.MaxItems
                continue
            if it.kids && it.kids.Length > Cfg.MaxKids
                it.kids.Length := Cfg.MaxKids
            out.Push(it)
        }
        return out
    }

    static Group(name) => { name: name, target: "group", icon: "", tab: "", glyph: Chr(0xE8B7), exe: "", img: 0, kids: [] }

    static Item(name, target, icon, tab := "") {
        key := StrLower(icon)
        src := key = "app" ? target : InStr(key, "\") ? icon : ""
        if SubStr(src, 1, 6) = "icons\"        ; pictures kept next to this script
            src := A_ScriptDir "\" src
        return { name: name, target: target, icon: icon, tab: tab, glyph: Chr(Icons.Get(key, 0xE734))
            , exe: src ~= "i)\.exe$" ? RegExReplace(src, ".*\\") : "", img: src = "" ? 0 : AppIcon.Get(src), kids: 0 }
    }

    ; A second press while it is still getting ready is ignored. It used to leave a dead ring on screen.
    static Show() {
        if this.open || this.busy
            return
        this.busy := true
        try this.Start()
        finally
            this.busy := false
    }

    static Start() {
        try this.items := this.Load()
        catch
            this.items := []
        if this.items.Length < 2
            return this.Say("Ring menu: favourites.txt needs at least 2 lines")
        for it in this.items
            if Windows.Is(it)
                it.kids := Windows.List(this.items)
        MouseGetPos &mx, &my
        m := MonitorAt(mx, my), this.S := m.scale
        this.L := this.items.Length > 8 ? Cfg.Large : Cfg.Small
        pad := Round((Look.Fans(this.items) ? this.L.disc * Cfg.FanOut + 4 : this.L.disc + 6) * this.S)
        this.cx := Max(m.wL + pad, Min(mx, m.wR - pad))
        this.cy := Max(m.wT + pad, Min(my, m.wB - pad))
        if this.cx != mx || this.cy != my      ; near an edge: bring the pointer to the middle
            DllCall("SetCursorPos", "int", this.cx, "int", this.cy)
        for it in this.items {
            Action.Label(it)
            if it.kids
                for k in it.kids
                    Action.Label(k)
        }
        this.kid := 0, this.fan := 0, this.fanT := 0, this.main := 0, this.kidHeat := []
        this.sel := 0, this.gear := false, this.glow := 0, this.heat := []
        for _ in this.items
            this.heat.Push(0.0)
        this.MakeCanvas(Round(Look.Half(this.items, this.L) * 2 * this.S))
        Look.Fit(this.S, this.items, this.L)   ; any slow work happens before it counts as open
        Critical                               ; from here nothing may cut in until it is on screen
        this.open := true, this.t0 := this.Now(), this.last := this.t0, this.dirty := true
        this.Frame()
        this.gui.Show("NA")
        SetTimer this.tick, 10
    }

    ; Hold, move, let go also picks. Letting go in the middle or on the gear leaves the ring open.
    static Released() {
        if this.Aim().i
            this.Pick()
    }

    static Close() {
        this.open := false
        SetTimer this.tick, 0
        this.gui.Hide()
        this.FreeCanvas()
    }

    static Pick() {
        at := this.Aim(), gear := this.OnGear()
        if at.i && this.items[at.i].kids && !at.k {
            if !Windows.Is(this.items[at.i])               ; on the group itself: keep it open
                return
            this.Close()                                   ; on Windows itself: back to the last one, like a quick Alt+Tab
            return Windows.Go(Windows.Last())
        }
        this.Close()
        if gear
            return Settings.Show()
        if !at.i
            return
        item := at.k ? this.items[at.i].kids[at.k] : this.items[at.i]
        if item.HasOwnProp("win")
            return Windows.Go(item)
        if Action.Do(item.target)
            return
        if item.tab != "" && ChromeTab.Open(item.tab)
            return
        if OpenApp.Jump(item)
            return
        try Run(item.target)
        catch
            this.Say("Could not open " item.name)
    }

    static Say(msg) {
        ToolTip msg
        SetTimer () => ToolTip(), -2500
    }

    static OnGear() {
        MouseGetPos &x, &y
        return this.GearAt((x - this.cx) / this.S, (y - this.cy) / this.S)
    }

    static GearAt(dx, dy) => dx ** 2 + (dy - Cfg.GearY) ** 2 < Cfg.GearR ** 2

    static Aim() {
        MouseGetPos &x, &y
        return this.At((x - this.cx) / this.S, (y - this.cy) / this.S)
    }

    ; What a spot points to. i = slice (0 = the middle, or outside the ring), k = item in that slice's fan (0 = none).
    static At(dx, dy) {
        far := Sqrt(dx * dx + dy * dy), disc := this.L.disc, none := { i: 0, k: 0 }
        if far < Cfg.HubR || this.GearAt(dx, dy) || far > disc * Cfg.FanOut + Cfg.Slack
            return none
        n := this.items.Length, step := 360 / n
        a := Mod(DllCall("msvcrt\atan2", "double", dx, "double", -dy, "cdecl double") * 57.29578 + 360, 360)
        i := Mod(Round(a / step), n) + 1
        if far <= disc * (this.fan ? 0.9 : 1)
            return { i: i, k: 0 }
        ; A wide fan reaches over its neighbours, so cutting the corner is fine.
        if this.fan && this.InFan(a, this.fan, step)
            i := this.fan
        if this.items[i].kids && far > disc && this.InFan(a, i, step) {
            m := this.items[i].kids.Length
            return { i: i, k: Max(1, Min(m, Floor(this.Off(a, i, step) / this.KidStep() + m / 2) + 1)) }
        }
        return far <= disc + Cfg.Slack ? { i: i, k: 0 } : none
    }

    static InFan(a, i, step) => Abs(this.Off(a, i, step)) <= this.items[i].kids.Length * this.KidStep() / 2 + 5
    static Off(a, i, step) => Mod(a - (i - 1) * step + 540, 360) - 180
    static KidStep() => 52 / (this.L.disc * Cfg.FanIcon) * 57.29578
    static KidAngle(i, k) => (i - 1) * 360 / this.items.Length + (k - (this.items[i].kids.Length + 1) / 2) * this.KidStep()

    ; A finer clock than A_TickCount, which only moves every 16 ms.
    static Now() {
        static f := (DllCall("QueryPerformanceFrequency", "int64*", &q := 0), q / 1000)
        DllCall("QueryPerformanceCounter", "int64*", &c := 0)
        return c / f
    }

    static Frame() {
        Critical                               ; closing halfway through a drawing would pull the canvas away
        if !this.open {
            SetTimer(this.tick, 0), this.gui.Hide()
            return
        }
        now := this.Now(), k := 1 - Exp(-(now - this.last) / Cfg.Glide), this.last := now
        at := this.Aim(), s := at.i
        if s != this.sel || at.k != this.kid
            this.sel := s, this.kid := at.k, this.dirty := true
        open := s && this.items[s].kids ? s : 0
        if open != this.fan {
            this.fan := open, this.fanT := 0, this.kidHeat := []
            if open
                for _ in this.items[open].kids
                    this.kidHeat.Push(0.0)
        }
        if this.gear != on := this.OnGear()
            this.gear := on, this.dirty := true
        moving := now - this.t0 < Cfg.OpenMs + 40
        if s {
            goal := (s - 1) * 360 / this.items.Length
            if this.glow < 0.03
                this.ang := goal
            d := Mod(goal - this.ang + 540, 360) - 180
            this.ang += d * k
            moving := moving || Abs(d) > 0.3
        }
        d := (s ? 1 : 0) - this.glow, this.glow += d * k
        moving := moving || Abs(d) > 0.01
        d := (s && !at.k ? 1 : 0) - this.main, this.main += d * k
        moving := moving || Abs(d) > 0.01
        if this.fan {
            d := 1 - this.fanT, this.fanT += d * k * 0.8
            moving := moving || d > 0.01
            for i, h in this.kidHeat {
                d := (i = at.k ? 1 : 0) - h, this.kidHeat[i] := h + d * k
                moving := moving || Abs(d) > 0.01
            }
        }
        for i, h in this.heat {
            d := (i = s && !at.k ? 1 : 0) - h, this.heat[i] := h + d * k
            moving := moving || Abs(d) > 0.01
        }
        if moving || this.dirty
            this.Draw(Min(1, (now - this.t0) / Cfg.OpenMs))
        this.dirty := moving
    }

    static MakeCanvas(px) {
        this.FreeCanvas()
        this.px := px := Look.Even(px)
        bi := Buffer(40, 0)
        NumPut("uint", 40, "int", px, "int", -px, "ushort", 1, "ushort", 32, bi)
        this.dc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
        this.bmp := DllCall("CreateDIBSection", "ptr", 0, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
        this.old := DllCall("SelectObject", "ptr", this.dc, "ptr", this.bmp, "ptr")
        DllCall("gdiplus\GdipCreateFromHDC", "ptr", this.dc, "ptr*", &g := 0)
        DllCall("gdiplus\GdipSetSmoothingMode", "ptr", g, "int", 4)
        DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 4)
        DllCall("gdiplus\GdipSetTextRenderingHint", "ptr", g, "int", 4)
        this.g := g
    }

    static FreeCanvas() {
        if !this.HasOwnProp("dc") || !this.dc
            return
        DllCall("gdiplus\GdipDeleteGraphics", "ptr", this.g)
        DllCall("SelectObject", "ptr", this.dc, "ptr", this.old)
        DllCall("DeleteObject", "ptr", this.bmp)
        DllCall("DeleteDC", "ptr", this.dc)
        this.dc := 0
    }

    static Draw(t) {
        g := this.g, e := 1 - (1 - t) ** 3
        DllCall("gdiplus\GdipGraphicsClear", "ptr", g, "uint", 0)
        DllCall("gdiplus\GdipResetWorldTransform", "ptr", g)
        DllCall("gdiplus\GdipTranslateWorldTransform", "ptr", g, "float", this.px / 2, "float", this.px / 2, "int", 0)
        DllCall("gdiplus\GdipScaleWorldTransform", "ptr", g, "float", this.S, "float", this.S, "int", 0)

        Look.Paint(this)

        pt := Buffer(8), NumPut("int", this.cx - this.px // 2, "int", this.cy - this.px // 2, pt)
        sz := Buffer(8), NumPut("int", this.px, "int", this.px, sz)
        DllCall("UpdateLayeredWindow", "ptr", this.gui.Hwnd, "ptr", 0, "ptr", pt, "ptr", sz, "ptr", this.dc
            , "int64*", 0, "uint", 0, "uint*", (Round(255 * (0.4 + 0.6 * e)) << 16) | 0x1000000, "uint", 2)
    }

    static Mix(a, b, t) {
        out := 0
        for sh in [0, 8, 16, 24] {
            x := (a >> sh) & 255, y := (b >> sh) & 255
            out |= Round(x + (y - x) * t) << sh
        }
        return out
    }

    static Ellipse(path, x, y, r) => DllCall("gdiplus\GdipAddPathEllipse", "ptr", path
        , "float", x - r, "float", y - r, "float", 2 * r, "float", 2 * r)

    static Disc(x, y, r, col) {
        DllCall("gdiplus\GdipCreateSolidFill", "uint", col, "ptr*", &b := 0)
        DllCall("gdiplus\GdipFillEllipse", "ptr", this.g, "ptr", b, "float", x - r, "float", y - r, "float", 2 * r, "float", 2 * r)
        DllCall("gdiplus\GdipDeleteBrush", "ptr", b)
    }

    static Arc(r, from, sweep, width, col) {
        DllCall("gdiplus\GdipCreatePen1", "uint", col, "float", width, "int", 2, "ptr*", &p := 0)
        DllCall("gdiplus\GdipSetPenLineCap197819", "ptr", p, "int", 2, "int", 2, "int", 0)
        DllCall("gdiplus\GdipDrawArc", "ptr", this.g, "ptr", p, "float", -r, "float", -r, "float", 2 * r, "float", 2 * r
            , "float", from, "float", sweep)
        DllCall("gdiplus\GdipDeletePen", "ptr", p)
    }

    ; Soft round light (or shadow) that fades to nothing at its edge.
    static Pool(x, y, r, rgb, alpha, insideR := 0) {
        DllCall("gdiplus\GdipCreatePath", "int", 0, "ptr*", &path := 0)
        this.Ellipse(path, x, y, r)
        DllCall("gdiplus\GdipCreatePathGradientFromPath", "ptr", path, "ptr*", &b := 0)
        DllCall("gdiplus\GdipSetPathGradientCenterColor", "ptr", b, "uint", (Round(alpha) << 24) | rgb)
        DllCall("gdiplus\GdipSetPathGradientSurroundColorsWithCount", "ptr", b, "uint*", rgb, "int*", 1)
        DllCall("gdiplus\GdipSetPathGradientSigmaBlend", "ptr", b, "float", 1, "float", 1)
        if insideR                             ; fill the disc itself, so its edge stays smooth
            DllCall("gdiplus\GdipFillEllipse", "ptr", this.g, "ptr", b, "float", -insideR, "float", -insideR
                , "float", 2 * insideR, "float", 2 * insideR)
        else
            DllCall("gdiplus\GdipFillPath", "ptr", this.g, "ptr", b, "ptr", path)
        DllCall("gdiplus\GdipDeleteBrush", "ptr", b)
        DllCall("gdiplus\GdipDeletePath", "ptr", path)
    }

    static Text(str, fam, size, x, y, col, g := 0) {
        DllCall("gdiplus\GdipCreateFont", "ptr", fam, "float", size, "int", 0, "int", 2, "ptr*", &f := 0)
        DllCall("gdiplus\GdipCreateSolidFill", "uint", col, "ptr*", &b := 0)
        rc := Buffer(16), NumPut("float", x - 80, "float", y - 40, "float", 160, "float", 80, rc)
        DllCall("gdiplus\GdipDrawString", "ptr", g || this.g, "wstr", str, "int", -1, "ptr", f, "ptr", rc, "ptr", this.fmt, "ptr", b)
        DllCall("gdiplus\GdipDeleteBrush", "ptr", b)
        DllCall("gdiplus\GdipDeleteFont", "ptr", f)
    }
}
