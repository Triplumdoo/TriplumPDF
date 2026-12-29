"""Windows-only isolated desktop smoke test for the PDF viewer wheel."""
import argparse
import ctypes as c
import ctypes.wintypes as w
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import uuid

H, P, U = w.HANDLE, c.c_void_p, w.UINT
u = c.WinDLL("user32", use_last_error=True)
k = c.WinDLL("kernel32", use_last_error=True)


class StartupInfo(c.Structure):
    _fields_ = [("cb", w.DWORD), ("reserved", w.LPWSTR), ("desktop", w.LPWSTR), ("title", w.LPWSTR),
                ("x", w.DWORD), ("y", w.DWORD), ("cx", w.DWORD), ("cy", w.DWORD),
                ("xc", w.DWORD), ("yc", w.DWORD), ("fill", w.DWORD), ("flags", w.DWORD),
                ("show", w.WORD), ("reserved2", w.WORD), ("ptr", P), ("stdin", H), ("stdout", H), ("stderr", H)]


class ProcessInfo(c.Structure):
    _fields_ = [("process", H), ("thread", H), ("pid", w.DWORD), ("tid", w.DWORD)]


class ScrollInfo(c.Structure):
    _fields_ = [("size", U), ("mask", U), ("min", c.c_int), ("max", c.c_int),
                ("page", U), ("pos", c.c_int), ("track", c.c_int)]


u.CreateDesktopW.argtypes = [w.LPCWSTR, w.LPCWSTR, P, w.DWORD, w.DWORD, P]
u.CreateDesktopW.restype = H
u.CloseDesktop.argtypes = [H]
u.GetClassNameW.argtypes = [H, w.LPWSTR, c.c_int]
u.GetWindowThreadProcessId.argtypes = [H, c.POINTER(w.DWORD)]
u.GetWindowRect.argtypes = [H, c.POINTER(w.RECT)]
u.GetParent.argtypes, u.GetParent.restype = [H], H
u.IsWindowVisible.argtypes = [H]
u.GetScrollInfo.argtypes = [H, c.c_int, c.POINTER(ScrollInfo)]
u.SendMessageW.argtypes = [H, U, w.WPARAM, w.LPARAM]
u.SendMessageW.restype = w.LPARAM
u.PostMessageW.argtypes = [H, U, w.WPARAM, w.LPARAM]
u.GetMenu.argtypes, u.GetMenu.restype = [H], H
u.GetSubMenu.argtypes, u.GetSubMenu.restype = [H, c.c_int], H
u.GetMenuItemCount.argtypes = [H]
u.GetMenuStringW.argtypes = [H, U, w.LPWSTR, c.c_int, U]
u.GetMenuItemID.argtypes, u.GetMenuItemID.restype = [H, c.c_int], U
Callback = c.WINFUNCTYPE(w.BOOL, H, w.LPARAM)
u.EnumDesktopWindows.argtypes = [H, Callback, w.LPARAM]
u.EnumChildWindows.argtypes = [H, Callback, w.LPARAM]
k.CreateProcessW.argtypes = [w.LPCWSTR, w.LPWSTR, P, P, w.BOOL, w.DWORD, P, w.LPCWSTR,
                             c.POINTER(StartupInfo), c.POINTER(ProcessInfo)]
k.TerminateProcess.argtypes = [H, U]
k.WaitForSingleObject.argtypes = [H, w.DWORD]
k.CloseHandle.argtypes = [H]


def class_name(hwnd):
    buf = c.create_unicode_buffer(256)
    u.GetClassNameW(hwnd, buf, 256)
    return buf.value


def windows(desktop, pid, parent=None):
    result = []

    @Callback
    def visit(hwnd, unused):
        owner = w.DWORD()
        u.GetWindowThreadProcessId(hwnd, c.byref(owner))
        if owner.value == pid:
            result.append(hwnd)
        return True

    if parent:
        u.EnumChildWindows(parent, visit, 0)
    else:
        u.EnumDesktopWindows(desktop, visit, 0)
    return result


