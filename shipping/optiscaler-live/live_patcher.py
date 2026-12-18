#!/usr/bin/env python3
import argparse
import hashlib
import json
import struct
import sys
from pathlib import Path

TARGET_PATH = "scripts/ui/display_settings.gdc"
HEADER_SIZE = 112
DIR_OFFSET_POS = 0x20
BACKUP_SUFFIX = ".fsr4-backup.json"


def md5_bytes(data: bytes) -> bytes:
    return hashlib.md5(data).digest()


def read_pck(path: Path):
    with path.open("rb") as f:
        header = f.read(HEADER_SIZE)
        if len(header) != HEADER_SIZE or header[:4] != b"GDPC":
            raise ValueError("Keine gültige Godot-PCK-Datei.")
        file_base = struct.unpack_from("<Q", header, 0x18)[0]
        dir_offset = struct.unpack_from("<Q", header, DIR_OFFSET_POS)[0]
        f.seek(dir_offset)
        count = struct.unpack("<I", f.read(4))[0]
        entries = []
        for _ in range(count):
            path_len = struct.unpack("<I", f.read(4))[0]
            path_bytes = f.read(path_len)
            offset, size = struct.unpack("<QQ", f.read(16))
            md5 = f.read(16)
            flags = struct.unpack("<I", f.read(4))[0]
            entries.append({
                "path_bytes": path_bytes,
                "path": path_bytes.rstrip(b"\0").decode("utf-8"),
                "offset": offset,
                "size": size,
                "md5": md5,
                "flags": flags,
            })
        return header, entries, file_base


def write_directory(f, entries):
    f.write(struct.pack("<I", len(entries)))
    for entry in entries:
        f.write(struct.pack("<I", len(entry["path_bytes"])))
        f.write(entry["path_bytes"])
        f.write(struct.pack("<QQ", entry["offset"], entry["size"]))
        f.write(entry["md5"])
        f.write(struct.pack("<I", entry["flags"]))


def find_entry(entries):
    for entry in entries:
        if entry["path"] == TARGET_PATH:
            return entry
    raise ValueError(f"{TARGET_PATH} nicht in der PCK gefunden.")


def backup_path(pck_path: Path) -> Path:
    return pck_path.with_name(pck_path.name + BACKUP_SUFFIX)


def engine_version(header: bytes) -> str:
    return ".".join(str(part) for part in struct.unpack_from("<III", header, 8))


def backup_data_is_valid(pck_path: Path, file_base: int, backup: dict) -> bool:
    try:
        size = int(backup["size"])
        with pck_path.open("rb") as f:
            f.seek(file_base + int(backup["offset"]))
            data = f.read(size)
        return len(data) == size and md5_bytes(data).hex() == backup["md5"]
    except (KeyError, OSError, ValueError):
        return False


def read_backup(path: Path) -> dict:
    backup = json.loads(path.read_text(encoding="utf-8"))
    if backup.get("target") != TARGET_PATH:
        raise ValueError("Backup gehört nicht zu diesem Patch.")
    return backup


