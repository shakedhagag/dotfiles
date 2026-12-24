#Requires AutoHotkey v2.0
#SingleInstance Force
InstallKeybdHook
SetCapsLockState "AlwaysOff"

TAP_MS := 400

*CapsLock:: {
    Send "{Blind}{LCtrl down}{LShift down}{LAlt down}{LWin down}"
    KeyWait "CapsLock"
    tappedAlone := (A_PriorKey = "CapsLock") && (A_TimeSinceThisHotkey < TAP_MS)
    ; Mask the release: a bare Win (or Win+Ctrl+Shift+Alt) press/release would
    ; otherwise open Start or the Office hub.
    Send "{Blind}{vkE8}"
    Send "{Blind}{LWin up}{LAlt up}{LShift up}{LCtrl up}"
    if tappedAlone
        SwitchInputLanguage()
}

; Office key: Windows opens Microsoft 365 when Ctrl+Shift+Alt+Win is pressed
; and released alone. Whenever the 4th Hyper modifier goes down (in any order,
; e.g. from the Voyager's Hyper key), inject the unassigned vkE8 so Windows
; never sees a "lone" chord. `~` passes the key through, so Hyper+<key>
; shortcuts (Raycast etc.) keep working.
~^+!LWin::
~^+!RWin::
~#^+LAlt::
~#^+RAlt::
~#^!LShift::
~#^!RShift::
~#+!LCtrl::
~#+!RCtrl:: Send "{Blind}{vkE8}"

; Hyper+<key>: Explorer reserves Ctrl+Shift+Alt+Win+<letter> for the Office
; key (T = Teams, O = Outlook, W = Word, ...), so Raycast never receives those
; combos. The keyboard hook ($) catches them first and resends them without
; Win, as Ctrl+Shift+Alt+<key>. On Windows, bind Raycast hotkeys by pressing
; Hyper+<key>; Raycast records them as Ctrl+Shift+Alt+<key>.
for k in StrSplit("abcdefghijklmnopqrstuvwxyz0123456789")
    Hotkey("$#^+!" k, HyperToMeh(k))

HyperToMeh(k) => (*) => Send("^+!" k)

SwitchInputLanguage() {
    ; WM_INPUTLANGCHANGEREQUEST with INPUTLANGCHANGE_FORWARD: next installed
    ; layout for the focused window (a toggle with two languages).
    try PostMessage 0x50, 0x2, 0, , "A"
    catch
        Send "#{Space}"  ; e.g. elevated windows; fall back to Windows' own switch
}
