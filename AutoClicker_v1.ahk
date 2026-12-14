#Requires AutoHotkey v2.0
#SingleInstance Force
CoordMode "Mouse", "Screen"
DetectHiddenWindows true

; ===== State =====
points := []          ; each: {gui, txt, delay, mode}   mode: 1 = single click, 2 = press & hold
markerMap := Map()    ; marker hwnd -> true
running := false
idx := 1
rounds := 0
clicks := 0
limitRounds := 0
markersVisible := true
held := false
heldBtn := "Left"
curP := ""
baseW := 0
baseH := 0
layout := []          ; resize layout info
profFile := A_ScriptDir "\AutoClicker_Profiles.ini"

; ===== Hotkeys =====
hkDefault := Map("toggle", "F6", "add", "F7", "del", "F8")
hkKey := Map("toggle", "", "add", "", "del", "")      ; currently registered keys
hkFunc := Map("toggle", ToggleClicking, "add", AddPointAtMouse, "del", RemovePointHotkey)
hkEdit := Map()                                        ; filled after the GUI is built

; ===== Main GUI =====
g := Gui("+AlwaysOnTop +Resize", "Auto Clicker - Multi Point")
g.SetFont("s9", "Segoe UI")

; Profiles
g.AddText("x15 y14", "Profile:")
cbProf := g.AddComboBox("x65 y10 w150")
btnSave := g.AddButton("x222 y9 w44 h24", "Save")
btnLoad := g.AddButton("x270 y9 w44 h24", "Load")
btnProfDel := g.AddButton("x318 y9 w42 h24", "Del")

; Point list:  # | X | Y | Click mode | Delay
lv := g.AddListView("x10 y42 w350 h100 Grid -Multi", ["#", "X", "Y", "Click mode", "Delay (ms)"])
lv.ModifyCol(1, 32)
lv.ModifyCol(2, 48)
lv.ModifyCol(3, 48)
lv.ModifyCol(4, 95)
lv.ModifyCol(5, 95)

btnAdd := g.AddButton("x10 y150 w110 h26", "+ Add point")
btnDel := g.AddButton("x126 y150 w110 h26", "- Remove")
btnHide := g.AddButton("x242 y150 w118 h26", "Hide markers")

; Delay
gbDelay := g.AddGroupBox("x10 y184 w350 h52", "Delay")
g.AddText("x20 y208", "Set all points to:")
edGlobal := g.AddEdit("x125 y205 w65 Number Limit9", "1000")
g.AddText("x195 y208", "ms")
btnApply := g.AddButton("x225 y204 w80 h24", "Apply all")

; Randomization
gbRand := g.AddGroupBox("x10 y242 w350 h84", "Anti-bot randomization")
chkJit := g.AddCheckbox("x20 y263 Checked", "Random delay  ±")
edJit := g.AddEdit("x135 y260 w50 Number Limit5", "20")
ddlJit := g.AddDropDownList("x190 y260 w50 Choose1", ["%", "ms"])
chkPos := g.AddCheckbox("x20 y292 Checked", "Random click position  ±")
edPos := g.AddEdit("x172 y289 w45 Number Limit3", "3")
g.AddText("x222 y292", "px")

; Click options (click mode is now set per point in the list)
gbClick := g.AddGroupBox("x10 y332 w350 h112", "Click options")
g.AddText("x20 y357", "Button:")
ddlBtn := g.AddDropDownList("x70 y353 w70 Choose1", ["Left", "Right", "Middle"])
g.AddText("x20 y387", "Hold time:")
edHold := g.AddEdit("x85 y384 w55 Number Limit5", "150")
g.AddText("x145 y387", "ms   random ±")
edHoldJit := g.AddEdit("x225 y384 w45 Number Limit4", "30")
g.AddText("x275 y387", "ms")
rbInf := g.AddRadio("x20 y417 Checked", "Loop forever")
rbTimes := g.AddRadio("x135 y417", "Loop")
edTimes := g.AddEdit("x185 y414 w50 Number Limit6", "10")
g.AddText("x240 y417", "rounds")

; Hotkeys
gbHot := g.AddGroupBox("x10 y452 w350 h100", "Hotkeys")
g.AddText("x20 y477", "Start / Stop:")
edHot := g.AddEdit("x135 y474 w70", hkDefault["toggle"])
btnHot := g.AddButton("x213 y473 w50 h24", "Set")
g.AddText("x20 y503", "Add at mouse:")
edHotAdd := g.AddEdit("x135 y500 w70", hkDefault["add"])
btnHotAdd := g.AddButton("x213 y499 w50 h24", "Set")
g.AddText("x20 y529", "Remove point:")
edHotDel := g.AddEdit("x135 y526 w70", hkDefault["del"])
btnHotDel := g.AddButton("x213 y525 w50 h24", "Set")

