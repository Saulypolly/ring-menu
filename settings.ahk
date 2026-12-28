#Requires AutoHotkey v2.0
; The settings window, and the saved choices behind it (settings.ini and favourites.txt).

; How the ring opens.
class Prefs {
    static file := A_ScriptDir "\settings.ini"
    static modes := [["XButton2", "Click the Forward side button"], ["XButton1", "Click the Back side button"]
        , ["MButton", "Click the mouse wheel"], ["hold", "Hold the left button"]]
    static notes := Map("hold", "Drags, links and quick clicks are ignored."
        , "MButton", "The wheel will no longer open links in new tabs."
        , "XButton1", "This button will no longer go back in your browser."
        , "XButton2", "This button will no longer go forward in your browser.")
    static mode := "hold", ms := 450

    static Read() {
        this.mode := IniRead(this.file, "open", "mode", "hold")
        if !this.notes.Has(this.mode)
            this.mode := "hold"
        ms := IniRead(this.file, "open", "hold_ms", 450)
        this.ms := IsInteger(ms) ? Max(200, Min(1500, Integer(ms))) : 450
        Cfg.HoldMs := this.mode = "hold" ? this.ms : 0
        Cfg.MouseKey := this.mode = "hold" ? "" : this.mode
    }

    static Write(mode, ms) {
        IniWrite mode, this.file, "open", "mode"
        IniWrite ms, this.file, "open", "hold_ms"
        this.Read()
    }
}

; The mouse button that opens the ring, swapped when the setting changes.
class Keys {
    static now := "", isOpen := (*) => Ring.open
    static shut := (*) => !Ring.open && !IsFullscreen()
    static free := (*) => !Ring.open && !IsFullscreen() && !Keys.Busy()

    static Bind() {
        for key in [this.now, Cfg.MouseKey] {
            if key = ""
                continue
            state := key = Cfg.MouseKey ? "On" : "Off"
            HotIf this.free
            Hotkey key, (*) => Ring.Show(), state
            HotIf this.isOpen
            Hotkey key, (*) => Ring.Close(), state
            Hotkey key " Up", (*) => Ring.Released(), state
        }
        HotIf
        this.now := Cfg.MouseKey
    }

    ; The wheel button has its own job in 3D and art apps.
    static Busy() {
        if Cfg.MouseKey != "MButton"
            return false
        try {
            MouseGetPos , , &win
            return WinGetProcessName(win) ~= "i)" Cfg.NoHold
        }
        return false
    }
}

class Settings {
    static win := 0, rows := [], bg := "171614", field := "211F1C", bone := "E9E2D2", soft := "A9A294"

    static Show() {
        if this.win
            return WinActivate(this.win)
        this.rows := this.Flat(Ring.Load(true))
        w := this.Window("Ring settings"), this.win := w
        w.OnEvent("Close", (*) => this.Close()), w.OnEvent("Escape", (*) => this.Close())
        w.OnEvent("DropFiles", (g, c, files, *) => this.AddFiles(files))

        this.Head(w, "How it opens", "xm ym")
        names := [], pick := 1
        for m in Prefs.modes {
            names.Push(m[2])
            if m[1] = Prefs.mode
                pick := A_Index
        }
        this.how := w.Add("DropDownList", "xm y+10 w420 Background" this.field " Choose" pick, names)
        this.Dark(this.how, "DarkMode_CFD"), this.how.OnEvent("Change", (*) => this.Refresh())
        this.note := w.Add("Text", "xm y+8 w420 r2 c" this.soft)
        this.holdText := w.Add("Text", "xm y+8 w420")
        this.hold := w.Add("Slider", "xm-8 y+4 w436 h30 Range4-30 NoTicks Background" this.bg, Round(Prefs.ms / 50))
        this.hold.OnEvent("Change", (*) => this.Refresh())

        this.Head(w, "What's in the ring", "xm y+18")
        this.count := w.Add("Text", "x+0 yp+7 w200 Right c" this.soft)
        this.list := w.Add("ListView", "xm y+12 w420 h330 -Hdr -Multi -ReadOnly +LV0x10000 -E0x200 Background" this.field " c" this.bone, ["Name"])
        this.Dark(this.list, "DarkMode_Explorer"), this.list.OnEvent("ItemSelect", (*) => this.Refresh())
        this.list.OnEvent("ItemEdit", (l, row) => this.rows[row].name := this.Clean(l.GetText(row)))
        this.add := this.Btn(w, "xm y+10 w78", "Add", (*) => this.AddMenu())
        this.del := this.Btn(w, "x+7 w78", "Remove", (*) => this.Remove())
        this.grp := this.Btn(w, "x+7 w78", "Group", (*) => this.GroupMenu())
        this.up := this.Btn(w, "x+7 w78", "Up", (*) => this.Move(-1))
        this.down := this.Btn(w, "x+8 w78", "Down", (*) => this.Move(1))
        w.Add("Text", "xm y+10 w420 c" this.soft, "The first one sits at the top of the ring. Press F2 to rename one. To add into a group, pick the group first. You can also drop files or folders here.")
        this.Btn(w, "xm+204 y+18 w104", "Cancel", (*) => this.Close())
        this.ok := this.Btn(w, "x+8 w104 Default", "Save", (*) => this.Save())
        this.Fill(1)
        w.Show(), this.list.Focus()
    }

