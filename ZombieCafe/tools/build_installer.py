#!/usr/bin/env python3
"""
Erzeugt Installer-Skripte für die Roblox-Studio-Befehlsleiste (Command Bar).

Liest alle .luau-Dateien unter src/ und schreibt installer/Installer_Teil_<n>.lua.
Jeder Teil legt Ordner an und erzeugt/überschreibt die Skripte mit ihrem Quelltext.

Dateinamen-Konvention (wie Rojo):
  Name.server.luau -> Script
  Name.client.luau -> LocalScript
  Name.luau        -> ModuleScript

Aufruf:  python3 tools/build_installer.py
"""

from __future__ import annotations

import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
OUT = ROOT / "installer"
MAX_PART_BYTES = 90_000  # Quelltext pro Teil (die Befehlsleiste verkraftet große Pastes, aber nicht beliebig große)

SERVICE_ORDER = ["ReplicatedStorage", "ServerScriptService", "StarterPlayer"]

ASSET_CATEGORIES = ["Plot", "Furniture", "Stoves", "Characters", "Effects", "Decor", "Dishes", "Pets", "Breakables", "UIIcons", "Eggs"]


def classify(path: pathlib.Path) -> tuple[str, str]:
    name = path.name
    if name.endswith(".server.luau"):
        return name[: -len(".server.luau")], "Script"
    if name.endswith(".client.luau"):
        return name[: -len(".client.luau")], "LocalScript"
    return name[: -len(".luau")], "ModuleScript"


def long_string(source: str) -> str:
    level = 1
    while ("]" + "=" * level + "]") in source:
        level += 1
    eq = "=" * level
    # Führender Zeilenumbruch nach [==[ wird von Lua ignoriert
    return f"[{eq}[\n{source}]{eq}]"


def lua_list(items: list[str]) -> str:
    return "{" + ", ".join(f'"{item}"' for item in items) + "}"


def collect() -> list[dict]:
    entries = []
    for path in SRC.rglob("*.luau"):
        relative = path.relative_to(SRC).parts
        service = relative[0]
        folders = list(relative[1:-1])
        name, class_name = classify(path)
        source = path.read_text(encoding="utf-8")
        if not source.endswith("\n"):
            source += "\n"
        entries.append(
            {
                "service": service,
                "folders": folders,
                "name": name,
                "class": class_name,
                "source": source,
                "sort": (SERVICE_ORDER.index(service) if service in SERVICE_ORDER else 99, "/".join(relative)),
            }
        )
    entries.sort(key=lambda e: e["sort"])
    return entries


def split(entries: list[dict]) -> list[list[dict]]:
    parts: list[list[dict]] = [[]]
    size = 0
    for entry in entries:
        length = len(entry["source"].encode("utf-8"))
        if parts[-1] and size + length > MAX_PART_BYTES:
            parts.append([])
            size = 0
        parts[-1].append(entry)
        size += length
    return parts


HEADER = """--[[
	Zombie-Café – Installer Teil {index} von {total}
	Erzeugt von tools/build_installer.py – nicht von Hand bearbeiten.

	So geht's:
	  1. Roblox Studio: Reiter "Ansicht" (View) -> "Befehlsleiste" (Command Bar) einblenden
	  2. Den GESAMTEN Inhalt dieser Datei in die Befehlsleiste einfügen und Enter drücken
	  3. Im Output erscheint "[Installer] Teil {index}/{total} fertig"
	  4. Mit dem nächsten Teil weitermachen (Reihenfolge ist egal, aber alle Teile ausführen)

	Bestehende Skripte gleichen Namens werden ÜBERSCHRIEBEN.
	Enthaltene Skripte: {names}
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local _, recording = pcall(function()
	return ChangeHistoryService:TryBeginRecording("ZombieCafe Installer Teil {index}")
end)
local installed = 0
local failed = 0

local function ensureFolder(parent, name)
	local child = parent:FindFirstChild(name)
	if not child then
		child = Instance.new("Folder")
		child.Name = name
		child.Parent = parent
	end
	return child
end

local function install(serviceName, folders, name, className, source)
	local parent = game:GetService(serviceName)
	for _, folderName in ipairs(folders) do
		parent = ensureFolder(parent, folderName)
	end
	local scriptObject = parent:FindFirstChild(name)
	if scriptObject and scriptObject.ClassName ~= className then
		scriptObject:Destroy()
		scriptObject = nil
	end
	if not scriptObject then
		scriptObject = Instance.new(className)
		scriptObject.Name = name
		scriptObject.Parent = parent
	end
	local ok = pcall(function()
		scriptObject.Source = source
	end)
	if not ok then
		-- Bei aktivem "Collaborative Editing" muss der Quelltext so gesetzt werden
		ok = pcall(function()
			ScriptEditorService:UpdateSourceAsync(scriptObject, function()
				return source
			end)
		end)
	end
	if ok then
		installed += 1
	else
		failed += 1
		warn("[Installer] Konnte " .. scriptObject:GetFullName() .. " nicht schreiben")
	end
end
"""

SETUP_PART_ONE = """
-- Grundeinstellungen (nur Teil 1)
game:GetService("Players").CharacterAutoLoads = false
-- Ohne Avatar ist Streaming unpraktisch (Café/NPCs könnten fehlen)
pcall(function()
	workspace.StreamingEnabled = false
end)
do
	local assets = ensureFolder(game:GetService("ReplicatedStorage"), "Assets")
	for _, category in ipairs({categories}) do
		ensureFolder(assets, category)
	end
end
"""

FOOTER = """
if type(recording) == "string" then
	pcall(function()
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end)
end
print(("[Installer] Teil {index}/{total} fertig: %d Skripte installiert, %d Fehler"):format(installed, failed))
{last_hint}"""

LAST_HINT = """print("[Installer] Alle Teile ausgeführt? Dann: Play drücken (Lighting: LightingStyle = Soft + PrioritizeLightingQuality an, bzw. in älteren Studios Technology = Future).")
"""


def main() -> None:
    entries = collect()
    parts = split(entries)
    OUT.mkdir(exist_ok=True)
    for old in OUT.glob("Installer_Teil_*.lua"):
        old.unlink()

    total = len(parts)
    for index, part in enumerate(parts, start=1):
        names = ", ".join(e["name"] for e in part)
        lines = [HEADER.format(index=index, total=total, names=names)]
        if index == 1:
            lines.append(SETUP_PART_ONE.format(categories=lua_list(ASSET_CATEGORIES)))
        for entry in part:
            lines.append(
                "\ninstall({service}, {folders}, {name}, {cls}, {source})\n".format(
                    service=f'"{entry["service"]}"',
                    folders=lua_list(entry["folders"]),
                    name=f'"{entry["name"]}"',
                    cls=f'"{entry["class"]}"',
                    source=long_string(entry["source"]),
                )
            )
        lines.append(FOOTER.format(index=index, total=total, last_hint=LAST_HINT if index == total else ""))
        target = OUT / f"Installer_Teil_{index}.lua"
        target.write_text("".join(lines), encoding="utf-8")
        size_kb = target.stat().st_size / 1024
        print(f"{target.relative_to(ROOT)}: {len(part)} Skripte, {size_kb:.0f} KB")


if __name__ == "__main__":
    main()