def patch(pck_path: Path, gdc_path: Path):
    new_data = gdc_path.read_bytes()
    new_md5 = md5_bytes(new_data)
    header, entries, file_base = read_pck(pck_path)
    entry = find_entry(entries)
    version = engine_version(header)
    backup_file = backup_path(pck_path)
    backup = None
    if backup_file.exists():
        backup = read_backup(backup_file)
        backup_engine = backup.get("engine_version")
        if backup_engine is not None and backup_engine != version:
            backup = None
        elif not backup_data_is_valid(pck_path, file_base, backup):
            if backup_engine is not None:
                raise ValueError("Die Originaldaten im PCK-Backup sind beschädigt oder gehören zu einem anderen Spielstand.")
            backup = None
        elif backup.get("patched_md5") and entry["md5"].hex() not in {backup["md5"], backup["patched_md5"]}:
            raise ValueError("Der PCK-Eintrag wurde seit dem letzten Patch verändert; Backup wird nicht ersetzt.")

    if backup is None:
        backup = {
            "target": TARGET_PATH,
            "offset": entry["offset"],
            "size": entry["size"],
            "md5": entry["md5"].hex(),
            "flags": entry["flags"],
        }
    backup["engine_version"] = version
    backup["patched_md5"] = new_md5.hex()
    backup_file.write_text(json.dumps(backup, indent=2), encoding="utf-8")

    with pck_path.open("r+b") as f:
        f.seek(0, 2)
        new_offset = f.tell()
        f.write(new_data)
        new_dir_offset = f.tell()

        entry["offset"] = new_offset - file_base
        entry["size"] = len(new_data)
        entry["md5"] = new_md5
        write_directory(f, entries)
        f.seek(DIR_OFFSET_POS)
        f.write(struct.pack("<Q", new_dir_offset))

    _, verify_entries, _ = read_pck(pck_path)
    verify = find_entry(verify_entries)
    if verify["offset"] != new_offset - file_base or verify["size"] != len(new_data) or verify["md5"] != new_md5:
        raise ValueError("Verifikation nach dem Patchen fehlgeschlagen.")
    print(f"Gepatcht: {TARGET_PATH} ({len(new_data)} Bytes)")


def restore(pck_path: Path):
    backup_file = backup_path(pck_path)
    if not backup_file.exists():
        raise ValueError(f"Kein Backup gefunden: {backup_file}")
    backup = read_backup(backup_file)

    header, entries, file_base = read_pck(pck_path)
    version = engine_version(header)
    if backup.get("engine_version") is not None and backup["engine_version"] != version:
        raise ValueError(f"Das Backup gehört zu Godot {backup['engine_version']}, die PCK verwendet Godot {version}. Installation nach dem Spielupdate zuerst aktualisieren.")
    if not backup_data_is_valid(pck_path, file_base, backup):
        raise ValueError("Die Originaldaten im PCK-Backup sind nicht mehr vorhanden oder beschädigt. Spielupdate zuerst mit dem Installer einspielen.")
    entry = find_entry(entries)
    if backup.get("patched_md5") and entry["md5"].hex() not in {backup["md5"], backup["patched_md5"]}:
        raise ValueError("Der aktuelle PCK-Eintrag gehört weder zum Backup noch zum installierten Patch.")
    entry["offset"] = int(backup["offset"])
    entry["size"] = int(backup["size"])
    entry["md5"] = bytes.fromhex(backup["md5"])
    entry["flags"] = int(backup["flags"])

    with pck_path.open("r+b") as f:
        f.seek(0, 2)
        new_dir_offset = f.tell()
        write_directory(f, entries)
        f.seek(DIR_OFFSET_POS)
        f.write(struct.pack("<Q", new_dir_offset))

    _, verify_entries, _ = read_pck(pck_path)
    verify = find_entry(verify_entries)
    if verify["offset"] != entry["offset"] or verify["size"] != entry["size"] or verify["md5"] != entry["md5"]:
        raise ValueError("Verifikation nach dem Wiederherstellen fehlgeschlagen.")
    print(f"Wiederhergestellt: {TARGET_PATH}")


def main():
    parser = argparse.ArgumentParser(description="Live-Patcher für die FSR4-Mod-PCK.")
    parser.add_argument("action", choices=["patch", "restore"])
    parser.add_argument("pck", type=Path, help="Pfad zu EventlocationSimulator.pck")
    parser.add_argument("gdc", type=Path, nargs="?", help="Pfad zu display_settings.gdc")
    args = parser.parse_args()

    if args.action == "patch":
        if args.gdc is None:
            parser.error("patch benötigt die GDC-Datei.")
        patch(args.pck, args.gdc)
    else:
        restore(args.pck)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"Fehler: {exc}", file=sys.stderr)
        sys.exit(1)
