#Requires AutoHotkey v2.0
; How the ring looks: a dark worn band, and a slice of bone paper under whatever you point at.
; The worn textures are in the look folder.
class Look {
    static raws := Map(), plains := Map(), layers := Map(), sized := Map(), sets := Map(), tones := Map()

    static Fans(items) {
        for it in items
            if it.kids
                return true
        return false
    }

    static Half(items, L) => this.Fans(items) ? L.disc * 1.5 : L.disc + 40

    static Paint(R) {
        g := R.g, disc := R.L.disc, n := R.items.Length, step := 360 / n
        half := disc * 222 / 182, inner := disc * Cfg.Inner
        if !this.mx
            DllCall("gdiplus\GdipCreateMatrix", "ptr*", &m := 0), this.mx := m
        this.Fit(R.S, R.items, R.L)
        DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 3)
        if R.fan && R.fanT > 0.02
            this.Fan(R, g, disc)
        DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 3)
        this.Image(R, g, "base")

        rad := R.ang / 57.29578
        if R.glow > 0.02                       ; lamp light from the slice, spilling into the middle
            R.Pool(Sin(rad) * inner, -Cos(rad) * inner, inner * 0.95, Cfg.Lamp, 105 * R.glow, inner - 2)
        lit := Min(R.glow, R.main)
        if lit > 0.05
            this.Slice(g, this.sized["paper"], R.ang, step * Min(1, lit * 1.15), disc * 1.02, inner, half)

        for i, it in R.items {
            deg := (i - 1) * step, a := deg / 57.29578, h := R.heat[i]
            x := Sin(a) * R.L.icon, y := -Cos(a) * R.L.icon
            if it.kids && !Windows.Is(it)
                this.Cluster(R, g, it.kids, x, y, h)
            else
                this.Icon(R, g, it, x, y, 1, h)
        }
        if R.sel
            this.Label(R, R.kid ? R.items[R.sel].kids[R.kid] : R.items[R.sel], inner)
        else {                                 ; close, and settings
            R.Text(Chr(0xE711), R.iconFont, 15, 0, 0, Cfg.Dim)
            R.Text(Chr(0xE713), R.iconFont, R.gear ? 21 : 18, 0, Cfg.GearY, R.gear ? Cfg.Bone : Cfg.Dim)
            if R.gear
                R.Text("Settings", R.textFont, 15, 0, 34, Cfg.Bone)
        }
    }

    static Icon(R, g, it, x, y, size, h) {
        z := size * (0.94 + 0.16 * h)
        if it.img
            this.Place(R, g, this.Sprite(it.img, size, h, R.S), x, y)
        else
            R.Text(it.glyph, R.iconFont, Cfg.IconSize * z, x, y, R.Mix(Cfg.Dim, Cfg.Ink, h))
    }

    ; A group shows small copies of its first four items.
    static Cluster(R, g, kids, x, y, h) {
        n := Min(4, kids.Length), s := n = 1 ? 0 : 11.5 * (0.94 + 0.16 * h)
        for i, it in kids {
            if i > n
                break
            dx := Mod(i, 2) ? -s : s, dy := n > 2 ? (i > 2 ? s : -s) : 0
            this.Icon(R, g, it, x + (n = 3 && i = 3 ? 0 : dx), y + dy, this.Mini(n), h)
        }
    }

    ; The items of a group, spread outside the ring. It slides out from under the band.
    static Fan(R, g, disc) {
        out := -34 * (1 - R.fanT), at := (R.fan - 1) * 360 / R.items.Length / 57.29578
        ox := Round(Sin(at) * out * R.S) / R.S, oy := Round(-Cos(at) * out * R.S) / R.S     ; whole pixels stay quick
        this.Image(R, g, "fan" R.fan, ox, oy)
        DllCall("gdiplus\GdipSaveGraphics", "ptr", g, "uint*", &was := 0)
        DllCall("gdiplus\GdipTranslateWorldTransform", "ptr", g, "float", ox, "float", oy, "int", 0)
        for k, it in R.items[R.fan].kids {
            deg := R.KidAngle(R.fan, k), a := deg / 57.29578, h := R.kidHeat[k], far := disc * Cfg.FanIcon
            if h > 0.05
                this.Slice(g, this.sized["fanpaper"], deg, R.KidStep() * Min(1, h * 1.15), disc * (Cfg.FanOut + 0.01), disc * Cfg.FanIn, disc * 1.5)
            if !it.img
                this.Icon(R, g, it, Sin(a) * far, -Cos(a) * far, Cfg.KidSize, h)
        }
        DllCall("gdiplus\GdipRestoreGraphics", "ptr", g, "uint", was)
        for k, it in R.items[R.fan].kids
            if it.img {
                a := R.KidAngle(R.fan, k) / 57.29578
                this.Icon(R, g, it, Sin(a) * far + ox, -Cos(a) * far + oy, Cfg.KidSize, R.kidHeat[k])
            }
    }

    static Label(R, it, inner) {
        if it.HasOwnProp("win")
            this.Title(R, it, inner)
        else if it.kids && Windows.Is(it) {
            this.Name(R, it.name, inner)
            R.Text("Click for the last one", R.textFont, 12, 0, 22, Cfg.Dim)
        } else
            this.Name(R, it.name, inner)
    }

    ; A window: its title on up to two lines, the app under it.
    static Title(R, it, inner) {
        room := inner * 1.62, size := 16, lines := []
        if this.Wide(R, it.name, R.L.name) <= room && it.app = ""
            return this.Name(R, it.name, inner)
        rest := it.name
        while rest != "" && lines.Length < 2 {
            line := this.Cut(R, rest, size, room), more := StrLen(line) < StrLen(rest)
            if more && lines.Length = 1
                line := RTrim(SubStr(this.Cut(R, rest, size, room - 12, false), 1), " -|,") "…"
            lines.Push(Trim(line)), rest := more ? LTrim(SubStr(rest, StrLen(line) + 1)) : ""
        }
        y := (lines.Length > 1 ? -19 : -9)
        for line in lines
            R.Text(line, R.textFont, size, 0, y, Cfg.Bone), y += 20
        if it.app != ""
            R.Text(this.Cut(R, it.app, 13, room, false), R.textFont, 13, 0, y + 3, Cfg.Dim)
    }

    ; The start of a text that fits, ending at a word when there is one.
    static Cut(R, str, size, room, words := true) {
        lo := 1, hi := Min(StrLen(str), 60)
        while lo < hi {
            mid := (lo + hi + 1) // 2
            if this.Wide(R, SubStr(str, 1, mid), size) <= room
                lo := mid
            else
                hi := mid - 1
        }
        if words && lo < StrLen(str) && SubStr(str, lo + 1, 1) != " " && at := InStr(SubStr(str, 1, lo), " ", , -1)
            if at > 5
                lo := at
        return SubStr(str, 1, lo)
    }

    static Name(R, nm, inner) {
        size := R.L.name, room := inner * 1.62
        while size > 12 && this.Wide(R, nm, size) > room
            size -= 1
        R.Text(nm, R.textFont, size, 0, 0, Cfg.Bone)
    }

    static Wide(R, str, size) {
        DllCall("gdiplus\GdipCreateFont", "ptr", R.textFont, "float", size, "int", 0, "int", 2, "ptr*", &f := 0)
        lay := Buffer(16, 0), NumPut("float", 0, "float", 0, "float", 999, "float", 99, lay), box := Buffer(16, 0)
        DllCall("gdiplus\GdipMeasureString", "ptr", R.g, "wstr", str, "int", -1, "ptr", f, "ptr", lay, "ptr", R.fmt, "ptr", box, "ptr", 0, "ptr", 0)
        DllCall("gdiplus\GdipDeleteFont", "ptr", f)
        return NumGet(box, 8, "float")
    }

    ; Paper, cut to the slice being pointed at.
    static Slice(g, tex, ang, sweep, outer, inner, half) {
        DllCall("gdiplus\GdipCreatePath", "int", 0, "ptr*", &path := 0)
        for e in [[outer, 1], [inner, -1]]
            DllCall("gdiplus\GdipAddPathArc", "ptr", path, "float", -e[1], "float", -e[1], "float", 2 * e[1], "float", 2 * e[1]
                , "float", ang - 90 - e[2] * sweep / 2, "float", e[2] * sweep)
        DllCall("gdiplus\GdipClosePathFigure", "ptr", path)
        DllCall("gdiplus\GdipCreateTexture", "ptr", tex, "int", 4, "ptr*", &br := 0)
        DllCall("gdiplus\GdipGetImageWidth", "ptr", tex, "uint*", &px := 0), k := 2 * half / px
        DllCall("gdiplus\GdipCreateMatrix2", "float", k, "float", 0, "float", 0, "float", k, "float", -half, "float", -half, "ptr*", &m := 0)
        DllCall("gdiplus\GdipSetTextureTransform", "ptr", br, "ptr", m)
        DllCall("gdiplus\GdipFillPath", "ptr", g, "ptr", br, "ptr", path)
        DllCall("gdiplus\GdipDeleteMatrix", "ptr", m)
        DllCall("gdiplus\GdipDeleteBrush", "ptr", br)
        DllCall("gdiplus\GdipDeletePath", "ptr", path)
    }

    ; App icons rest muted and get their colour back when pointed at. Pale ones turn to ink on the paper.
    static App(g, img, x, y, size, h) {
        if !this.tones.Has(img)
            this.tones[img] := this.Tone(img)
        tone := this.tones[img], up := tone.dark * (1 - h)     ; dark icons get a lift, or they sink into the band
        s := 0.35 + 0.65 * h + 0.20 * up, b := 0.78 + 0.22 * h + 0.42 * up
        if tone.pale
            b *= 1 - 0.93 * h
        DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 7)
        cm := Buffer(100, 0), lum := [0.30, 0.59, 0.11]
        loop 3 {
            from := A_Index
            loop 3
                NumPut("float", b * (lum[from] * (1 - s) + (from = A_Index ? s : 0)), cm, ((from - 1) * 5 + A_Index - 1) * 4)
        }
        NumPut("float", 1, cm, 72), NumPut("float", 1, cm, 96)
        loop 3
            NumPut("float", 0.06 * up, cm, (20 + A_Index - 1) * 4)
        DllCall("gdiplus\GdipCreateImageAttributes", "ptr*", &ia := 0)
        DllCall("gdiplus\GdipSetImageAttributesColorMatrix", "ptr", ia, "int", 1, "int", 1, "ptr", cm, "ptr", 0, "int", 0)
        DllCall("gdiplus\GdipGetImageWidth", "ptr", img, "uint*", &w := 0), DllCall("gdiplus\GdipGetImageHeight", "ptr", img, "uint*", &t := 0)
        DllCall("gdiplus\GdipDrawImageRectRect", "ptr", g, "ptr", img, "float", x - size / 2, "float", y - size / 2, "float", size, "float", size
            , "float", 0, "float", 0, "float", w, "float", t, "int", 2, "ptr", ia, "ptr", 0, "ptr", 0)
        DllCall("gdiplus\GdipDisposeImageAttributes", "ptr", ia)
    }

    ; pale: nearly all white. dark: 0 for normal icons, up to 1 for very dark ones.
    static Tone(img) {
        DllCall("gdiplus\GdipGetImageWidth", "ptr", img, "uint*", &w := 0), DllCall("gdiplus\GdipGetImageHeight", "ptr", img, "uint*", &t := 0)
        seen := 0, white := 0, light := 0
        loop 24 {
            i := A_Index
            loop 24 {
                DllCall("gdiplus\GdipBitmapGetPixel", "ptr", img, "int", Integer((i - 0.5) * w / 24), "int", Integer((A_Index - 0.5) * t / 24), "uint*", &c := 0)
                if (c >> 24) < 128
                    continue
                seen += 1, white += Min((c >> 16) & 255, (c >> 8) & 255, c & 255) > 200
                light += Max((c >> 16) & 255, (c >> 8) & 255, c & 255)
            }
        }
        if !seen
            return { pale: false, dark: 0 }
        return { pale: white / seen > 0.9, dark: Max(0, Min(1, (165 - light / seen) / 40)) }
    }

    static Image(R, g, name, x := 0, y := 0) => this.Place(R, g, this.sized[name], x, y)

    static Even(px) => Round(px / 2) * 2
    static Mini(n) => n = 1 ? 0.8 : 0.64

    ; Puts a finished picture down on whole pixels. Stretching it, or half a pixel off, is many times slower.
    static Place(R, g, img, x, y) {
        DllCall("gdiplus\GdipGetImageWidth", "ptr", img, "uint*", &w := 0)
        DllCall("gdiplus\GdipGetWorldTransform", "ptr", g, "ptr", this.mx)
        DllCall("gdiplus\GdipResetWorldTransform", "ptr", g)
        DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 5)
        DllCall("gdiplus\GdipDrawImageRectI", "ptr", g, "ptr", img, "int", Round((R.px - w) / 2 + x * R.S), "int", Round((R.px - w) / 2 + y * R.S), "int", w, "int", w)
        DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 3)
        DllCall("gdiplus\GdipSetWorldTransform", "ptr", g, "ptr", this.mx)
    }

    static mx := 0, sprites := Map()

    ; An app icon, already coloured and sized. Eleven steps from resting to pointed at, each made once.
    static Sprite(img, size, h, scale) {
        step := Round(h * 10), key := img "/" Round(size * 100) "/" scale "/" step
        if !this.sprites.Has(key) {
            h := step / 10, z := Cfg.AppIcon * size * (0.94 + 0.16 * h)
            b := this.Blank(this.Even(z * scale) + 4, &g)
            DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 4)
            DllCall("gdiplus\GdipScaleWorldTransform", "ptr", g, "float", scale, "float", scale, "int", 0)
            this.App(g, img, 0, 0, z, h), DllCall("gdiplus\GdipDeleteGraphics", "ptr", g)
            this.sprites[key] := b
        }
        return this.sprites[key]
    }

    static Warm(it, size, scale) {
        if it.img
            loop 11
                this.Sprite(it.img, size, (A_Index - 1) / 10, scale)
    }

    static Raw(name) {
        if !this.raws.Has(name) {
            DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", A_ScriptDir "\look\" name ".png", "ptr*", &img := 0)
            this.raws[name] := img
        }
        return this.raws[name]
    }

    static Blank(px, &g) {
        DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", px, "int", px, "int", 0, "int", 0xE200B, "ptr", 0, "ptr*", &b := 0)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", b, "ptr*", &g := 0)
        DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 7), DllCall("gdiplus\GdipSetSmoothingMode", "ptr", g, "int", 4)
        DllCall("gdiplus\GdipTranslateWorldTransform", "ptr", g, "float", px / 2, "float", px / 2, "int", 0)
        return b
    }

    static Stamp(g, name, px, deg := 0) {
        DllCall("gdiplus\GdipRotateWorldTransform", "ptr", g, "float", deg, "int", 0)
        DllCall("gdiplus\GdipDrawImageRect", "ptr", g, "ptr", this.Raw(name), "float", -px / 2, "float", -px / 2, "float", px, "float", px)
        DllCall("gdiplus\GdipRotateWorldTransform", "ptr", g, "float", -deg, "int", 0)
    }

    ; A divider. Only its thin strip is drawn, because the rest of that picture is empty.
    static Line(g, name, px, deg) {
        img := this.Raw(name)
        DllCall("gdiplus\GdipGetImageWidth", "ptr", img, "uint*", &w := 0)
        DllCall("gdiplus\GdipRotateWorldTransform", "ptr", g, "float", deg, "int", 0)
        DllCall("gdiplus\GdipDrawImageRectRect", "ptr", g, "ptr", img, "float", -0.04 * px, "float", -0.5 * px, "float", 0.08 * px, "float", 0.5 * px
            , "float", 0.46 * w, "float", 0, "float", 0.08 * w, "float", 0.5 * w, "int", 2, "ptr", 0, "ptr", 0, "ptr", 0)
        DllCall("gdiplus\GdipRotateWorldTransform", "ptr", g, "float", -deg, "int", 0)
    }

    ; A texture at an exact size. Shared by every ring layout, so changing the list stays quick.
    static Plain(name, px) {
        if !this.plains.Has(name "/" px) {
            b := this.Blank(px, &g), this.Stamp(g, name, px), DllCall("gdiplus\GdipDeleteGraphics", "ptr", g)
            this.plains[name "/" px] := b
        }
        return this.plains[name "/" px]
    }

    static Key(scale, items) {
        key := scale "/" items.Length
        for i, it in items
            if it.kids
                key .= "/" i ":" it.kids.Length
        return key
    }

    ; Keeps finished pictures at the exact size on screen, so drawing stays quick.
    ; The band with its dividers, and each group's fan, become one picture each.
    static Fit(scale, items, L) {
        key := this.Key(scale, items)
        if !this.sets.Has(key)
            this.sets[key] := this.Build(scale, items, L)
        this.sized := this.sets[key]
    }

    static Build(scale, items, L) {
        n := items.Length, px := this.Even(L.disc * 444 / 182 * scale), lines := []
        loop n
            lines.Push(["divider", (A_Index - 0.5) * 360 / n])
        set := Map("paper", this.Plain("paper", px), "base", this.Kept(px "/" n "/base", () => this.Layer(px, this.Plain("ring", px), lines)))
        if !this.Fans(items)
            return set
        px := this.Even(L.disc * 3 * scale), kidStep := 52 / (L.disc * Cfg.FanIcon) * 57.29578
        set["fanpaper"] := this.Plain("fanpaper", px), fan := this.Plain("fan", px)
        for i, it in items {
            if !it.kids
                continue
            mid := (i - 1) * 360 / n, m := it.kids.Length
            set["fan" i] := this.Kept(px "/" n "/" i "/" m, () => this.FanLayer(px, fan, mid, m, kidStep))
        }
        return set
    }

    static FanLayer(px, fan, mid, m, kidStep) {
        lines := []
        loop m + 1
            lines.Push([A_Index = 1 || A_Index = m + 1 ? "fanend" : "fandivider", mid + (A_Index - 1 - m / 2) * kidStep])
        return this.Layer(px, fan, lines, [mid, m * kidStep])
    }

    ; Each layer is made once and shared by every layout that uses it.
    static Kept(key, make) {
        if !this.layers.Has(key)
            this.layers[key] := make()
        return this.layers[key]
    }

    ; Every shape the ring can take: the open windows change from one time to the next.
    static Shapes(items) {
        out := [items]
        for i, it in items {
            if !Windows.Is(it)
                continue
            loop Cfg.MaxKids {
                kids := [], kids.Length := A_Index
                shape := items.Clone(), shape[i] := it.Clone(), shape[i].kids := kids, out.Push(shape)
            }
            break
        }
        return out
    }

    ; A texture, whole or cut to a slice, with its lines on top.
    static Layer(px, img, lines, cut := 0) {
        b := this.Blank(px, &g)
        if cut
            this.Slice(g, img, cut[1], cut[2], px / 2 * 0.93, px / 3 * (Cfg.FanIn - 0.02), px / 2)
        else
            DllCall("gdiplus\GdipDrawImageRectI", "ptr", g, "ptr", img, "int", -px // 2, "int", -px // 2, "int", px, "int", px)
        for q in lines
            this.Line(g, q[1], px, q[2])
        DllCall("gdiplus\GdipDeleteGraphics", "ptr", g)
        return b
    }

    ; After the list changes, drops the layouts no screen needs any more.
    static Prune() {
        Critical
        if Ring.open || Ring.busy
            return
        items := Ring.Load(), keep := Map()
        loop MonitorGetCount() {
            scale := this.ScreenScale(A_Index)
            for shape in this.Shapes(items)
                keep[this.Key(scale, shape)] := true
        }
        used := Map()
        for key, set in this.sets.Clone() {
            if keep.Has(key) {
                for name, img in set
                    used[img] := true
            } else
                this.sets.Delete(key)
        }
        for key, img in this.layers.Clone()
            if !used.Has(img)
                DllCall("gdiplus\GdipDisposeImage", "ptr", img), this.layers.Delete(key)
    }

    static ScreenScale(i) {
        MonitorGet i, &x, &y, &x2, &y2
        return MonitorAt((x + x2) // 2, (y + y2) // 2).scale
    }

    ; Gets ready for every screen when the ring starts, so the first open is quick.
    static Ready(items) {
        L := items.Length > 8 ? Cfg.Large : Cfg.Small
        loop MonitorGetCount() {
            scale := this.ScreenScale(A_Index)
            for shape in this.Shapes(items)
                this.Fit(scale, shape, L)
            for it in items {
                this.Warm(it, 1, scale)
                if Windows.Is(it) && open := Windows.List(items)
                    for k in open
                        this.Warm(k, Cfg.KidSize, scale)
                if it.kids
                    for k in it.kids {
                        this.Warm(k, Cfg.KidSize, scale)
                        if A_Index <= 4
                            this.Warm(k, this.Mini(it.kids.Length), scale)
                    }
            }
        }
    }
}
