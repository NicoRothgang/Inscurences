import bpy, os, math

# Woher und wohin (mit / statt \)
QUELLE = "C:/Users/NicoR/Downloads/Herd/Pets/Pets/fertig"
ZIEL_ORDNER = "C:/Users/NicoR/Downloads/Herd/Pets/Pets/klein"

UNTERTEILEN = 2      # Stufe der Oberflächenunterteilung (macht die Pets rund)
ZIEL = 10000         # danach wieder auf so viele Dreiecke pro Pet verkleinern
MINDESTENS = 400     # kleine Teile behalten mindestens so viele
SCHON_RUND = 20000   # hat ein Pet schon mehr Dreiecke, wurde es bereits unterteilt -> nicht nochmal


def dreiecke(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def szene_leeren():
    if bpy.context.object and bpy.context.object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()
    bpy.ops.outliner.orphans_purge(do_recursive=True)


def importieren(pfad):
    endung = pfad.lower().rsplit(".", 1)[-1]
    if endung == "fbx":
        bpy.ops.import_scene.fbx(filepath=pfad)
    elif endung in ("glb", "gltf"):
        bpy.ops.import_scene.gltf(filepath=pfad)
    elif endung == "obj":
        bpy.ops.wm.obj_import(filepath=pfad)
    else:
        return False
    return True


os.makedirs(ZIEL_ORDNER, exist_ok=True)
anzahl_dateien = 0

for datei in sorted(os.listdir(QUELLE)):
    pfad = os.path.join(QUELLE, datei)
    if not os.path.isfile(pfad):
        continue
    szene_leeren()
    if not importieren(pfad):
        continue
    objekte = [o for o in bpy.context.scene.objects if o.type == 'MESH']

    # offene Modifikatoren übernehmen
    for o in objekte:
        with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
            for m in list(o.modifiers):
                bpy.ops.object.modifier_apply(modifier=m.name)

    vorher = sum(dreiecke(o) for o in objekte)
    print("Bearbeite", datei, "mit", vorher, "Dreiecken ...", flush=True)

    # erst rund machen (wie Oberflächenunterteilung von Hand) – nur wenn noch nicht geschehen
    if UNTERTEILEN > 0 and vorher < SCHON_RUND:
        for o in objekte:
            m = o.modifiers.new("Unterteilung", 'SUBSURF')
            m.levels = UNTERTEILEN
            m.render_levels = UNTERTEILEN
            with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
                bpy.ops.object.modifier_apply(modifier=m.name)

    # dann auf ca. ZIEL Dreiecke verkleinern
    gesamt = sum(dreiecke(o) for o in objekte)
    if gesamt > ZIEL:
        faktor = ZIEL / gesamt
        for o in objekte:
            anzahl = dreiecke(o)
            verhaeltnis = max(faktor, min(1.0, MINDESTENS / max(anzahl, 1)))
            if verhaeltnis < 1.0:
                m = o.modifiers.new("Dezimieren", 'DECIMATE')
                m.ratio = verhaeltnis
                with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
                    bpy.ops.object.modifier_apply(modifier=m.name)

    # komplett glatt schattieren (keine harten Kanten -> keine dunklen Flecken)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objekte:
        o.select_set(True)
    if objekte:
        bpy.context.view_layer.objects.active = objekte[0]
        bpy.ops.object.shade_smooth()

    name = os.path.splitext(datei)[0]
    bpy.ops.export_scene.fbx(filepath=os.path.join(ZIEL_ORDNER, name + ".fbx"), use_selection=False)
    anzahl_dateien += 1
    print("  ", name, ":", vorher, "->", sum(dreiecke(o) for o in objekte), flush=True)

print("Fertig!", anzahl_dateien, "Pets verkleinert")
