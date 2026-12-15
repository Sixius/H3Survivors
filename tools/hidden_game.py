"""Runs the game for the editors' pictures without showing it.

The game needs a real window to draw in, and puts that window in the middle of
the screen and in front as it starts. On Windows it is given a desktop of its
own, which is never shown: no window or taskbar button appears and the window in
front keeps the keyboard. Elsewhere it runs as any program does.
"""
import os
import subprocess
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
DESKTOP = "H3SurvivorsEditors"


def run(exe: str, arguments: list, timeout: float) -> int:
    """Runs this checkout's game with the arguments, unseen and unheard, to its
    end and returns its exit code. Raises OSError when it can't start,
    subprocess.TimeoutExpired (the game then closed) after timeout seconds."""
    command = [exe, "--path", str(REPO), "--audio-driver", "Dummy", *(str(each) for each in arguments)]
    if os.name != "nt":
        # Off the screen, though the game may still move its window back.
        command[1:1] = ["--position", "-20000,-20000"]
        return subprocess.run(command, cwd=REPO, capture_output=True, timeout=timeout).returncode
    return _run_windows(command, str(REPO), timeout)


def _run_windows(command: list, cwd: str, timeout: float) -> int:
    import ctypes
    from ctypes import wintypes as w

    class StartupInfo(ctypes.Structure):
        _fields_ = [("cb", w.DWORD), ("lpReserved", w.LPWSTR), ("lpDesktop", w.LPWSTR), ("lpTitle", w.LPWSTR),
                    ("dwX", w.DWORD), ("dwY", w.DWORD), ("dwXSize", w.DWORD), ("dwYSize", w.DWORD),
                    ("dwXCountChars", w.DWORD), ("dwYCountChars", w.DWORD), ("dwFillAttribute", w.DWORD),
                    ("dwFlags", w.DWORD), ("wShowWindow", w.WORD), ("cbReserved2", w.WORD),
                    ("lpReserved2", ctypes.c_void_p), ("hStdInput", w.HANDLE), ("hStdOutput", w.HANDLE),
                    ("hStdError", w.HANDLE)]

    class ProcessInformation(ctypes.Structure):
        _fields_ = [("hProcess", w.HANDLE), ("hThread", w.HANDLE), ("dwProcessId", w.DWORD), ("dwThreadId", w.DWORD)]

    user = ctypes.WinDLL("user32", use_last_error=True)
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    user.CreateDesktopW.restype = w.HANDLE
    user.CreateDesktopW.argtypes = [w.LPCWSTR, w.LPCWSTR, ctypes.c_void_p, w.DWORD, w.DWORD, ctypes.c_void_p]
    user.CloseDesktop.argtypes = [w.HANDLE]
    kernel.CreateProcessW.argtypes = [w.LPCWSTR, w.LPWSTR, ctypes.c_void_p, ctypes.c_void_p, w.BOOL, w.DWORD,
                                      ctypes.c_void_p, w.LPCWSTR, ctypes.POINTER(StartupInfo),
                                      ctypes.POINTER(ProcessInformation)]
    kernel.WaitForSingleObject.argtypes = [w.HANDLE, w.DWORD]
    kernel.GetExitCodeProcess.argtypes = [w.HANDLE, ctypes.POINTER(w.DWORD)]
    kernel.CloseHandle.argtypes = [w.HANDLE]

    all_rights, no_console, wait_timeout = 0x10000000, 0x08000000, 0x102
    desktop = user.CreateDesktopW(DESKTOP, None, None, 0, all_rights, None)
    if not desktop:
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        start, made = StartupInfo(), ProcessInformation()
        start.cb, start.lpDesktop = ctypes.sizeof(start), DESKTOP
        line = ctypes.create_unicode_buffer(subprocess.list2cmdline(command))
        if not kernel.CreateProcessW(None, line, None, None, False, no_console, None, cwd,
                                     ctypes.byref(start), ctypes.byref(made)):
            raise ctypes.WinError(ctypes.get_last_error())
        try:
            if kernel.WaitForSingleObject(made.hProcess, int(timeout * 1000)) == wait_timeout:
                # Its children too: Godot's _console.exe starts the game itself.
                subprocess.run(["taskkill", "/T", "/F", "/PID", str(made.dwProcessId)], capture_output=True)
                raise subprocess.TimeoutExpired(command, timeout)
            code = w.DWORD()
            kernel.GetExitCodeProcess(made.hProcess, ctypes.byref(code))
            return code.value
        finally:
            kernel.CloseHandle(made.hThread)
            kernel.CloseHandle(made.hProcess)
    finally:
        user.CloseDesktop(desktop)