hkEdit["toggle"] := edHot
hkEdit["add"] := edHotAdd
hkEdit["del"] := edHotDel

; Start / Stop
btnStart := g.AddButton("x10 y562 w172 h34", "Start")
btnStop := g.AddButton("x188 y562 w172 h34 Disabled", "Stop")
txtStatus := g.AddText("x10 y604 w350", "Status: Stopped   |   Round: 0   |   Clicks: 0")

btnSave.OnEvent("Click", SaveProfile)
btnLoad.OnEvent("Click", LoadProfile)
btnProfDel.OnEvent("Click", DeleteProfile)
btnAdd.OnEvent("Click", AddPoint)
btnDel.OnEvent("Click", DelPoint)
btnHide.OnEvent("Click", ToggleMarkers)
btnApply.OnEvent("Click", ApplyAllDelay)
btnStart.OnEvent("Click", StartClicking)
btnStop.OnEvent("Click", StopClicking)
btnHot.OnEvent("Click", (*) => ChangeHotkey("toggle"))
btnHotAdd.OnEvent("Click", (*) => ChangeHotkey("add"))
btnHotDel.OnEvent("Click", (*) => ChangeHotkey("del"))
lv.OnEvent("DoubleClick", OnRowDblClick)
lv.OnEvent("ContextMenu", OnLvContext)
g.OnEvent("Size", OnSize)
g.OnEvent("Close", (*) => ExitApp())

; Let user drag marker windows
OnMessage(0x201, OnLButtonDown)

g.Show("w370")
InitLayout()

; Always start from defaults (saved profiles are only used when you Load them)
try IniDelete(profFile, "_last")
ResetToDefaults()
RefreshProfiles()
SetTimer(RefreshList, 250)

; ===== Resizing =====
InitLayout() {
    global baseW, baseH
    g.GetClientPos(, , &baseW, &baseH)
    lv.GetPos(, &ly, , &lh)
    lvBottom := ly + lh

    ; flags: W = stretch width, H = stretch height, X = move right, Y = move down,
    ;        L = left half of a pair, R = right half of a pair
    over := Map()
    over[lv.Hwnd] := "WH"
    over[cbProf.Hwnd] := "W"
    over[btnSave.Hwnd] := "X"
    over[btnLoad.Hwnd] := "X"
    over[btnProfDel.Hwnd] := "X"
    over[btnHide.Hwnd] := "XY"
    over[gbDelay.Hwnd] := "YW"
    over[gbRand.Hwnd] := "YW"
    over[gbClick.Hwnd] := "YW"
    over[gbHot.Hwnd] := "YW"
    over[btnStart.Hwnd] := "YL"
    over[btnStop.Hwnd] := "YR"
    over[txtStatus.Hwnd] := "YW"

    for hwnd, c in g {
        c.GetPos(&x, &y, &w, &h)
        m := (y >= lvBottom) ? "Y" : ""
        if over.Has(hwnd)
            m := over[hwnd]
        layout.Push({c: c, x: x, y: y, w: w, h: h, m: m})
    }

    ; the list may shrink to 60px high, everything else keeps its size
    g.Opt("+MinSize" baseW "x" (baseH - (lh - 60) - 10))
}

OnSize(thisGui, minMax, w, h) {
    if minMax = -1 || baseW = 0
        return
    dw := w - baseW
    dh := h - baseH
    for it in layout {
        nx := it.x
        ny := it.y
        nw := it.w
        nh := it.h
        if InStr(it.m, "W")
            nw += dw
        if InStr(it.m, "H")
            nh += dh
        if InStr(it.m, "Y")
            ny += dh
        if InStr(it.m, "X")
            nx += dw
        if InStr(it.m, "L")
            nw += dw // 2
        if InStr(it.m, "R") {
            nx += dw // 2
            nw += dw - dw // 2
        }
        if InStr(it.m, "H")
            it.c.Move(nx, ny, nw, nh)
        else
            it.c.Move(nx, ny, nw)
    }
}

