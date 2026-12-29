"""Exercise the WLX ABI in hidden windows without touching Total Commander."""
import argparse
import ctypes as c
from ctypes import wintypes as w
from pathlib import Path
import shutil
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", choices=("Debug", "Release"), default="Release")
    parser.add_argument("--plugin", type=Path)
    args = parser.parse_args()
    path = args.plugin or ROOT / "Wlx/Win64" / args.config / "TriplumPDF.wlx64"
    plugin = c.WinDLL(str(path.resolve()))
    user = c.WinDLL("user32", use_last_error=True)
    kernel = c.WinDLL("kernel32", use_last_error=True)
    kernel.GetModuleHandleW.argtypes = [w.LPCWSTR]
    kernel.GetModuleHandleW.restype = w.HMODULE
    user.CreateWindowExW.argtypes = [w.DWORD, w.LPCWSTR, w.LPCWSTR, w.DWORD, c.c_int, c.c_int,
                                     c.c_int, c.c_int, w.HWND, w.HMENU, w.HINSTANCE, c.c_void_p]
    user.CreateWindowExW.restype = w.HWND
    kernel.GetCurrentProcess.restype = w.HANDLE
    kernel.GetProcessHandleCount.argtypes = [w.HANDLE, c.POINTER(w.DWORD)]
    user.GetGuiResources.argtypes = [w.HANDLE, w.DWORD]
    user.GetGuiResources.restype = w.DWORD
    user.DestroyWindow.argtypes = [w.HWND]
    user.ValidateRect.argtypes = [w.HWND, c.POINTER(w.RECT)]
    user.GetUpdateRect.argtypes = [w.HWND, c.POINTER(w.RECT), w.BOOL]
    user.SendMessageW.argtypes = [w.HWND, w.UINT, w.WPARAM, w.LPARAM]
    user.SendMessageW.restype = c.c_ssize_t
    user.GetDpiForWindow.argtypes = [w.HWND]
    user.GetDpiForWindow.restype = w.UINT
    user.IsWindow.argtypes = [w.HWND]
    user.GetClientRect.argtypes = [w.HWND, c.POINTER(w.RECT)]
    user.MoveWindow.argtypes = [w.HWND, c.c_int, c.c_int, c.c_int, c.c_int, w.BOOL]
    user.PeekMessageW.argtypes = [c.POINTER(w.MSG), w.HWND, w.UINT, w.UINT, w.UINT]
    user.DispatchMessageW.argtypes = [c.POINTER(w.MSG)]
    user.DispatchMessageW.restype = c.c_ssize_t
    plugin.ListLoadW.argtypes = [w.HWND, w.LPCWSTR, c.c_int]
    plugin.ListLoadW.restype = w.HWND
    plugin.ListLoadNextW.argtypes = [w.HWND, w.HWND, w.LPCWSTR, c.c_int]
    plugin.ListLoadNextW.restype = c.c_int
    plugin.ListCloseWindow.argtypes = [w.HWND]
    plugin.ListSearchTextW.argtypes = [w.HWND, w.LPCWSTR, c.c_int]
    plugin.ListSearchTextW.restype = c.c_int
    plugin.ListSendCommand.argtypes = [w.HWND, c.c_int, c.c_int]
    plugin.ListSendCommand.restype = c.c_int
    plugin.ListGetDetectString.argtypes = [c.c_char_p, c.c_int]
    detection = c.create_string_buffer(64)
    plugin.ListGetDetectString(detection, len(detection))
    assert detection.value == b'EXT="PDF"'
    parent = user.CreateWindowExW(0, "STATIC", "", 0x80000000, 0, 0, 900, 700,
                                  None, None, kernel.GetModuleHandleW(None), None)
    if not parent:
        raise c.WinError(c.get_last_error())
    windows = []
    progress = []

    def pump():
        until = time.monotonic() + 0.2
        message = w.MSG()
        while time.monotonic() < until:
            while user.PeekMessageW(c.byref(message), None, 0, 0, 1):
                if message.hWnd == parent and message.message == 0x0111 and ((message.wParam >> 16) & 0xFFFF) == 0xFFFE:
                    progress.append((message.lParam, message.wParam & 0xFFFF))
                user.DispatchMessageW(c.byref(message))
            time.sleep(0.005)

    def wait_progress(window, value):
        deadline = time.monotonic() + 15
        while (window, value) not in progress and time.monotonic() < deadline:
            pump()
        assert (window, value) in progress, (window, value, progress)

    def resources():
        process = kernel.GetCurrentProcess()
        handles = w.DWORD()
        if not kernel.GetProcessHandleCount(process, c.byref(handles)):
            raise c.WinError(c.get_last_error())
        return (user.GetGuiResources(process, 0), user.GetGuiResources(process, 1), handles.value)

    def click(window, x):
        dpi = user.GetDpiForWindow(window) or 96
        point = round(x * dpi / 96) | (round(15 * dpi / 96) << 16)
        user.SendMessageW(window, 0x0201, 1, point)
        user.SendMessageW(window, 0x0202, 0, point)

    try:
        data = ROOT / "Tests/TestData"
        for name in ("two-pages.pdf", "large.pdf"):
            window = plugin.ListLoadW(parent, str(data / name), 128)
            if not window:
                raise RuntimeError(f"ListLoadW failed: {name}")
            windows.append(window)
        pump()
        wait_progress(windows[0], 50)
        wait_progress(windows[1], 1)
        pump()
        pump()
        def wheel(delta):
            user.SendMessageW(windows[0], 0x020A, (delta & 0xFFFF) << 16, 0)

        progress.clear()
        wheel(120)
        pump()
        assert not any(hwnd == windows[0] for hwnd, _ in progress), ("First page repainted on upward wheel", progress)
        wheel(-120)
        wait_progress(windows[0], 100)
        progress.clear()
        wheel(-120)
        pump()
        assert not any(hwnd == windows[0] for hwnd, _ in progress), ("Last page repainted on downward wheel", progress)
        wheel(120)
        wait_progress(windows[0], 50)
        dpi = user.GetDpiForWindow(windows[0]) or 96
        for x in (19, 49, 79, 109, 148, 184, 214, 244):
            point = round(x * dpi / 96) | (round(15 * dpi / 96) << 16)
            user.SendMessageW(windows[0], 0x0200, 0, point)
        user.SendMessageW(windows[0], 0x02A3, 0, 0)
        progress.clear()
        click(windows[0], 49)  # Next page
        wait_progress(windows[0], 100)
        progress.clear()
        click(windows[0], 19)  # Previous page
        wait_progress(windows[0], 50)
        for x in (79, 109, 148, 184, 214, 244):  # Zoom, 100%, fit, rotate
            click(windows[0], x)
        pump()
        assert plugin.ListSearchTextW(windows[0], "Second page", 1) == 0
        # A burst should render the final destination without rendering every intermediate page.
        progress.clear()
        for _ in range(40):
            user.SendMessageW(windows[1], 0x0100, 0x22, 1)
        for _ in range(10):
            user.SendMessageW(windows[1], 0x0100, 0x21, 1)
        wait_progress(windows[1], 31)
        assert len([item for item in progress if item[0] == windows[1]]) <= 3, progress
        assert plugin.ListSearchTextW(windows[1], "search sample", 1) == 0
        assert plugin.ListSearchTextW(windows[0], "absent phrase", 1) == 1
        assert plugin.ListSearchTextW(windows[0], "SECOND PAGE", 3) == 1
        assert plugin.ListSendCommand(windows[0], 3, 0) == 0
        assert plugin.ListSendCommand(windows[0], 4, 50) == 0
        assert plugin.ListSendCommand(windows[0], 2, 0) == 0
        for width, height in ((450, 320), (900, 600), (220, 180), (450, 320)):
            assert user.MoveWindow(windows[0], 0, 0, width, height, True)
            bounds = w.RECT()
            assert user.GetClientRect(windows[0], c.byref(bounds))
            assert 0 < bounds.right <= width and 0 < bounds.bottom <= height
            for flags in (128, 0):
                assert plugin.ListSendCommand(windows[0], 2, flags) == 0
        assert plugin.ListLoadNextW(parent, windows[0], str(data / "image-only.pdf"), 0) == 0
        pump()
        assert plugin.ListSearchTextW(windows[0], "absent", 1) == 1
        assert plugin.ListLoadNextW(parent, windows[0], str(data / "missing.pdf"), 0) == 1
        for index in range(30):
            name = "large.pdf" if index % 2 else "two-pages.pdf"
            assert plugin.ListLoadNextW(parent, windows[0], str(data / name), 0) == 0
        with tempfile.TemporaryDirectory() as tmp:
            unicode_file = Path(tmp) / "Čćžšđ.pdf"
            shutil.copyfile(data / "two-pages.pdf", unicode_file)
            assert plugin.ListLoadNextW(parent, windows[0], str(unicode_file), 0) == 0
            assert plugin.ListSearchTextW(windows[0], "Second page", 1) == 0
            assert plugin.ListLoadNextW(parent, windows[0], str(data / "two-pages.pdf"), 0) == 0
            assert plugin.ListSearchTextW(windows[0], "Second page", 1) == 0
        baseline = None
        for iteration in range(26):
            window = plugin.ListLoadW(parent, str(data / "two-pages.pdf"), 0)
            if not window:
                raise RuntimeError("Repeated ListLoadW failed")
            try:
                assert plugin.ListSearchTextW(window, "Second page", 1) == 0
            finally:
                plugin.ListCloseWindow(window)
            assert not user.IsWindow(window)
            if iteration == 0:
                baseline = resources()
        final = resources()
        if any(after - before > 8 for before, after in zip(baseline, final)):
            raise RuntimeError(f"Resource growth after repeated close: {baseline} -> {final}")
        print(f"WLX resources (GDI, USER, handles): {baseline} -> {final}")
    finally:
        for window in windows:
            if user.IsWindow(window):
                plugin.ListCloseWindow(window)
        user.DestroyWindow(parent)
    print("WLX ABI, multiple instances, search, commands and reload passed.")


if __name__ == "__main__":
    main()