    static Close() {
        if this.win
            this.win.Destroy()
        this.win := 0
        if this.HasOwnProp("pics") && this.pics
            DllCall("comctl32\ImageList_Destroy", "ptr", this.pics), this.pics := 0
    }

    static Save() {
        try {
            this.WriteList()
            Prefs.Write(Prefs.modes[this.how.Value][1], this.hold.Value * 50)
        } catch as e {
            return MsgBox("Could not save: " e.Message, "Ring settings", "Icon! Owner" this.win.Hwnd)
        }
        this.Close(), Keys.Bind(), Look.Ready(Ring.Load()), Look.Prune()
    }

    ; Keeps the notes at the top of favourites.txt, and a copy of the list as it was before.
    static WriteList() {
        path := A_ScriptDir "\favourites.txt", top := ""
        for line in StrSplit(FileRead(path, "UTF-8"), "`n", "`r") {
            if SubStr(LTrim(line), 1, 1) != "#"
                break
            top .= line "`n"
        }
        out := top "`n"
        for r in this.rows
            out .= r.kids ? r.name " | group`n" : (r.inside ? "- " : "") r.name " | " r.target " | " r.icon (r.tab != "" ? " | " r.tab : "") "`n"
        FileCopy path, A_ScriptDir "\favourites-before.txt", true
        f := FileOpen(path, "w", "UTF-8-RAW"), f.Write(out), f.Close()
    }

    ; ---------- The list ----------
    static Fill(sel) {
        s := Round(26 * A_ScreenDPI / 96)
        old := this.HasOwnProp("pics") ? this.pics : 0
        this.pics := DllCall("comctl32\ImageList_Create", "int", s, "int", s, "uint", 0x20, "int", 16, "int", 4, "ptr")
        this.list.Delete(), this.list.SetImageList(this.pics, 1)
        if old
            DllCall("comctl32\ImageList_Destroy", "ptr", old)
        for r in this.rows {
            ico := this.Picture(r, s)
            i := DllCall("comctl32\ImageList_ReplaceIcon", "ptr", this.pics, "int", -1, "ptr", ico)
            DllCall("DestroyIcon", "ptr", ico)
            row := this.list.Add("Icon" i + 1, r.name)
            if r.inside {                      ; step it in under its group
                lv := Buffer(88, 0), NumPut("uint", 0x10, "int", row - 1, lv), NumPut("int", 1, lv, 48)
                SendMessage 0x104C, 0, lv, this.list
            }
        }
        this.list.ModifyCol(1, 400)
        if sel := Max(0, Min(sel, this.rows.Length))
            this.list.Modify(sel, "Select Focus Vis")
        this.Refresh()
    }

