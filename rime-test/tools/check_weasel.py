"""Run with a matching-bitness Python: python check_weasel.py <Weasel directory>."""

import ctypes as c
from pathlib import Path
import subprocess
import sys
import tempfile


# Prefixes of the versioned structures in librime's public C API.
class Traits(c.Structure):
    _fields_ = [
        ("data_size", c.c_int),
        ("shared", c.c_char_p), ("user", c.c_char_p),
        ("name", c.c_char_p), ("code_name", c.c_char_p),
        ("version", c.c_char_p), ("app_name", c.c_char_p),
        ("modules", c.c_void_p), ("min_log_level", c.c_int), ("log_dir", c.c_char_p),
    ]


class Commit(c.Structure):
    _fields_ = [("data_size", c.c_int), ("text", c.c_char_p)]


def type_text(rime, session, keys):
    output = []
    for char in keys:
        handled = rime.RimeProcessKey(session, ord(char), int(char.isupper()))
        commit = Commit(c.sizeof(Commit) - c.sizeof(c.c_int))
        if rime.RimeGetCommit(session, c.byref(commit)):
            output.append(commit.text.decode())
            rime.RimeFreeCommit(c.byref(commit))
        if not handled:
            output.append(char)  # the frontend delivers this key to the application
    return "".join(output)


def check(weasel, user, layout):
    repo = Path(__file__).resolve().parents[2]
    subprocess.run([
        "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
        str(repo / "windows/install.ps1"), "-Target", str(user), "-InputLayout", layout,
    ], check=True)
    rime = c.CDLL(str(weasel / "rime.dll"))
    traits = Traits(
        c.sizeof(Traits) - c.sizeof(c.c_int), str(weasel / "data").encode(),
        str(user).encode(), b"Weasel test", b"Weasel", b"test", b"rime.weasel_test",
        None, 2, b"",
    )
    rime.RimeSetup(c.byref(traits))
    rime.RimeDeployerInitialize(c.byref(traits))
    rime.RimeInitialize(c.byref(traits))
    try:
        assert rime.RimeDeployWorkspace(), "deployment failed"
        assert rime.RimeDeployConfigFile(b"weasel.yaml", b"config_version")
        rime.RimeCreateSession.restype = c.c_size_t
        session = c.c_size_t(rime.RimeCreateSession())
        assert session.value
        # Same physical keys in both layouts. Chinese results come from cases/17_U.
        samples = (
            ("aaab", "aaax", "㐂"), ("znag ", ";bai ", "白"), ("/y;z", "zfs;", "½"),
        )
        for schema in (b"wubi98_ci", b"wubi98_dz", b"wubi98_U", b"py"):
            assert rime.RimeSelectSchema(session, schema)
            rime.RimeSetOption(session, b"ascii_mode", 0)
            cases = samples if schema != b"py" else (("nag ", "bai ", "白"),)
            for physical, dvorak, expected in cases:
                keys = physical if layout == "Qwerty" else dvorak
                actual = type_text(rime, session, keys)
                assert actual == expected, (layout, schema, keys, actual, expected)
            rime.RimeProcessKey(session, 0xffe2, 1)        # Shift_R down
            rime.RimeProcessKey(session, 0xffe2, 1 << 30)  # Shift_R up
            assert rime.RimeGetOption(session, b"ascii_mode")
            keys = "asdfASDFqw" if layout == "Qwerty" else "aoeuAOEU',"
            assert type_text(rime, session, keys) == "aoeuAOEU',"
            assert not rime.RimeProcessKey(session, ord("s"), 4)  # Ctrl+S
        rime.RimeDestroySession(session)
    finally:
        rime.RimeFinalize()


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    with tempfile.TemporaryDirectory(prefix="wubi98-weasel-") as tmp:
        for layout in ("Qwerty", "Dvorak"):
            check(Path(sys.argv[1]).resolve(), Path(tmp) / layout, layout)
            print(f"{layout}: passed")
