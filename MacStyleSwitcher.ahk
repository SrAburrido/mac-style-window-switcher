#Requires AutoHotkey v2.0
#SingleInstance Force
ProcessSetPriority("High")
A_MenuMaskKey := "vkE8"
A_IconTip := "Mac-style window switcher"

; =====================================================================
;  Mac-style window switcher
;    Alt+Tab        -> switch between APPLICATIONS (one entry per app, with icons)
;    Alt+Shift+Tab  -> same, backwards
;    Alt+º          -> switch between windows of the active app (with a list)
;    Alt+Shift+º    -> same, backwards
;
;  Inside Alt+Tab, if the selected app has several windows, a second row
;  with their live previews appears (the first window is focused automatically):
;    º (keep holding Alt) or Down arrow -> move to / cycle through the windows row
;    Up arrow                           -> back to the apps row
;    Tab                                -> next app
;  You can also click an app or a window.
;  Esc cancels; releasing Alt (or Enter) confirms.
; =====================================================================

; ---------- Settings ----------
ICON_SIZE       := 64        ; icon size in Alt+Tab
DELAY_MS        := 120       ; wait before showing the switcher (quick tap = instant switch)
BRING_ALL       := true      ; Alt+Tab brings every window of the app to the front, like on Mac
COLOR_BG        := "1E1E1E"
COLOR_SEL       := "0A84FF"
COLOR_TEXT      := "FFFFFF"

DllCall("ole32\CoInitialize", "ptr", 0)

; ---------- Hotkeys ----------
!Tab::    Switcher.Press("apps", 1)
!+Tab::   Switcher.Press("apps", -1)
!SC029::  Switcher.Press("windows", 1)     ; SC029 = the º key (above Tab)
!+SC029:: Switcher.Press("windows", -1)
~*Alt Up:: Switcher.Release()

#HotIf Switcher.active
*Esc::   Switcher.Close()
*Enter:: Switcher.Release()
*Left::  Switcher.Horizontal(-1)
*Right:: Switcher.Horizontal(1)
*Up::    Switcher.Vertical(-1)
*Down::  Switcher.Vertical(1)
#HotIf

; =====================================================================
class Switcher {
    static active := false
    static mode := ""          ; "apps" (Alt+Tab) or "windows" (Alt+º)
    static items := []
    static sel := 1            ; selected app (or window, in "windows" mode)
    static zone := "apps"      ; in Alt+Tab: row that has the focus, "apps" or "windows"
    static selW := 1           ; selected window in the windows row
    static path := ""
    static gui := ""
    static thumbs := []
    static rows := []
    static frame := []
    static frameW := []
    static cards := []
    static label := ""
    static geo := ""

    ; ---------- Input ----------
    static Press(mode, dir) {
        if this.active {
            if (this.mode = "apps" && mode = "windows") {
                this.MoveWindow(dir)         ; Alt+º inside Alt+Tab: pick a window of the app
                return
            }
            if (this.mode = mode) {
                this.Move(dir)
                return
            }
            this.Close()
        }

        if (mode = "apps") {
            items := ListApps()
            if (items.Length = 0)
                return
        } else {
            res := ListActiveAppWindows()
            items := res.windows
            if (items.Length < 2)
                return
            this.path := res.path
        }

        this.items := items, this.mode := mode, this.active := true
        n := items.Length
        this.sel := (dir > 0) ? (n >= 2 ? 2 : 1) : n
        this.selW := 1
        this.zone := (mode = "apps") ? this.InitialZone() : "apps"
        SetTimer(() => Switcher.Show(), -DELAY_MS)
    }

    ; Tab / Shift+Tab: change app (or window, in Alt+º mode)
    static Move(dir) {
        if !this.active
            return
        n := this.items.Length
        if (this.mode = "apps") {
            before := this.items[this.sel].windows.Length
            this.sel := Mod(this.sel - 1 + dir + n, n) + 1
            this.selW := 1
            this.zone := this.InitialZone()
            after := this.items[this.sel].windows.Length
            if !this.gui
                return
            if (before >= 2 || after >= 2)
                this.Build()                 ; the windows row appears, changes or disappears
            else
                this.Refresh()
        } else {
            this.sel := Mod(this.sel - 1 + dir + n, n) + 1
            if this.gui
                this.Refresh()
        }
    }

    ; If the selected app has several windows, focus goes straight to the first one
    static InitialZone() {
        return (this.items[this.sel].windows.Length >= 2) ? "windows" : "apps"
    }