; ===== Helpers =====
OnLButtonDown(wParam, lParam, msg, hwnd) {
    if markerMap.Has(hwnd) {
        PostMessage(0xA1, 2, 0, , "ahk_id " hwnd)  ; drag window
        return 0
    }
}

SetClickThrough(mg, on) {
    WinSetExStyle(on ? "+0x20" : "-0x20", "ahk_id " mg.Hwnd)
}

ToInt(v, default := 0) {
    return IsInteger(v) ? Integer(v) : default
}

Notify(msg) {
    ToolTip(msg)
    SetTimer(() => ToolTip(), -1500)
}

ModeText(m) {
    return (m = 2) ? "Hold" : "Single"
}

ResetToDefaults() {
    ClearPoints()
    edGlobal.Value := "1000"
    chkJit.Value := 1
    edJit.Value := "20"
    ddlJit.Choose(1)
    chkPos.Value := 1
    edPos.Value := "3"
    ddlBtn.Choose(1)
    edHold.Value := "150"
    edHoldJit.Value := "30"
    rbInf.Value := 1
    rbTimes.Value := 0
    edTimes.Value := "10"
    ApplyHotkeys(hkDefault.Clone(), hkDefault)
}

; ===== Points =====
AddPoint(*) {
    n := points.Length + 1
    cx := 100 + Mod(A_ScreenWidth // 2 + (n - 1) * 60, Max(A_ScreenWidth - 200, 100))
    cy := A_ScreenHeight // 2
    AddPointAt(cx, cy, Max(1, ToInt(edGlobal.Value, 1000)))
}

; Hotkey: add a point exactly where the mouse is pointing
AddPointAtMouse(*) {
    if running
        return
    MouseGetPos(&mx, &my)
    AddPointAt(mx, my, Max(1, ToInt(edGlobal.Value, 1000)))
}

AddPointAt(cx, cy, d, mode := 1) {
    if !markersVisible
        ToggleMarkers()
    n := points.Length + 1
    mg := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000")
    mg.MarginX := 0
    mg.MarginY := 0
    mg.BackColor := "E74C3C"
    mg.SetFont("s11 bold cWhite", "Segoe UI")
    t := mg.AddText("x0 y0 w36 h36 Center 0x200 BackgroundTrans", n)
    mg.Show("w36 h36 NoActivate")
    WinGetPos(, , &w, &h, "ahk_id " mg.Hwnd)
    WinMove(cx - w // 2, cy - h // 2, , , "ahk_id " mg.Hwnd)
    WinSetRegion("0-0 W" w " H" h " E", "ahk_id " mg.Hwnd)   ; round marker
    WinSetTransparent(215, "ahk_id " mg.Hwnd)

    markerMap[mg.Hwnd] := true
    points.Push({gui: mg, txt: t, delay: d, mode: mode})
    if running
        SetClickThrough(mg, true)
    RefreshList()
}

ClearPoints() {
    for p in points
        p.gui.Destroy()
    points.Length := 0
    markerMap.Clear()
}

RemoveRow(row) {
    if row < 1 || row > points.Length
        return
    p := points.RemoveAt(row)
    markerMap.Delete(p.gui.Hwnd)
    p.gui.Destroy()
    for i, q in points
        q.txt.Text := i
    RefreshList()
}

DelPoint(*) {
    if points.Length = 0
        return
    row := lv.GetNext(0)
    if !row
        row := points.Length
    RemoveRow(row)
}

; Hotkey: remove the marker under the mouse; otherwise the selected row; otherwise the last point
RemovePointHotkey(*) {
    if running || points.Length = 0
        return
    MouseGetPos(, , &win)
    row := 0
    if markerMap.Has(win) {
        for i, p in points {
            if p.gui.Hwnd = win {
                row := i
                break
            }
        }
    }
    if !row
        row := lv.GetNext(0)
    if !row
        row := points.Length
    RemoveRow(row)
}

ToggleMarkers(*) {
    global markersVisible
    markersVisible := !markersVisible
    for p in points {
        if markersVisible
            p.gui.Show("NoActivate")
        else
            p.gui.Hide()
    }
    btnHide.Text := markersVisible ? "Hide markers" : "Show markers"
}

ApplyAllDelay(*) {
    d := Max(1, ToInt(edGlobal.Value, 1000))
    for p in points
        p.delay := d
    RefreshList()
}

RefreshList(*) {
    while lv.GetCount() < points.Length
        lv.Add("", "", "", "", "", "")
    while lv.GetCount() > points.Length
        lv.Delete(lv.GetCount())
    for i, p in points {
        WinGetPos(&x, &y, &w, &h, "ahk_id " p.gui.Hwnd)
        cx := x + w // 2
        cy := y + h // 2
        d := p.delay
        mt := ModeText(p.mode)
        if lv.GetText(i, 1) != i || lv.GetText(i, 2) != cx
            || lv.GetText(i, 3) != cy || lv.GetText(i, 4) != mt
            || lv.GetText(i, 5) != d
            lv.Modify(i, "", i, cx, cy, mt, d)
    }
}

; Which column (1-based) is under the mouse in the ListView
HitCol() {
    pt := Buffer(8, 0)
    DllCall("GetCursorPos", "Ptr", pt)
    DllCall("ScreenToClient", "Ptr", lv.Hwnd, "Ptr", pt)
    inf := Buffer(24, 0)
    NumPut("Int", NumGet(pt, 0, "Int"), "Int", NumGet(pt, 4, "Int"), inf, 0)
    SendMessage(0x1039, 0, inf, lv)   ; LVM_SUBITEMHITTEST
    return NumGet(inf, 16, "Int") + 1
}

OnRowDblClick(ctrl, row) {
    if !row || row > points.Length
        return
    if HitCol() = 4
        PickMode(row)
    else
        EditDelay(row)
}

OnLvContext(ctrl, item, isRight, x, y) {
    if item > 0 && item <= points.Length
        PickMode(item)
}

PickMode(row) {
    m := Menu()
    m.Add("Single click", (*) => SetMode(row, 1))
    m.Add("Press && hold", (*) => SetMode(row, 2))
    m.Check(points[row].mode = 2 ? "Press && hold" : "Single click")
    m.Show()
}

SetMode(row, mode) {
    if row < 1 || row > points.Length
        return
    points[row].mode := mode
    RefreshList()
}

EditDelay(row) {
    if !row || row > points.Length
        return
    ib := InputBox("Delay after clicking point " row " (ms):", "Edit delay", "w260 h130", points[row].delay)
    if ib.Result = "OK" && IsInteger(ib.Value) && Integer(ib.Value) >= 1 {
        points[row].delay := Integer(ib.Value)
        RefreshList()
    }
}

; ===== Save / Load =====
SaveSettings(sec) {
    try IniDelete(profFile, sec)
    pts := ""
    for i, p in points {
        WinGetPos(&x, &y, &w, &h, "ahk_id " p.gui.Hwnd)
        pts .= (i > 1 ? ";" : "") . Format("{1},{2},{3},{4}", x + w // 2, y + h // 2, p.delay, p.mode)
    }
    try {
        IniWrite(points.Length, profFile, sec, "Count")
        IniWrite(pts, profFile, sec, "Points")
        IniWrite(edGlobal.Value, profFile, sec, "Global")
        IniWrite(chkJit.Value, profFile, sec, "JitOn")
        IniWrite(edJit.Value, profFile, sec, "Jit")
        IniWrite(ddlJit.Value, profFile, sec, "JitUnit")
        IniWrite(chkPos.Value, profFile, sec, "PosOn")
        IniWrite(edPos.Value, profFile, sec, "Pos")
        IniWrite(ddlBtn.Value, profFile, sec, "Btn")
        IniWrite(edHold.Value, profFile, sec, "Hold")
        IniWrite(edHoldJit.Value, profFile, sec, "HoldJit")
        IniWrite(rbInf.Value, profFile, sec, "Inf")
        IniWrite(edTimes.Value, profFile, sec, "Times")
        IniWrite(hkKey["toggle"], profFile, sec, "HkToggle")
        IniWrite(hkKey["add"], profFile, sec, "HkAdd")
        IniWrite(hkKey["del"], profFile, sec, "HkDel")
        return true
    } catch {
        return false
    }
}

LoadSettings(sec) {
    if IniRead(profFile, sec, "Count", "") = ""
        return false
    ClearPoints()
    ; profiles saved by the older version have one global mode instead of per-point modes
    oldMode := ToInt(IniRead(profFile, sec, "Mode", "1"), 1)
    pts := IniRead(profFile, sec, "Points", "")
    if pts != "" {
        for item in StrSplit(pts, ";") {
            f := StrSplit(item, ",")
            if f.Length >= 3 {
                md := (f.Length >= 4) ? ToInt(f[4], 1) : oldMode
                AddPointAt(ToInt(f[1]), ToInt(f[2]), ToInt(f[3], 1000), (md = 2) ? 2 : 1)
            }
        }
    }
    edGlobal.Value := IniRead(profFile, sec, "Global", "1000")
    chkJit.Value := ToInt(IniRead(profFile, sec, "JitOn", "1"), 1)
    edJit.Value := IniRead(profFile, sec, "Jit", "20")
    ddlJit.Choose(ToInt(IniRead(profFile, sec, "JitUnit", "1"), 1))
    chkPos.Value := ToInt(IniRead(profFile, sec, "PosOn", "1"), 1)
    edPos.Value := IniRead(profFile, sec, "Pos", "3")
    ddlBtn.Choose(ToInt(IniRead(profFile, sec, "Btn", "1"), 1))
    edHold.Value := IniRead(profFile, sec, "Hold", "150")
    edHoldJit.Value := IniRead(profFile, sec, "HoldJit", "30")
    if ToInt(IniRead(profFile, sec, "Inf", "1"), 1) {
        rbInf.Value := 1
        rbTimes.Value := 0
    } else {
        rbInf.Value := 0
        rbTimes.Value := 1
    }
    edTimes.Value := IniRead(profFile, sec, "Times", "10")
    keys := Map("toggle", IniRead(profFile, sec, "HkToggle", hkDefault["toggle"]),
                "add", IniRead(profFile, sec, "HkAdd", hkDefault["add"]),
                "del", IniRead(profFile, sec, "HkDel", hkDefault["del"]))
    ApplyHotkeys(keys, hkDefault)
    RefreshList()
    return true
}

RefreshProfiles(sel := "") {
    cbProf.Delete()
    list := ""
    try list := IniRead(profFile)
    names := []
    for n in StrSplit(list, "`n", "`r") {
        if n != "" && n != "_last"
            names.Push(n)
    }
    if names.Length
        cbProf.Add(names)
    if sel != ""
        cbProf.Text := sel
}

SaveProfile(*) {
    name := Trim(cbProf.Text)
    if name = "" {
        MsgBox("Type a profile name first.", "Auto Clicker", "Icon!")
        return
    }
    if name = "_last" || InStr(name, "[") || InStr(name, "]") {
        MsgBox("Invalid profile name.", "Auto Clicker", "Icon!")
        return
    }
    if IniRead(profFile, name, "Count", "") != ""
        if MsgBox("Profile '" name "' already exists. Overwrite?", "Auto Clicker", "YesNo Icon?") = "No"
            return
    if SaveSettings(name) {
        RefreshProfiles(name)
        Notify("Saved: " name)
    } else {
        MsgBox("Could not write to:`n" profFile "`n`nTry moving the program to a folder you can write to (e.g. Documents).", "Save failed", "Icon!")
    }
}

LoadProfile(*) {
    if running {
        MsgBox("Stop clicking before loading a profile.", "Auto Clicker", "Icon!")
        return
    }
    name := Trim(cbProf.Text)
    if name = "" || !LoadSettings(name) {
        MsgBox("Profile not found: " name, "Auto Clicker", "Icon!")
        return
    }
    Notify("Loaded: " name)
}

DeleteProfile(*) {
    if running {
        MsgBox("Stop clicking before deleting a profile.", "Auto Clicker", "Icon!")
        return
    }
    name := Trim(cbProf.Text)
    if name = "" || IniRead(profFile, name, "Count", "") = "" {
        MsgBox("Select a saved profile to delete.", "Auto Clicker", "Icon!")
        return
    }
    if MsgBox("Delete profile '" name "'?`nAll settings and hotkeys will go back to default.", "Auto Clicker", "YesNo Icon?") = "Yes" {
        try IniDelete(profFile, name)
        cbProf.Text := ""
        RefreshProfiles()
        ResetToDefaults()
        Notify("Deleted: " name)
    }
}

; ===== Clicking =====
ToggleClicking(*) {
    if running
        StopClicking()
    else
        StartClicking()
}

StartClicking(*) {
    global running, idx, rounds, clicks, limitRounds
    if running
        return
    if points.Length = 0 {
        MsgBox("Add at least one point first (+ Add point).", "Auto Clicker", "Icon!")
        return
    }
    limitRounds := rbTimes.Value ? Max(1, ToInt(edTimes.Value, 1)) : 0
    idx := 1
    rounds := 0
    clicks := 0
    running := true
    for p in points
        SetClickThrough(p.gui, true)   ; clicks pass through the markers
    btnStart.Enabled := false
    btnStop.Enabled := true
    btnAdd.Enabled := false
    btnDel.Enabled := false
    UpdateStatus()
    SetTimer(DoStep, -1)
}

StopClicking(*) {
    global running, held
    running := false
    SetTimer(DoStep, 0)
    SetTimer(ReleaseStep, 0)
    if held {
        try Click(heldBtn " Up")   ; never leave the mouse button stuck down
        held := false
    }
    for p in points
        SetClickThrough(p.gui, false)
    btnStart.Enabled := true
    btnStop.Enabled := false
    btnAdd.Enabled := true
    btnDel.Enabled := true
    UpdateStatus()
}

DoStep() {
    global running, idx, held, heldBtn, curP
    if !running
        return
    if idx > points.Length
        idx := 1
    p := points[idx]

    ; click position (center of marker, optional random offset)
    WinGetPos(&x, &y, &w, &h, "ahk_id " p.gui.Hwnd)
    cx := x + w // 2
    cy := y + h // 2
    if chkPos.Value {
        pj := ToInt(edPos.Value)
        cx += Random(-pj, pj)
        cy += Random(-pj, pj)
    }
    btn := ddlBtn.Text

    if p.mode = 2 {
        ; this point is "press and hold": release later
        Click(cx " " cy " " btn " Down")
        held := true
        heldBtn := btn
        curP := p
        hj := ToInt(edHoldJit.Value)
        hold := Max(1, ToInt(edHold.Value, 150) + Random(-hj, hj))
        SetTimer(ReleaseStep, -hold)
        return
    }

    Click(cx " " cy " " btn)
    FinishStep(p)
}

ReleaseStep() {
    global held
    if !running
        return
    Click(heldBtn " Up")
    held := false
    FinishStep(curP)
}

FinishStep(p) {
    global running, idx, rounds, clicks, limitRounds
    clicks++

    ; delay after this point
    delay := p.delay
    if chkJit.Value {
        j := ToInt(edJit.Value)
        if ddlJit.Text = "%"
            delay := delay * (1 + Random(-j * 10, j * 10) / 1000)
        else
            delay += Random(-j, j)
    }
    delay := Max(1, Round(delay))

    ; next point / next round
    idx++
    if idx > points.Length {
        idx := 1
        rounds++
        if limitRounds > 0 && rounds >= limitRounds {
            StopClicking()
            return
        }
    }
    UpdateStatus()
    SetTimer(DoStep, -delay)
}

UpdateStatus() {
    txtStatus.Text := "Status: " (running ? "Running" : "Stopped") "   |   Round: " rounds "   |   Clicks: " clicks
}

; ===== Hotkey management =====
; Try to register a full set of keys. Returns false (and registers nothing) if any key is empty, duplicated or invalid.
RegisterKeys(keys) {
    seen := Map()
    seen.CaseSense := false
    done := []
    ok := true
    for which, k in keys {
        k := Trim(k)
        if k = "" || seen.Has(k) {
            ok := false
            break
        }
        seen[k] := true
        try {
            Hotkey(k, hkFunc[which], "On")
            done.Push(k)
        } catch {
            ok := false
            break
        }
    }
    if !ok {
        for k in done
            try Hotkey(k, "Off")
    }
    return ok
}

; Replace all hotkeys with 'keys'; if that fails, use 'fallback' instead. Returns true if 'keys' were applied.
ApplyHotkeys(keys, fallback) {
    for which, k in hkKey
        if k != ""
            try Hotkey(k, "Off")
    ok := RegisterKeys(keys)
    final := keys
    if !ok {
        RegisterKeys(fallback)
        final := fallback
    }
    for which, k in final {
        hkKey[which] := Trim(k)
        hkEdit[which].Value := Trim(k)
    }
    UpdateHotkeyLabels()
    return ok
}

UpdateHotkeyLabels() {
    btnStart.Text := "Start (" hkKey["toggle"] ")"
    btnStop.Text := "Stop (" hkKey["toggle"] ")"
    btnAdd.Text := "+ Add point (" hkKey["add"] ")"
    btnDel.Text := "- Remove (" hkKey["del"] ")"
}

ChangeHotkey(which) {
    prev := hkKey.Clone()
    keys := hkKey.Clone()
    keys[which] := Trim(hkEdit[which].Value)
    if !ApplyHotkeys(keys, prev)
        MsgBox("Invalid or duplicate hotkey: " keys[which], "Error", "Icon!")
}