def text(hwnd):
    buf = c.create_unicode_buffer(64)
    u.SendMessageW(hwnd, 0xD, 64, c.addressof(buf))
    return buf.value


def zoom_command(menu):
    for index in range(u.GetMenuItemCount(menu)):
        buf = c.create_unicode_buffer(256)
        u.GetMenuStringW(menu, index, buf, 256, 0x400)
        if buf.value.replace("&", "").lower() == "view":
            return u.GetMenuItemID(u.GetSubMenu(menu, index), 2)
    # Styled VCL menus can expose empty strings to GetMenuStringW.
    view_menu = u.GetSubMenu(menu, 2)
    return u.GetMenuItemID(view_menu, 2) if view_menu else 0


def run(config="Debug", style=""):
    project = Path(__file__).resolve().parents[2]
    source = project / "Win64" / config
    desktop_name = "PdfWheelTest" + uuid.uuid4().hex
    desktop = u.CreateDesktopW(desktop_name, None, None, 0, 0x1ff, None)
    if not desktop:
        raise c.WinError(c.get_last_error())
    base = Path(tempfile.mkdtemp(prefix="TriplumPDF-wheel-"))
    process = ProcessInfo()
    try:
        for name in ("TriplumPDF.exe", "pdfium.dll", "WebView2Loader.dll"):
            shutil.copy2(source / name, base / name)
        (base / "TriplumPDF.ini").write_text(f"[General]\nLanguage=en\n[Appearance]\nShowPageNumber=1\nStyle={style}\n",
                                            encoding="utf-8")
        pdf = project / "Tests" / "TestData" / "two-pages.pdf"
        startup = StartupInfo()
        startup.cb = c.sizeof(startup)
        startup.desktop = desktop_name
        command = c.create_unicode_buffer(subprocess.list2cmdline([str(base / "TriplumPDF.exe"), str(pdf)]))
        if not k.CreateProcessW(str(base / "TriplumPDF.exe"), command, None, None, False, 0, None,
                                str(base), c.byref(startup), c.byref(process)):
            raise c.WinError(c.get_last_error())
        time.sleep(3)
        main = next(h for h in windows(desktop, process.pid) if class_name(h) == "TMainForm")
        children = windows(desktop, process.pid, main)
        assert not any(class_name(h) == "TEdit" and text(h) == "" and u.IsWindowVisible(h)
                       for h in children)
        edit = next(h for h in children if class_name(h) == "TEdit" and text(h) == "1")
        scroll = next(h for h in children if class_name(h) == "TScrollBox")
        rect = w.RECT()
        if not u.GetWindowRect(scroll, c.byref(rect)):
            raise c.WinError(c.get_last_error())
        x, y = (rect.left + rect.right) // 2, (rect.top + rect.bottom) // 2
        point = (x & 65535) | ((y & 65535) << 16)

        def wheel(delta, target=scroll, ctrl=False):
            result = u.PostMessageW(target, 0x20A, ((delta & 65535) << 16) | (8 if ctrl else 0), point)
            if not result:
                raise c.WinError(c.get_last_error())
            time.sleep(1)
            return result

        def page_key(key):
            if not u.PostMessageW(main, 0x100, key, 1):
                raise c.WinError(c.get_last_error())
            time.sleep(1)
            u.PostMessageW(main, 0x101, key, 0xC0000001)

        page_key(0x22)
        assert text(edit) == "2", text(edit)
        page_key(0x21)
        assert text(edit) == "1", text(edit)

        result = wheel(-120)
        assert text(edit) == "2", (text(edit), result, x, y, rect.left, rect.top, rect.right, rect.bottom)
        wheel(120)
        assert text(edit) == "1", text(edit)
        view = next(h for h in children if class_name(h) == "TPdfView")

        def view_width():
            bounds = w.RECT()
            u.GetWindowRect(view, c.byref(bounds))
            return bounds.right - bounds.left

        original_width = view_width()
        wheel(120, ctrl=True)
        enlarged_width = view_width()
        wheel(-120, ctrl=True)
        restored_width = view_width()
        assert enlarged_width > original_width, (original_width, enlarged_width)
        # Fit Page can start between fixed zoom levels. Verify the fixed-level round trip.
        assert restored_width < enlarged_width, (restored_width, enlarged_width)
        wheel(120, ctrl=True)
        assert abs(view_width() - enlarged_width) < 12, (view_width(), enlarged_width)
        wheel(-120, ctrl=True)
        zoom = zoom_command(u.GetMenu(main))
        if zoom:
            u.PostMessageW(main, 0x111, zoom, 0)
        else:
            for _ in range(4):
                wheel(120, ctrl=True)
        time.sleep(2)

        def position():
            info = ScrollInfo()
            info.size, info.mask = c.sizeof(info), 7
            u.GetScrollInfo(scroll, 1, c.byref(info))
            return info.pos

        before = position()
        wheel(-120)
        after = position()
        assert after > before, (before, after)
        edit_menu = u.GetSubMenu(u.GetMenu(main), 1)
        find = u.GetMenuItemID(edit_menu, 1) if edit_menu else 0
        if find and find != 0xFFFFFFFF:
            u.PostMessageW(main, 0x111, find, 0)
        else:
            u.PostMessageW(main, 0x100, 0x72, 1)
        time.sleep(1)
        children = windows(desktop, process.pid, main)
        search = next(h for h in children if class_name(h) == "TEdit" and text(h) == "")
        counter = next(h for h in children if class_name(h) == "TStaticText" and text(h) == "0 / 0")
        search_panel = u.GetParent(search)
        assert u.IsWindowVisible(search_panel)
        toolbar = next(h for h in children if class_name(h) == "TToolBar")
        panel_rect, toolbar_rect = w.RECT(), w.RECT()
        u.GetWindowRect(search_panel, c.byref(panel_rect))
        u.GetWindowRect(toolbar, c.byref(toolbar_rect))
        assert abs(panel_rect.right - toolbar_rect.right) < 12, (
            panel_rect.left, panel_rect.right, toolbar_rect.left, toolbar_rect.right)
        query = c.create_unicode_buffer("page")
        u.SendMessageW(search, 0xC, 0, c.addressof(query))
        time.sleep(2)
        assert text(counter) == "1 / 2", text(counter)
        next_command = u.GetMenuItemID(edit_menu, 2) if edit_menu else 0
        previous_command = u.GetMenuItemID(edit_menu, 3) if edit_menu else 0
        def previous():
            if previous_command:
                u.PostMessageW(main, 0x111, previous_command, 0)
            else:
                width = panel_rect.right - panel_rect.left
                point = (267 * width // 314) | ((15 * width // 314) << 16)
                u.SendMessageW(search_panel, 0x201, 1, point)
                u.SendMessageW(search_panel, 0x202, 0, point)

        if next_command:
            u.PostMessageW(main, 0x111, next_command, 0)
        else:
            u.PostMessageW(main, 0x100, 0x72, 1)
        time.sleep(1)
        assert text(counter) == "2 / 2" and text(edit) == "2", (text(counter), text(edit))
        previous()
        time.sleep(1)
        assert text(counter) == "1 / 2" and text(edit) == "1", (text(counter), text(edit))
        previous()
        time.sleep(1)
        assert text(counter) == "2 / 2", text(counter)
        u.SendMessageW(search, 0x100, 0x1B, 1)
        time.sleep(1)
        assert not u.IsWindowVisible(search_panel)
        if find and find != 0xFFFFFFFF:
            u.PostMessageW(main, 0x111, find, 0)
        else:
            u.PostMessageW(main, 0x100, 0x72, 1)
        time.sleep(1)
        assert u.IsWindowVisible(search_panel)
        print("Page navigation, zoom, search counts and bidirectional search passed.")
    finally:
        if process.process:
            k.TerminateProcess(process.process, 0)
            k.WaitForSingleObject(process.process, 5000)
            k.CloseHandle(process.thread)
            k.CloseHandle(process.process)
        u.CloseDesktop(desktop)
        shutil.rmtree(base)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", choices=("Debug", "Release"), default="Debug")
    parser.add_argument("--style", default="")
    args = parser.parse_args()
    run(args.config, args.style)