    ; Alt+º or arrows inside the windows row
    static MoveWindow(dir) {
        if (!this.active || this.mode != "apps")
            return
        n := this.items[this.sel].windows.Length
        if (n < 2)
            return
        if (this.zone = "apps") {
            this.zone := "windows"
            this.selW := (dir > 0) ? 1 : n
        } else
            this.selW := Mod(this.selW - 1 + dir + n, n) + 1
        if this.gui
            this.Refresh()
    }

    static Horizontal(dir) {
        if (this.mode = "apps" && this.zone = "windows")
            this.MoveWindow(dir)
        else
            this.Move(dir)
    }

    static Vertical(dir) {
        if !this.active
            return
        if (this.mode != "apps") {
            this.Move(dir)
            return
        }
        if (dir > 0 && this.zone = "apps" && this.items[this.sel].windows.Length >= 2)
            this.zone := "windows", this.selW := 1
        else if (dir < 0)
            this.zone := "apps"
        if this.gui
            this.Refresh()
    }

    static ClickApp(i, *) {
        if !this.active
            return
        this.sel := i, this.zone := "apps"
        this.Release()
    }

    static ClickWindow(j, *) {
        if !this.active
            return
        this.zone := "windows", this.selW := j
        this.Release()
    }

    static Release() {
        if !this.active
            return
        item := this.items[this.sel], mode := this.mode
        zone := this.zone, selW := this.selW
        this.Close()
        if (mode = "apps") {
            if (zone = "windows") {
                try WinActivate(item.windows[selW])
            } else {
                ActivateApp(item)
            }
        } else {
            try WinActivate(item)
        }
    }

    static Close() {
        this.active := false
        this.RemoveThumbnails()
        if this.gui {
            try this.gui.Destroy()
            this.gui := ""
        }
        this.rows := [], this.frame := [], this.frameW := [], this.cards := [], this.label := ""
    }

    static RemoveThumbnails() {
        for t in this.thumbs
            DllCall("dwmapi\DwmUnregisterThumbnail", "ptr", t)
        this.thumbs := []
    }

    ; ---------- UI ----------
    static Show() {
        if (!this.active || this.gui)
            return
        this.Build()
    }

    ; Creates the switcher window (or rebuilds it if already visible) without flicker:
    ; the new one is shown first and the old one is destroyed afterwards.
    static Build() {
        oldGui := this.gui
        oldThumbs := this.thumbs
        this.thumbs := []
        this.rows := [], this.frame := [], this.frameW := [], this.cards := []

        g := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000")   ; does not steal focus
        g.BackColor := COLOR_BG
        g.MarginX := 0, g.MarginY := 0
        g.SetFont("s11 c" COLOR_TEXT, "Segoe UI")

        if (this.mode = "apps")
            size := this.BuildApps(g)
        else
            size := this.BuildWindows(g)

        corners := 2   ; rounded corners on Windows 11
        try DllCall("dwmapi\DwmSetWindowAttribute", "ptr", g.Hwnd, "uint", 33, "int*", &corners, "uint", 4)
        this.gui := g
        g.Show(this.ShowOptions(size))
        this.thumbs := this.RegisterThumbnails(g)
        this.Refresh()

        for t in oldThumbs
            DllCall("dwmapi\DwmUnregisterThumbnail", "ptr", t)
        if oldGui
            try oldGui.Destroy()
    }

    ; Position of the switcher. In Alt+Tab mode the vertical centre is computed from the
    ; apps row only, so the icons stay put when the windows row appears below them.
    static ShowOptions(size) {
        opts := Format("w{} h{} NoActivate", size.w, size.h)
        if !size.HasOwnProp("appsH")
            return opts
        f := A_ScreenDPI / 96          ; Show's x/y are in real pixels, w/h are DPI-scaled
        MonitorGetWorkArea(MonitorGetPrimary(), &left, &top, &right, &bottom)
        x := left + ((right - left) - Round(size.w * f)) // 2
        y := top + ((bottom - top) - Round(size.appsH * f)) // 2
        return Format("x{} y{} ", x, y) opts
    }