    static Refresh() {
        mode := Prefs.modes[this.how.Value][1], holding := mode = "hold"
        this.note.Text := Prefs.notes[mode] "`nCtrl+Alt+Space always works too."
        this.hold.Enabled := holding
        this.holdText.Text := holding ? "Hold for " Format("{:.2f}", this.hold.Value * 0.05) " seconds" : "One click opens it. No holding."
        this.holdText.SetFont("c" (holding ? this.bone : this.soft))
        at := this.list.GetNext(), n := this.Slices()
        this.count.Text := n " of " Cfg.MaxItems " slices" (n > Cfg.MaxItems ? ", too many" : n < 2 ? ", too few" : "")
        this.ok.Enabled := n >= 2 && n <= Cfg.MaxItems
        this.add.Enabled := n < Cfg.MaxItems || this.Room(this.GroupOf(at)), this.del.Enabled := at > 0
        this.grp.Enabled := at && !this.rows[at].kids
        this.up.Enabled := at > 1 || at && this.rows[at].inside, this.down.Enabled := at && (this.Last(at) < this.rows.Length || this.rows[at].inside)
    }

    ; ---------- Groups. The list is flat: a group, then its items marked "inside". ----------
    static Flat(list) {
        out := []
        for it in list {
            it.inside := false, out.Push(it)
            if it.kids
                for k in it.kids
                    k.inside := true, out.Push(k)
        }
        return out
    }

    ; Slices on the ring. An empty group is left out.
    static Slices() {
        n := 0
        for i, r in this.rows
            n += r.inside ? 0 : r.kids ? this.Last(i) > i : 1
        return n
    }

    ; The group a row is in or is, else 0.
    static GroupOf(at) {
        while at && this.rows[at].inside
            at -= 1
        return at && this.rows[at].kids ? at : 0
    }

    ; The last row that moves along with this one.
    static Last(at) {
        if at && this.rows[at].kids
            while at < this.rows.Length && this.rows[at + 1].inside
                at += 1
        return at
    }

    static Room(head) => head && this.Last(head) - head < Cfg.MaxKids

    ; Removing a group puts its items back on the ring.
    static Remove() {
        if !at := this.list.GetNext()
            return
        if this.rows[at].kids
            loop this.Last(at) - at
                this.rows[at + A_Index].inside := false
        this.rows.RemoveAt(at), this.Fill(at)
    }

    ; One step at a time, stepping into and out of groups on the way.
    static Move(by) {
        if !at := this.list.GetNext()
            return
        r := this.rows[at], to := at + by, n := this.rows.Length
        if r.kids
            return this.MoveGroup(at, by)
        if r.inside && (by > 0 ? to > n || !this.rows[to].inside : false)
            r.inside := false, to := at            ; out at the bottom
        else if to < 1 || to > n
            return
        else if r.inside && this.rows[to].kids
            r.inside := false                      ; out at the top
        else if !r.inside && head := by > 0 ? (this.rows[to].kids ? to : 0) : this.GroupOf(to) {
            if this.Room(head)
                r.inside := true, to := by > 0 ? to : at
            else
                to := by > 0 ? this.Last(head) : head
        }
        this.rows.RemoveAt(at), this.rows.InsertAt(to, r), this.Fill(to)
    }

    static MoveGroup(at, by) {
        end := this.Last(at), len := end - at + 1
        if by > 0 ? end = this.rows.Length : at = 1
            return
        to := by > 0 ? at + this.Last(end + 1) - end : this.GroupOf(at - 1) || at - 1
        block := []
        loop len
            block.Push(this.rows.RemoveAt(at))
        this.rows.InsertAt(to, block*), this.Fill(to)
    }

    static GroupMenu() {
        at := this.list.GetNext()
        if !at || this.rows[at].kids
            return
        m := Menu(), m.Add("New group", (*) => this.NewGroup(at))
        if this.rows[at].inside
            m.Add("Take out of group", (*) => this.PutIn(at, 0))
        m.Add()
        for i, r in this.rows
            if r.kids && i != this.GroupOf(at) {
                label := StrReplace(r.name, "&", "&&") (this.Room(i) ? "" : " (full)")
                m.Add(label, ((h, *) => this.PutIn(at, h)).Bind(i))
                if !this.Room(i)
                    m.Disable(label)
            }
        this.grp.GetPos(&x, &y, , &h), m.Show(x, y + h)
    }

