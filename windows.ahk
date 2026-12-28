#Requires AutoHotkey v2.0
; The windows that are open right now, last used first, like Alt+Tab. Written as do:windows in favourites.txt.
class Windows {
    static recent := [], apps := Map(), names := Map(), prev := 0

    static Is(it) => StrLower(it.target) = "do:windows"

    ; Remembers which window was used last. Windows itself only knows which one lies on top.
    static Watch() {
        this.cb := CallbackCreate(Used, "F", 7)
        this.hook := DllCall("SetWinEventHook", "uint", 3, "uint", 3, "ptr", 0, "ptr", this.cb, "uint", 0, "uint", 0, "uint", 0, "ptr")
        Used(hook, event, win, *) {
            if win := this.Root(win)
                this.Note(win)
        }
    }

    static Note(win) {
        for i, w in this.recent
            if w = win {
                this.recent.RemoveAt(i)
                break
            }
        this.recent.InsertAt(1, win)
        if this.recent.Length > 100
            this.recent.Pop()
    }

    static Root(win) => DllCall("GetAncestor", "ptr", win, "uint", 3, "ptr")   ; a dialog counts as its main window

    ; The same windows Alt+Tab shows.
    static Shown(win) {
        ex := WinGetExStyle(win)
        if ex & 0x40000                        ; asks to be on the taskbar
            return WinGetTitle(win) != "" && !OpenApp.Cloaked(win)
        return !(ex & 0x8000080) && !DllCall("GetWindow", "ptr", win, "uint", 4, "ptr") && WinGetTitle(win) != ""
            && !(WinGetClass(win) ~= "^(Progman|WorkerW)$") && !OpenApp.Cloaked(win)
    }

    static All() {
        order := [], seen := Map(), now := this.Root(WinExist("A") || 0), me := ProcessExist()
        for from in [this.recent.Clone(), WinGetList()]
            for win in from {
                if seen.Has(win) || win = now
                    continue
                seen[win] := true
                try if DllCall("IsWindowVisible", "ptr", win) && this.Shown(win) && WinGetPID(win) != me
                    order.Push(win)
            }
        return order
    }

    ; What the fan shows: only windows the ring has no slice for. If any are left out, the last spot opens the big Windows switcher.
    static List(items) {
        all := this.All(), out := [], mine := this.Mine(items), rest := []
        this.prev := all.Length ? all[1] : 0
        for win in all
            try if !this.OnRing(win, mine)
                rest.Push(win)
        room := all.Length > rest.Length || rest.Length > Cfg.MaxKids ? Cfg.MaxKids - 1 : Cfg.MaxKids
        for win in rest {
            if out.Length = room
                break
            try out.Push(this.Item(win))
        }
        if all.Length > out.Length
            out.Push(Ring.Item(all.Length = 1 ? "All windows" : "All " all.Length " windows", "do:windows", "windows"))
        return out.Length ? out : 0
    }

    ; How to recognise everything that is on the ring, groups included.
    static Mine(items) {
        out := []
        for it in items
            for k in it.kids ? it.kids : [it] {
                if k.HasOwnProp("win") || k.target ~= "i)^(do:|https?:)"
                    continue
                id := RegExMatch(k.target, "i)^shell:AppsFolder\\(.+)$", &m) ? m[1] : ""
                place := id = "" && (k.target ~= "i)^shell:" || k.target ~= "^\w:\\" && !(k.target ~= "i)\.\w+$"))
                exe := k.exe != "" ? k.exe : (id != "" ? id : k.target) ~= "i)\.exe$" ? RegExReplace(k.target, ".*\\") : ""
                out.Push({ id: id, exe: exe, folder: place, name: id != "" || place ? this.NameOf(k.target) : "" })
            }
        return out
    }