    static BuildApps(g) {
        n := this.items.Length
        s := (n > 12) ? 48 : ICON_SIZE
        pad := 14, m := 12
        cell := s + 2 * pad
        appsWidth := 2 * m + n * cell

        ; Windows row for the selected app (only if it has 2 or more)
        ws := this.items[this.sel].windows
        nw := ws.Length
        windowsWidth := 0
        if (nw >= 2) {
            gap := 16
            cardW := Max(110, Min(200, (1400 - 2 * m - (nw - 1) * gap) // nw))
            cardH := Round(cardW * 0.62)
            windowsWidth := 2 * m + nw * cardW + (nw - 1) * gap
        }

        W := Max(appsWidth, windowsWidth, 320)
        ox := (W - n * cell) // 2
        this.geo := {cell: cell, m: m, ox: ox}

        for i, app in this.items {
            x := ox + (i - 1) * cell + pad
            pos := Format("x{} y{} w{} h{}", x, m + pad, s, s)
            hIcon := AppIcon(app.path, Round(s * A_ScreenDPI / 96), app.windows.Length)
            pic := ""
            if hIcon
                pic := g.Add("Picture", pos, "HICON:*" hIcon)
            else
                try pic := g.Add("Picture", pos " Icon1", app.path)
            if pic
                pic.OnEvent("Click", ObjBindMethod(Switcher, "ClickApp", i))
        }
        Loop 4
            this.frame.Push(g.Add("Text", "x0 y0 w1 h1 Background" COLOR_SEL))
        this.label := g.Add("Text", Format("x0 y{} w{} h26 Center 0x80", m + cell + 2, W))
        H := 2 * m + cell + 30
        appsH := H

        if (nw >= 2) {
            g.Add("Text", Format("x{} y{} w{} h1 Background3A3A3A", m, H, W - 2 * m))   ; separator
            y0 := H + 14
            oxW := (W - (nw * cardW + (nw - 1) * gap)) // 2
            g.SetFont("s9 cC8C8C8")
            for j, h in ws {
                x := oxW + (j - 1) * (cardW + gap)
                minimized := false
                try minimized := (WinGetMinMax(h) = -1)
                ; Thumbnail background (the window's live preview is drawn on top of it)
                bg := g.Add("Text", Format("x{} y{} w{} h{} Center 0x280 Background2A2A2A", x, y0, cardW, cardH)
                    , minimized ? "Minimized" : "")
                bg.OnEvent("Click", ObjBindMethod(Switcher, "ClickWindow", j))
                title := ""
                try title := WinGetTitle(h)
                t := g.Add("Text", Format("x{} y{} w{} h20 Center 0x4080", x, y0 + cardH + 6, cardW), title)
                t.OnEvent("Click", ObjBindMethod(Switcher, "ClickWindow", j))
                this.cards.Push({x: x, y: y0, w: cardW, h: cardH, hwnd: h, min: minimized})
            }
            g.SetFont("s11 c" COLOR_TEXT)
            Loop 4
                this.frameW.Push(g.Add("Text", "x0 y0 w1 h1 Hidden Background" COLOR_SEL))
            H := y0 + cardH + 6 + 20 + m
        }
        return {w: W, h: H, appsH: appsH}
    }

    static BuildWindows(g) {
        W := 560, m := 10, rowH := 30
        g.SetFont("s10 c999999")
        g.Add("Text", Format("x{} y{} w{} h22 0x80", m + 10, m, W - 2 * m - 10), AppName(this.path))
        g.SetFont("s11 c" COLOR_TEXT)
        y := m + 26
        for h in this.items {
            t := ""
            try t := WinGetTitle(h)
            try {
                if (WinGetMinMax(h) = -1)
                    t .= "   (minimized)"
            }
            opts := Format("x{} y{} w{} h{} 0x280 Background{}", m, y, W - 2 * m, rowH, COLOR_BG)
            this.rows.Push(g.Add("Text", opts, "   " t))
            y += rowH
        }
        return {w: W, h: y + m}
    }

    ; Live window previews (the same ones the taskbar uses)
    static RegisterThumbnails(g) {
        thumbs := []
        f := A_ScreenDPI / 96
        for t in this.cards {
            if t.min
                continue
            hT := 0
            if (DllCall("dwmapi\DwmRegisterThumbnail", "ptr", g.Hwnd, "ptr", t.hwnd, "ptr*", &hT) != 0 || !hT)
                continue
            thumbs.Push(hT)

            sz := Buffer(8, 0)
            DllCall("dwmapi\DwmQueryThumbnailSourceSize", "ptr", hT, "ptr", sz)
            sw := NumGet(sz, 0, "int"), sh := NumGet(sz, 4, "int")
            bx := Round(t.x * f), by := Round(t.y * f), bw := Round(t.w * f), bh := Round(t.h * f)
            if (sw > 0 && sh > 0) {
                scale := Min(bw / sw, bh / sh, 1.0)
                tw := Round(sw * scale), th := Round(sh * scale)
            } else
                tw := bw, th := bh
            l := bx + (bw - tw) // 2, tp := by + (bh - th) // 2

            p := Buffer(48, 0)
            NumPut("uint", 0x1 | 0x4 | 0x8 | 0x10, p, 0)            ; destination, opacity, visible, client area only
            NumPut("int", l, "int", tp, "int", l + tw, "int", tp + th, p, 4)
            NumPut("uchar", 255, p, 36)
            NumPut("int", 1, p, 40)
            NumPut("int", 0, p, 44)
            DllCall("dwmapi\DwmUpdateThumbnailProperties", "ptr", hT, "ptr", p)
        }
        return thumbs
    }

    static Refresh() {
        if !this.gui
            return
        if (this.mode = "apps") {
            geo := this.geo, b := 3
            x := geo.ox + (this.sel - 1) * geo.cell + 3
            y := geo.m + 3
            l := geo.cell - 6
            appColor := (this.zone = "apps") ? COLOR_SEL : "6A6A6A"   ; grey when the focus is on the windows row
            SetFrame(this.frame, x, y, l, l, b, appColor)
            this.label.Value := this.items[this.sel].name

            if this.frameW.Length {
                if (this.zone = "windows" && this.selW <= this.cards.Length) {
                    t := this.cards[this.selW]
                    SetFrame(this.frameW, t.x - 5, t.y - 5, t.w + 10, t.h + 10, b, COLOR_SEL)
                    for c in this.frameW
                        c.Visible := true
                } else {
                    for c in this.frameW
                        c.Visible := false
                }
            }
            try WinRedraw("ahk_id " this.gui.Hwnd)
        } else {
            for i, c in this.rows {
                c.Opt("Background" (i = this.sel ? COLOR_SEL : COLOR_BG))
                c.Redraw()
            }
        }
    }
}

SetFrame(frame, x, y, w, h, b, color) {
    frame[1].Move(x, y, w, b)
    frame[2].Move(x, y + h - b, w, b)
    frame[3].Move(x, y, b, h)
    frame[4].Move(x + w - b, y, b, h)
    for c in frame {
        c.Opt("Background" color)
        c.Redraw()
    }
}

; =====================================================================
;  Windows and applications
; =====================================================================

; Apps ordered by recent use (Z-order), with the active one first
ListApps() {
    apps := [], idx := Map()
    for h in WinGetList() {
        if !IsNormalWindow(h)
            continue
        try path := WinGetProcessPath(h)
        catch
            continue
        if !idx.Has(path) {
            apps.Push({path: path, name: AppName(path), windows: []})
            idx[path] := apps.Length
        }
        apps[idx[path]].windows.Push(h)
    }
    ; "Always on top" windows mess with the Z-order: force the active app to the front
    try {
        activePath := WinGetProcessPath(WinGetID("A"))
        if (idx.Has(activePath) && idx[activePath] != 1)
            apps.InsertAt(1, apps.RemoveAt(idx[activePath]))
    }
    return apps
}

; Windows of the active app, with the active one first
ListActiveAppWindows() {
    try {
        activeWin := WinGetID("A")
        path := WinGetProcessPath(activeWin)
    } catch
        return {path: "", windows: []}

    ws := [activeWin]
    for h in WinGetList() {
        if (h = activeWin || !IsNormalWindow(h))
            continue
        try p := WinGetProcessPath(h)
        catch
            continue
        if (p = path)
            ws.Push(h)
    }
    return {path: path, windows: ws}
}

; App icon at the exact pixel size, using the same high-quality scaling as File Explorer.
; Loading the icon straight from the .exe makes Windows resize it badly (jagged or blurry)
; when the executable doesn't ship that size, as happens with Chrome or Discord.
; If the app has 2 or more windows, the badge with the count is drawn into the icon itself.
AppIcon(path, px, num) {
    static cache := Map()
    key := path "|" px "|" num
    if cache.Has(key)
        return cache[key]

    hIcon := 0, factory := 0, hbm := 0
    iid := Buffer(16)
    DllCall("ole32\CLSIDFromString", "wstr", "{bcc18b79-ba16-442f-80c4-8a59c30c463b}", "ptr", iid)  ; IShellItemImageFactory
    try {
        if (DllCall("shell32\SHCreateItemFromParsingName", "wstr", path, "ptr", 0, "ptr", iid, "ptr*", &factory) = 0 && factory) {
            ; GetImage(SIZE, SIIGBF_ICONONLY, &HBITMAP)
            if (ComCall(3, factory, "int64", px | (px << 32), "uint", 0x4, "ptr*", &hbm, "int") = 0 && hbm)
                hIcon := ComposeIcon(hbm, num)
        }
    }
    if factory
        ObjRelease(factory)
    if hbm
        DllCall("DeleteObject", "ptr", hbm)

    cache[key] := hIcon
    return hIcon
}

; Turns the icon bitmap into an HICON (with transparency) and adds the badge
ComposeIcon(hbm, num) {
    StartGdip()
    bm := Buffer(32, 0)
    DllCall("gdi32\GetObjectW", "ptr", hbm, "int", bm.Size, "ptr", bm)
    w := NumGet(bm, 4, "int"), h := Abs(NumGet(bm, 8, "int"))
    if (w <= 0 || h <= 0)
        return 0

    ; Copy the pixels (32-bit with alpha, top-down)
    bits := Buffer(w * h * 4, 0)
    bi := Buffer(40, 0)
    NumPut("uint", 40, bi, 0), NumPut("int", w, bi, 4), NumPut("int", -h, bi, 8)
    NumPut("ushort", 1, bi, 12), NumPut("ushort", 32, bi, 14)
    hdc := DllCall("GetDC", "ptr", 0, "ptr")
    ok := DllCall("gdi32\GetDIBits", "ptr", hdc, "ptr", hbm, "uint", 0, "uint", h, "ptr", bits, "ptr", bi, "uint", 0)
    DllCall("ReleaseDC", "ptr", 0, "ptr", hdc)
    if !ok
        return 0

    pBmp := 0, hIcon := 0
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", w, "int", h, "int", w * 4, "int", 0xE200B, "ptr", bits, "ptr*", &pBmp)  ; 32bpp PARGB
    if !pBmp
        return 0
    if (num >= 2)
        DrawBadge(pBmp, w, h, num)
    DllCall("gdiplus\GdipCreateHICONFromBitmap", "ptr", pBmp, "ptr*", &hIcon)
    DllCall("gdiplus\GdipDisposeImage", "ptr", pBmp)
    return hIcon
}

; Perfect beige circle (anti-aliased) in the bottom-left corner, with the count in bold
DrawBadge(pBmp, w, h, num) {
    text := (num > 99) ? "99+" : String(num)
    d := Round(Min(w, h) * 0.32)              ; circle diameter
    ring := Max(2, Round(d * 0.10))           ; background-coloured ring to separate it from the icon
    cx := ring, cy := h - d - ring            ; top-left corner of the circle

    g := 0, brush := 0, family := 0, font := 0, fmt := 0
    DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", pBmp, "ptr*", &g)
    DllCall("gdiplus\GdipSetSmoothingMode", "ptr", g, "int", 4)        ; AntiAlias
    DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 2)      ; HighQuality
    DllCall("gdiplus\GdipSetTextRenderingHint", "ptr", g, "int", 4)    ; AntiAlias

    ; Outer ring and circle
    DllCall("gdiplus\GdipCreateSolidFill", "uint", 0xFF000000 | Integer("0x" COLOR_BG), "ptr*", &brush)
    DllCall("gdiplus\GdipFillEllipse", "ptr", g, "ptr", brush, "float", 0, "float", cy - ring, "float", d + 2 * ring, "float", d + 2 * ring)
    DllCall("gdiplus\GdipSetSolidFillColor", "ptr", brush, "uint", 0xFFF2E6C4)
    DllCall("gdiplus\GdipFillEllipse", "ptr", g, "ptr", brush, "float", cx, "float", cy, "float", d, "float", d)

    ; Bold count, centred in the circle
    fontSize := d * ((StrLen(text) = 1) ? 0.66 : (StrLen(text) = 2) ? 0.52 : 0.40)
    DllCall("gdiplus\GdipCreateFontFamilyFromName", "wstr", "Segoe UI", "ptr", 0, "ptr*", &family)
    DllCall("gdiplus\GdipCreateFont", "ptr", family, "float", fontSize, "int", 1, "int", 2, "ptr*", &font)   ; Bold, pixels
    DllCall("gdiplus\GdipCreateStringFormat", "int", 0x5000, "ushort", 0, "ptr*", &fmt)                      ; NoWrap | NoClip
    DllCall("gdiplus\GdipSetStringFormatAlign", "ptr", fmt, "int", 1)
    DllCall("gdiplus\GdipSetStringFormatLineAlign", "ptr", fmt, "int", 1)
    rect := Buffer(16)
    offX := Round(Min(w, h) / 64)            ; ~1 px at 64 px (scales with the icon size)
    offY := Max(1, Round(Min(w, h) / 32))     ; ~2 px at 64 px
    NumPut("float", cx + offX, "float", cy - d * 0.04 + offY, "float", d, "float", d, rect)
    DllCall("gdiplus\GdipSetSolidFillColor", "ptr", brush, "uint", 0xFF3A3226)
    DllCall("gdiplus\GdipDrawString", "ptr", g, "wstr", text, "int", -1, "ptr", font, "ptr", rect, "ptr", fmt, "ptr", brush)

    DllCall("gdiplus\GdipDeleteStringFormat", "ptr", fmt)
    DllCall("gdiplus\GdipDeleteFont", "ptr", font)
    DllCall("gdiplus\GdipDeleteFontFamily", "ptr", family)
    DllCall("gdiplus\GdipDeleteBrush", "ptr", brush)
    DllCall("gdiplus\GdipDeleteGraphics", "ptr", g)
}

StartGdip() {
    static token := 0
    if token
        return
    DllCall("LoadLibrary", "str", "gdiplus", "ptr")
    si := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
    NumPut("uint", 1, si, 0)
    DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", si, "ptr", 0)
}

ActivateApp(app) {
    visible := []
    for h in app.windows {
        try {
            if (WinGetMinMax(h) != -1)
                visible.Push(h)
        }
    }
    if (visible.Length = 0) {
        try WinActivate(app.windows[1])    ; all minimized: restore the most recent one
        return
    }
    try WinActivate(visible[1])
    if BRING_ALL {
        ; Place the app's other windows right below it, keeping their order
        Loop visible.Length - 1
            DllCall("SetWindowPos", "ptr", visible[A_Index + 1], "ptr", visible[A_Index]
                , "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x13)   ; NOSIZE|NOMOVE|NOACTIVATE
    }
}

IsNormalWindow(h) {
    try {
        if (WinGetTitle(h) = "")
            return false
        ex := WinGetExStyle(h)
        if (ex & 0x80) || (ex & 0x08000000)          ; WS_EX_TOOLWINDOW / WS_EX_NOACTIVATE
            return false
        if (WinGetClass(h) ~= "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd)$")
            return false
    } catch
        return false
    ; Skip windows hidden by Windows (other virtual desktops, suspended apps)
    cloaked := 0
    DllCall("dwmapi\DwmGetWindowAttribute", "ptr", h, "uint", 14, "uint*", &cloaked, "uint", 4)
    return !cloaked
}

AppName(path) {
    static cache := Map()
    if cache.Has(path)
        return cache[path]
    name := FileDescription(path)
    if (name = "")
        SplitPath(path, , , , &name)
    cache[path] := name
    return name
}

; Reads the executable's "FileDescription" (e.g. "Google Chrome")
FileDescription(path) {
    try {
        size := DllCall("version\GetFileVersionInfoSizeW", "str", path, "ptr", 0, "uint")
        if !size
            return ""
        buf := Buffer(size)
        if !DllCall("version\GetFileVersionInfoW", "str", path, "uint", 0, "uint", size, "ptr", buf)
            return ""
        pTrans := 0, len := 0
        if !DllCall("version\VerQueryValueW", "ptr", buf, "str", "\VarFileInfo\Translation", "ptr*", &pTrans, "uint*", &len) || len < 4
            return ""
        sub := Format("\StringFileInfo\{:04X}{:04X}\FileDescription", NumGet(pTrans, 0, "ushort"), NumGet(pTrans, 2, "ushort"))
        pStr := 0
        if !DllCall("version\VerQueryValueW", "ptr", buf, "str", sub, "ptr*", &pStr, "uint*", &len) || !len
            return ""
        return Trim(StrGet(pStr))
    }
    return ""
}