    ; Moves a row to the end of a group. 0 = out, just below the group it was in.
    static PutIn(at, head) {
        to := this.Last(head || this.GroupOf(at))
        r := this.rows.RemoveAt(at), r.inside := head > 0
        to += at > to ? 1 : 0
        this.rows.InsertAt(to, r), this.Fill(to)
    }

    static NewGroup(at) {
        if this.rows[at].inside
            this.PutIn(at, 0), at := this.list.GetNext()
        g := Ring.Group("New group"), g.inside := false
        this.rows.InsertAt(at, g), this.rows[at + 1].inside := true, this.Fill(at)
        this.list.Focus(), PostMessage(0x1076, at - 1, 0, this.list)     ; name it straight away
    }

    static Put(name, target, icon, tab := "") {
        head := this.GroupOf(this.list.GetNext()), inside := this.Room(head)
        if !inside && this.Slices() >= Cfg.MaxItems
            return false
        r := Ring.Item(this.Clean(name), target, icon, tab = "" ? "" : this.Clean(tab)), r.inside := inside
        to := inside ? this.Last(head) + 1 : this.rows.Length + 1
        this.rows.InsertAt(to, r), this.Fill(to)
        return true
    }

    static Clean(t) => LTrim(Trim(RegExReplace(t, "[|\r\n#]+", " ")), "- ") || "No name"

    ; ---------- Adding ----------
    static AddMenu() {
        m := Menu()
        m.Add("App on this PC", (*) => this.PickApp())
        m.Add("Program or file", (*) => this.PickFile())
        m.Add("Folder", (*) => this.PickFolder())
        m.Add("Website", (*) => this.PickSite())
        m.Add()
        for a in [["Open windows", "do:windows", "windows"], ["Mute", "do:mute", "sound"], ["Mute mic", "do:mic", "mic"], ["Play/Pause", "do:play", "play"], ["Next track", "do:next", "next"], ["Previous track", "do:previous", "previous"]]
            m.Add(a[1], ((x, *) => this.Put(x*)).Bind(a))
        this.add.GetPos(&x, &y, , &h), m.Show(x, y + h)
    }

    static AddFiles(files) {
        for f in files {
            SplitPath f, &full, , , &bare
            if !this.Put(DirExist(f) ? full : bare, f, "app")
                break
        }
    }

    static PickFile() {
        this.win.Opt("+OwnDialogs")
        if f := FileSelect(3, , "Pick a program or file")
            this.AddFiles([f])
    }

    static PickFolder() {
        this.win.Opt("+OwnDialogs")
        if f := FileSelect("D3", , "Pick a folder")
            this.AddFiles([f])
    }

    static PickSite() {
        w := this.Child("Add a website")
        w.Add("Text", "xm ym w320", "Name")
        name := w.Add("Edit", "xm y+6 w320 Background" this.field), this.Dark(name, "DarkMode_CFD")
        w.Add("Text", "xm y+12 w320", "Address")
        site := w.Add("Edit", "xm y+6 w320 Background" this.field), this.Dark(site, "DarkMode_CFD")
        Done(*) {
            url := Trim(site.Value)
            if url = "" || InStr(url, " ") || InStr(url, "|")
                return site.Focus()
            if !(url ~= "i)^https?://")
                url := "https://" url
            title := Trim(name.Value) || RegExReplace(url, "i)^https?://(www\.)?([^/.]+).*$", "$2")
            this.EndChild(w), this.Put(title, url, "web", title)
        }
        this.Btn(w, "xm+224 y+16 w96 Default", "Add", Done)
        w.Show()
    }

    static Apps() {
        out := []
        for it in ComObject("Shell.Application").NameSpace("shell:AppsFolder").Items
            if !(it.Name ~= "i)uninstall|readme|release notes")
                out.Push([it.Name, it.Path])
        return out
    }