    static OnRing(win, mine) {
        app := this.App(win), title := ""
        for r in mine {
            if r.folder {                      ; only that folder, not every Explorer window
                title := title || this.Short(WinGetTitle(win), app.name)
                if app.exe = "explorer.exe" && r.name != "" && title = r.name
                    return true
            } else if r.exe != "" && app.exe = r.exe || r.id != "" && (app.id = r.id || InStr(app.id, r.id ".UserData.") = 1)
                || r.name != "" && app.name = r.name
                return true
        }
        return false
    }

    static NameOf(src) {
        if !this.names.Has(src)
            this.names[src] := this.ShellName(src)
        return this.names[src]
    }

    static Item(win) {
        app := this.App(win), title := this.Short(WinGetTitle(win), app.name)
        return { name: title, app: title = app.name ? "" : app.name, win: win, target: "", icon: "", tab: "", exe: "", kids: 0
            , img: app.img, glyph: Chr(Icons["windows"]) }
    }

    ; "Inbox - Gmail - Google Chrome" becomes "Inbox - Gmail". The app name gets its own line.
    static Short(title, app) {
        title := RegExReplace(title, "[\x{200B}-\x{200F}\x{202A}-\x{202E}]")
        title := RegExReplace(title, "i)^(.*) [-\x{2013}\x{2014}] \Q" app "\E( [-\x{2013}\x{2014}] .*)?$", "$1")
        return Trim(title) || app
    }

    ; Icon and name of the app behind a window, looked up once per app.
    static App(win) {
        exe := WinGetProcessPath(win), id := OpenApp.WindowId(win) || OpenApp.ProcessId(win), key := id "|" exe
        if this.apps.Has(key)
            return this.apps[key]
        app := { name: this.ExeName(exe), img: 0, id: id, exe: RegExReplace(exe, ".*\\") }
        if app.exe = "steamwebhelper.exe"      ; Steam draws its window from a helper
            app.exe := "steam.exe"
        if id != "" && nm := this.ShellName("shell:AppsFolder\" id)
            app.name := nm, app.img := AppIcon.Get("shell:AppsFolder\" id)
        if !app.img
            app.img := AppIcon.Get(exe)
        if app.img
            this.apps[key] := app
        return app
    }

    ; The name a program gives itself, such as "Google Chrome".
    static ExeName(exe) {
        if exe ~= "i)\\explorer\.exe$"
            return "File Explorer"
        nm := "", n := DllCall("version\GetFileVersionInfoSizeW", "wstr", exe, "ptr", 0, "uint")
        if n && DllCall("version\GetFileVersionInfoW", "wstr", exe, "uint", 0, "uint", n, "ptr", b := Buffer(n, 0))
            && DllCall("version\VerQueryValueW", "ptr", b, "wstr", "\VarFileInfo\Translation", "ptr*", &p := 0, "uint*", &len := 0) && len >= 4 {
            tongue := Format("{:04x}{:04x}", NumGet(p, "ushort"), NumGet(p, 2, "ushort"))
            if DllCall("version\VerQueryValueW", "ptr", b, "wstr", "\StringFileInfo\" tongue "\FileDescription", "ptr*", &p, "uint*", &len) && len
                nm := Trim(StrGet(p, "UTF-16"))
        }
        return nm || RegExReplace(exe, "i).*\\|\.exe$")
    }

    static ShellName(src) {
        iid := Buffer(16), DllCall("ole32\CLSIDFromString", "wstr", "{43826d1e-e718-42ee-bc55-a1e261c37bfe}", "ptr", iid)
        if DllCall("shell32\SHCreateItemFromParsingName", "wstr", src, "ptr", 0, "ptr", iid, "ptr*", &item := 0)
            return ""
        bad := ComCall(5, item, "uint", 0, "ptr*", &p := 0, "int"), ObjRelease(item)
        if bad
            return ""
        nm := StrGet(p, "UTF-16"), DllCall("ole32\CoTaskMemFree", "ptr", p)
        return nm
    }

    static Last() => { win: this.prev }

    static Go(it) {
        if !it.win
            return
        try {
            if WinGetMinMax(it.win) = -1
                WinRestore it.win
            WinActivate it.win
        } catch
            Ring.Say("That window is closed")
    }
}