    static PickApp() {
        w := this.Child("Add an app"), all := this.Apps(), shown := []
        w.Add("Text", "xm ym w360", "Type to search")
        find := w.Add("Edit", "xm y+6 w360 Background" this.field), this.Dark(find, "DarkMode_CFD")
        list := w.Add("ListView", "xm y+10 w360 h330 -Hdr -Multi Sort -E0x200 Background" this.field " c" this.bone, ["Name", "Id"])
        this.Dark(list, "DarkMode_Explorer")
        Filter(*) {
            list.Opt("-Redraw"), list.Delete()
            for a in all
                if find.Value = "" || InStr(a[1], find.Value)
                    list.Add(, a[1], a[2])
            list.ModifyCol(1, 335), list.ModifyCol(2, 0)
            if list.GetCount()
                list.Modify(1, "Select Focus")
            list.Opt("+Redraw")
        }
        Done(*) {
            if !at := list.GetNext()
                return
            name := list.GetText(at, 1), id := list.GetText(at, 2)
            this.EndChild(w), this.PutApp(name, id)
        }
        find.OnEvent("Change", Filter), list.OnEvent("DoubleClick", Done)
        this.Btn(w, "xm+264 y+12 w96 Default", "Add", Done)
        Filter(), w.Show(), find.Focus()
    }

    ; Steam games are web-style links, everything else opens through the Windows app list.
    static PutApp(name, id) => id ~= "i)^\w+://" ? this.Put(name, id, "shell:AppsFolder\" id) : this.Put(name, "shell:AppsFolder\" id, "app")

    ; ---------- Look ----------
    static Window(title, opt := "") {
        w := Gui("-MaximizeBox -MinimizeBox " opt, title)
        w.BackColor := this.bg, w.MarginX := 24, w.MarginY := 20
        w.SetFont("s10 c" this.bone, "Segoe UI")
        DllCall("dwmapi\DwmSetWindowAttribute", "ptr", w.Hwnd, "uint", 20, "int*", 1, "uint", 4)
        DllCall("dwmapi\DwmSetWindowAttribute", "ptr", w.Hwnd, "uint", 35, "uint*", 0x141617, "uint", 4)
        return w
    }

    static Child(title) {
        w := this.Window(title, "+Owner" this.win.Hwnd), this.win.Opt("+Disabled")
        w.OnEvent("Close", (*) => this.EndChild(w)), w.OnEvent("Escape", (*) => this.EndChild(w))
        return w
    }

    static EndChild(w) {
        this.win.Opt("-Disabled"), w.Destroy()
        WinActivate this.win
    }

    static Head(w, text, pos) {
        w.SetFont("s15", "Palatino Linotype"), w.Add("Text", pos " w220", text), w.SetFont("s10", "Segoe UI")
    }

    static Btn(w, pos, text, fn) {
        b := w.Add("Button", pos " h32", text), this.Dark(b, "DarkMode_Explorer"), b.OnEvent("Click", fn)
        return b
    }

    static Dark(c, theme) => DllCall("uxtheme\SetWindowTheme", "ptr", c.Hwnd, "wstr", theme, "ptr", 0)

    static Picture(r, s) {
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", s, "int", s, "int", 0, "int", 0x26200A, "ptr", 0, "ptr*", &b := 0)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", b, "ptr*", &g := 0)
        DllCall("gdiplus\GdipSetTextRenderingHint", "ptr", g, "int", 4), DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 7)
        if r.img
            DllCall("gdiplus\GdipDrawImageRect", "ptr", g, "ptr", r.img, "float", 2, "float", 2, "float", s - 4, "float", s - 4)
        else
            Ring.Text(r.glyph, Ring.iconFont, s * 0.72, s / 2, s / 2, Cfg.Dim, g)
        DllCall("gdiplus\GdipCreateHICONFromBitmap", "ptr", b, "ptr*", &ico := 0)
        DllCall("gdiplus\GdipDeleteGraphics", "ptr", g), DllCall("gdiplus\GdipDisposeImage", "ptr", b)
        return ico
    }
}
